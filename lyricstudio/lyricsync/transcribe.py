"""Speech-to-text with faster-whisper (local, free, no API key).

Two passes run here. The main pass transcribes the whole track. Then any stretch of
audio it left uncovered is re-transcribed on its own with much more permissive
settings - Whisper routinely drops the last chorus of a song because a repeated outro
trips its anti-repetition filter, or because the voice-activity filter clips the tail.
Rescued segments are checked before they are kept, so instrumental sections do not
fill up with "thanks for watching". A stretch on its own is easy to mistake for another
language (and a wrong language is exactly when Whisper invents those lines), so unless
the first pass was sure of the language, the second pass tries its likeliest few and
keeps whichever Whisper is most confident in. Whatever is still empty afterwards gets
another round, since Whisper often hears the start of a stretch and then stops.
"""

from __future__ import annotations

import math
import re
import sys
from dataclasses import dataclass, asdict
from pathlib import Path
from typing import Any, Iterable

from . import gpu

# Ordered best -> lightest. Anything faster-whisper accepts also works (incl. HF repo ids).
MODELS = (
    "large-v3",
    "large-v3-turbo",
    "distil-large-v3",
    "medium",
    "small",
    "base",
    "tiny",
)

SAMPLE_RATE = 16000
CONTEXT_PAD = 1.0      # seconds of audio decoded either side of a hole, for context only
EDGE_TOLERANCE = 0.3   # how far outside the hole a rescued word may still be kept
RESCUE_PIECE = 25.0    # longest stretch the second pass decodes in one go
RESCUE_ROUNDS = 3      # second passes over whatever is still empty
SURE_LANGUAGE = 0.6    # below this the second pass tries the likeliest few languages
LANGUAGE_MARGIN = 0.05 # how much more certain a less likely language must be to win

# Things Whisper says when it is listening to music or silence rather than words.
HALLUCINATIONS = {
    "thank you", "thanks for watching", "thank you for watching", "thanks for listening",
    "subscribe", "please subscribe", "like and subscribe", "bye", "bye bye", "goodbye",
    "you", "the end", "amen", "music", "outro", "intro", "silence", "applause",
    "instrumental", "copyright", "all rights reserved",
}
# ...and the same in other languages, matched anywhere in a rescued segment (written
# the way the text reads once punctuation is gone, so "Amara.org" is "amaraorg").
HALLUCINATION_PARTS = (
    "amaraorg", "subscribe", "suscríbete", "suscribete", "abonnez", "abonniert", "inscreva",
    "thanks for watching", "thank you for watching", "gracias por ver", "obrigado por assistir",
    "merci d'avoir regardé", "danke fürs zuschauen", "grazie per la visione", "vizionare",
    "спасибо за просмотр", "продолжение следует", "ご視聴", "시청해", "字幕",
)

_SYMBOLS_ONLY = re.compile(r"^[\W_]+$", re.UNICODE)


@dataclass
class Word:
    start: float
    end: float
    text: str
    probability: float = 1.0

    def to_dict(self) -> dict:
        return asdict(self)

    @staticmethod
    def from_dict(d: dict) -> "Word":
        return Word(
            start=float(d["start"]),
            end=float(d["end"]),
            text=str(d["text"]),
            probability=float(d.get("probability", 1.0)),
        )


@dataclass
class Backend:
    device: str
    compute_type: str
    model: str

    def describe(self) -> str:
        where = "GPU (CUDA)" if self.device == "cuda" else "CPU"
        return f"{self.model} on {where} [{self.compute_type}]"


def pick_backend(model: str | None = None, device: str = "auto") -> Backend:
    """Choose the heaviest setup the machine can actually run."""
    if device == "auto":
        device = "cuda" if gpu.cuda_device_count() > 0 else "cpu"

    if device == "cuda":
        compute_type = "float16"
        default_model = "large-v3"
    else:
        compute_type = "int8"
        default_model = "medium"

    return Backend(device=device, compute_type=compute_type, model=model or default_model)


def load_model(backend: Backend):
    gpu.enable_cuda_libraries()
    from faster_whisper import WhisperModel

    try:
        return WhisperModel(backend.model, device=backend.device, compute_type=backend.compute_type)
    except Exception as exc:
        if backend.device != "cuda":
            raise
        print(f"  ! CUDA unavailable ({exc.__class__.__name__}: {exc}); falling back to CPU", file=sys.stderr)
        backend.device, backend.compute_type = "cpu", "int8"
        return WhisperModel(backend.model, device="cpu", compute_type="int8")


def transcribe(
    audio_path: str | Path,
    backend: Backend,
    *,
    language: str | None = None,
    initial_prompt: str | None = None,
    beam_size: int = 5,
    vad: bool = True,
    total_duration: float | None = None,
    progress: bool = True,
    rescue: bool = True,
    rescue_min: float = 6.0,
    compression_threshold: float = 3.0,
    no_speech_threshold: float = 0.5,
) -> tuple[list[Word], dict[str, Any]]:
    """Return every recognised word with its start/end time, plus some metadata."""
    model = load_model(backend)

    words, info = _run(
        model,
        str(audio_path),
        language=language,
        initial_prompt=initial_prompt,
        beam_size=beam_size,
        vad=vad,
        compression_threshold=compression_threshold,
        no_speech_threshold=no_speech_threshold,
        progress=progress,
        total=total_duration or 0.0,
    )

    total = total_duration or getattr(info, "duration", 0.0) or 0.0
    meta: dict[str, Any] = {
        "language": getattr(info, "language", language or "?"),
        "language_probability": round(float(getattr(info, "language_probability", 0.0) or 0.0), 3),
        "model": backend.model,
        "device": backend.device,
        "rescued": 0,
    }

    words = _dedupe(words)
    if rescue and total > 0:
        first_pass = len(words)
        languages = _rescue_languages(language, info)
        tried: list[tuple[float, float, int]] = []  # (start, end, words found)
        audio = None
        for _ in range(RESCUE_ROUNDS):
            spans = [span for span in _pieces(uncovered_spans(words, total, minimum=rescue_min))
                     if not _heard_before(span, tried)]
            if not spans:
                break
            if audio is None:
                audio = _decode(audio_path)
                if audio is None:
                    break
            found: list[Word] = []
            for (start, end), heard in zip(spans, _rescue(model, audio, spans, languages=languages,
                                                          beam_size=beam_size, progress=progress)):
                # a word sitting on top of one already heard is that word again ("Doctor" over "Dr.")
                heard = [w for w in heard if not _overlaps(w, words)]
                tried.append((start, end, len(heard)))
                found.extend(heard)
            before = len(words)
            words = _dedupe(words + found)
            if len(words) == before:
                break
        meta["rescued"] = len(words) - first_pass
        if tried:
            meta["rescue_spans"] = [(round(a, 1), round(b, 1)) for a, b, _ in tried]
            meta["rescue_languages"] = [code or "auto" for code in languages]
    meta["coverage"] = round(_covered_seconds(words) / total, 3) if total else 0.0
    meta["silent_spans"] = uncovered_spans(words, total, minimum=rescue_min) if total else []
    return words, meta


def _run(
    model,
    audio,
    *,
    language: str | None,
    initial_prompt: str | None,
    beam_size: int,
    vad: bool,
    compression_threshold: float,
    no_speech_threshold: float,
    progress: bool,
    total: float,
    offset: float = 0.0,
    keep: Any = None,
    vad_parameters: dict | None = None,
    hallucination_threshold: float | None = 2.0,
    label: str = "transcribing",
) -> tuple[list[Word], Any]:
    segments, info = model.transcribe(
        audio,
        language=language,
        beam_size=beam_size,
        word_timestamps=True,
        # Lyrics repeat by design; keeping the previous text in context makes Whisper
        # loop on choruses, so we deliberately turn that off.
        condition_on_previous_text=False,
        vad_filter=vad,
        vad_parameters=vad_parameters or {"min_silence_duration_ms": 500, "speech_pad_ms": 400},
        # Instrumental breaks are where Whisper invents "Thanks for watching!" lines.
        hallucination_silence_threshold=hallucination_threshold if vad else None,
        # A chorus sung six times is repetitive on purpose - the stock 2.4 throws those
        # segments away, which is exactly how the last 30 seconds of a song go missing.
        compression_ratio_threshold=compression_threshold,
        no_speech_threshold=no_speech_threshold,
        initial_prompt=initial_prompt,
        temperature=[0.0, 0.2, 0.4, 0.6, 0.8, 1.0],
    )

    words: list[Word] = []
    for segment in segments:
        if keep is not None and not keep(segment):
            continue
        for w in segment.words or []:
            text = w.word.strip()
            if not text or _SYMBOLS_ONLY.match(text):
                continue
            words.append(
                Word(
                    start=float(w.start) + offset,
                    end=float(w.end) + offset,
                    text=text,
                    probability=float(getattr(w, "probability", 1.0) or 1.0),
                )
            )
        if progress and total:
            pct = min(100.0, (segment.end + offset) / total * 100.0)
            print(f"\r  {label}... {pct:5.1f}%  ({len(words)} words)", end="", file=sys.stderr, flush=True)
    if progress:
        print(f"\r  {label}... 100.0%  ({len(words)} words)          ", file=sys.stderr, flush=True)
    return words, info


def _decode(audio_path: str | Path):
    try:
        from faster_whisper.audio import decode_audio

        return decode_audio(str(audio_path), sampling_rate=SAMPLE_RATE)
    except Exception as exc:  # pragma: no cover - depends on the decoder
        print(f"  ! second pass skipped ({exc.__class__.__name__}: {exc})", file=sys.stderr)
        return None


def _rescue_languages(language: str | None, info: Any) -> list[str | None]:
    """The languages the second pass tries: the one asked for, the one the first pass was
    sure of, or else the first pass's likeliest three."""
    if language:
        return [language]
    detected = getattr(info, "language", None)
    if detected and float(getattr(info, "language_probability", 0.0) or 0.0) >= SURE_LANGUAGE:
        return [detected]
    ranked = sorted(getattr(info, "all_language_probs", None) or [], key=lambda pair: -pair[1])
    codes = [code for code, _ in ranked[:3]]
    if codes:
        return codes
    return [detected] if detected else [None]


def _pieces(spans: list[tuple[float, float]], longest: float = RESCUE_PIECE) -> list[tuple[float, float]]:
    """Long holes in equal parts no longer than `longest`, each decoded on its own."""
    out: list[tuple[float, float]] = []
    for start, end in spans:
        count = max(1, math.ceil((end - start) / longest))
        out.extend((start + (end - start) * i / count, start + (end - start) * (i + 1) / count) for i in range(count))
    return out


def _overlaps(word: Word, words: list[Word]) -> bool:
    """Whether most of `word` lies on top of a word in `words`."""
    length = max(word.end - word.start, 0.05)
    return any(min(word.end, w.end) - max(word.start, w.start) > length / 2 for w in words)


def _heard_before(span: tuple[float, float], tried: list[tuple[float, float, int]]) -> bool:
    """Whether another second pass over `span` would only repeat an earlier one: half of
    it was decoded already with nothing found, or it is most of a stretch decoded already
    (a long hole's pieces shift a little between rounds). A much shorter part of one is
    new: Whisper often hears the start of a stretch and then stops."""
    start, end = span
    length = end - start
    covered, reach = 0.0, start
    for a, b in sorted((max(a, start), min(b, end)) for a, b, found in tried if not found):
        a = max(a, reach)
        if b > a:
            covered, reach = covered + b - a, b
    if covered >= length / 2:
        return True
    return any(min(b, end) - max(a, start) >= length * 0.8 and length > (b - a) * 0.75 for a, b, _ in tried)


def _confidence(segments: list) -> float:
    """Whisper's average certainty over the kept segments, weighted by their words."""
    weights = [max(1, len(getattr(s, "words", None) or [])) for s in segments]
    if not weights:
        return float("-inf")
    return sum(float(s.avg_logprob) * w for s, w in zip(segments, weights)) / sum(weights)


def _rescue(
    model,
    audio,
    spans: list[tuple[float, float]],
    *,
    languages: list[str | None],
    beam_size: int,
    progress: bool,
) -> list[list[Word]]:
    """Re-listen to the stretches the main pass left empty (audio: 16 kHz samples).
    Returns the words found in each stretch."""
    duration = len(audio) / SAMPLE_RATE
    recovered: list[list[Word]] = []
    for start, end in spans:
        # Decode a little wider than the hole so a word sitting right on the boundary is
        # not cut mid-syllable. The padding is context only - anything heard inside it
        # belongs to the neighbouring line and is dropped below.
        context_start = max(0.0, start - CONTEXT_PAD)
        context_end = min(duration, end + CONTEXT_PAD)
        chunk = audio[int(context_start * SAMPLE_RATE):int(context_end * SAMPLE_RATE)]
        if len(chunk) < SAMPLE_RATE:
            recovered.append([])
            continue
        if progress:
            print(f"  second pass over {_clock(start)}-{_clock(end)}...", file=sys.stderr, flush=True)
        best: tuple[float, list[Word], str | None] | None = None
        for language in languages:
            kept: list = []

            def keep(segment, kept=kept) -> bool:
                if not _plausible(segment):
                    return False
                kept.append(segment)
                return True

            found, _ = _run(
                model,
                chunk,
                language=language,
                initial_prompt=None,
                beam_size=beam_size,
                vad=True,
                # A quiet or heavily produced vocal reads as "not speech" at the stock 0.5.
                vad_parameters={"threshold": 0.2, "min_silence_duration_ms": 1000, "speech_pad_ms": 400},
                hallucination_threshold=None,
                compression_threshold=10.0,
                no_speech_threshold=0.8,
                progress=False,
                total=0.0,
                offset=context_start,
                keep=keep,
                label="rescuing",
            )
            inside = [w for w in found if start - EDGE_TOLERANCE <= (w.start + w.end) / 2 <= end + EDGE_TOLERANCE]
            # Languages come likeliest first, and a later one only wins by a clear
            # margin: English lyrics decoded as Spanish score about the same, and
            # come out as "¡Hey!"
            if inside and (best is None or _confidence(kept) > best[0] + LANGUAGE_MARGIN):
                best = (_confidence(kept), inside, language)
        if progress:
            if best is None:
                print("    nothing there", file=sys.stderr, flush=True)
            else:
                heard_as = f" (heard as {best[2]})" if len(languages) > 1 and best[2] else ""
                print(f"    recovered {len(best[1])} words{heard_as}", file=sys.stderr, flush=True)
        recovered.append(best[1] if best is not None else [])
    return recovered


def _plausible(segment) -> bool:
    """Reject the things Whisper says when there is nothing to hear."""
    if float(getattr(segment, "avg_logprob", 0.0) or 0.0) < -1.0:
        return False
    # A voice under music often scores high here while every word is right (0.85 is
    # common), so only near-certainty counts on its own.
    if float(getattr(segment, "no_speech_prob", 0.0) or 0.0) > 0.9:
        return False
    text = re.sub(r"[^\w\s']", "", segment.text or "").strip().lower()
    if not text or text in HALLUCINATIONS or any(part in text for part in HALLUCINATION_PARTS):
        return False
    # A word or two stretched over a long run of music is a guess too.
    start, end, words = getattr(segment, "start", None), getattr(segment, "end", None), getattr(segment, "words", None)
    if start is not None and end is not None and words is not None:
        length = float(end) - float(start)
        if length > 6.0 and len(words) * 4 < length:
            return False
    return True


def uncovered_spans(words: list[Word], duration: float, minimum: float = 10.0) -> list[tuple[float, float]]:
    """Stretches of at least `minimum` seconds with no recognised words in them."""
    if duration <= 0:
        return []
    if not words:
        return [(0.0, duration)] if duration >= minimum else []

    spans: list[tuple[float, float]] = []
    if words[0].start >= minimum:
        spans.append((0.0, words[0].start))
    for a, b in zip(words, words[1:]):
        if b.start - a.end >= minimum:
            spans.append((a.end, b.start))
    tail = duration - words[-1].end
    if tail >= minimum:
        spans.append((words[-1].end, duration))
    return spans


def _covered_seconds(words: list[Word]) -> float:
    if not words:
        return 0.0
    total, current_start, current_end = 0.0, words[0].start, words[0].end
    for word in words[1:]:
        if word.start > current_end:
            total += current_end - current_start
            current_start, current_end = word.start, word.end
        else:
            current_end = max(current_end, word.end)
    return total + (current_end - current_start)


def _clock(seconds: float) -> str:
    minutes, secs = divmod(max(0.0, float(seconds)), 60)
    return f"{int(minutes)}:{int(secs):02d}"


def _dedupe(words: Iterable[Word]) -> list[Word]:
    """Drop zero-length artefacts and force timestamps to move forward."""
    cleaned: list[Word] = []
    for w in sorted(words, key=lambda x: (x.start, x.end)):
        if w.end < w.start:
            w.end = w.start
        if cleaned:
            previous = cleaned[-1]
            if w.start < previous.start:
                w.start = previous.start
            # the same word heard twice, once per pass
            if w.text.lower() == previous.text.lower() and abs(w.start - previous.start) < 0.25:
                continue
        cleaned.append(w)
    return cleaned
