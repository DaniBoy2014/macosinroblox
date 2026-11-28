"""Clean Up: Claude tidies lyrics that Whisper transcribed and timed.

Whisper hears *when* words are sung well, but it often splits lines in odd
places (the last word of one sentence starts the next line) and mishears
words. Clean Up sends Claude the song's words in order, each with its time,
plus the current lines and an optional note from you. Claude answers with the
lines it should have: the corrected text of each, and which run of words it
covers. A line's times then come from its first and last word, so the timing
stays Whisper's while the line breaks and words get fixed.

The words come from Whisper itself when Auto-Sync saved them (`--words`) and
the lyrics haven't been retyped since; otherwise each line's words are spread
across that line's time by their length.

The Claude API key is looked up in ANTHROPIC_API_KEY, then
~/.lyricsync/claude_key.txt, then macOS in Roblox's own key (System Settings >
Ask writes coolui_assets/claude_api_key.txt in the executor's workspace). It
is only ever sent to Anthropic's API.
"""
from __future__ import annotations

import json
import os
import re
from pathlib import Path
from typing import Callable

from . import config, roblox
from .lines import LyricLine
from .transcribe import Word

MODEL = "claude-sonnet-5-5"
KEY_FILE = config.CONFIG_DIR / "claude_key.txt"

SYSTEM_PROMPT = """You clean up song lyrics that Whisper (speech-to-text) transcribed and timed, for a karaoke-style lyrics display.

You get the song's words in order, each numbered and with its start and end time in seconds, and the current line breaks. Return the lyrics as the lines they should be, each line being a run of consecutive words (first_word..last_word, the numbers shown).

Line breaks:
- One sung phrase or sentence per line, the way a lyrics site would lay the song out. Whisper often puts the end of one sentence at the start of the next line, or the start of the next sentence at the end of this one; move those words to the line they belong to.
- A gap of about 0.6 s or more between two words is a strong hint of a new line, and a line should rarely span a long gap.
- Keep lines short enough to read at a glance: usually 3 to 10 words. Split a long run-on line at its natural pause.
- A repeated chorus keeps the same line breaks every time it comes back.

Words:
- Fix misheard words using the context, the title and artist, and the same line sung elsewhere in the song. Fix spelling.
- Capitalize the first word of each line. Keep punctuation light: commas, question marks and exclamation marks where they clearly belong, no full stop at the end of a line.
- Keep the artist's own wording, slang, contractions, names and swearing. Don't censor, translate or rewrite the meaning.
- Background vocals and ad-libs go in parentheses inside the line they're sung in.
- A line's text is its own words (corrected), never words taken from another part of the song.
- Leave out words that clearly aren't sung (Whisper hallucinations in silence, like "Thank you for watching", or noise transcribed as words) by not including them in any line. Otherwise use every word, in order, with no line overlapping another.

If the user adds a note, follow it; it overrides these defaults.

In "notes", say in one or two short sentences what you changed."""

OUTPUT_SCHEMA = {
    "type": "object",
    "properties": {
        "lines": {
            "type": "array",
            "items": {
                "type": "object",
                "properties": {
                    "text": {"type": "string"},
                    "first_word": {"type": "integer"},
                    "last_word": {"type": "integer"},
                },
                "required": ["text", "first_word", "last_word"],
                "additionalProperties": False,
            },
        },
        "notes": {"type": "string"},
    },
    "required": ["lines", "notes"],
    "additionalProperties": False,
}


class CleanupError(RuntimeError):
    pass


# --------------------------------------------------------------------- the key

def _workspace_key_file() -> Path | None:
    saved = (config.load().get("macos_workspace") or "").strip()
    candidates = [Path(saved).expanduser()] if saved else []
    local = os.environ.get("LOCALAPPDATA")
    if local:
        candidates.append(Path(local) / "Real" / "workspace")
    for workspace in candidates:
        path = workspace / "coolui_assets" / "claude_api_key.txt"
        if path.is_file():
            return path
    return None


def find_key() -> tuple[str | None, str]:
    """(the key, where it came from); (None, "") when there's none."""
    key = (os.environ.get("ANTHROPIC_API_KEY") or "").strip()
    if key:
        return key, "ANTHROPIC_API_KEY"
    for path, where in ((KEY_FILE, "~/.lyricsync/claude_key.txt"), (_workspace_key_file(), "macOS in Roblox's Ask key")):
        if path is None:
            continue
        try:
            key = path.read_text(encoding="utf-8").strip()
        except OSError:
            continue
        if key and "paste" not in key.lower():
            return key, where
    return None, ""


def save_key(key: str) -> Path:
    """Keeps the key in ~/.lyricsync (outside every repo)."""
    key = key.strip()
    if not key:
        raise CleanupError("the key is empty")
    config.CONFIG_DIR.mkdir(parents=True, exist_ok=True)
    KEY_FILE.write_text(key + "\n", encoding="utf-8")
    return KEY_FILE


# ------------------------------------------------------------------- the words

def _is_lyric(entry: dict) -> bool:
    entry_id = str(entry.get("Id", ""))
    return (entry_id != roblox.CERTIFICATION_ID and not entry_id.startswith("GAP_")
            and bool(str(entry.get("Line", "")).strip()))


def _normal(text: str) -> str:
    return re.sub(r"[^\w']+", "", text.lower())


def load_words(path: Path | str | None) -> list[Word] | None:
    """Whisper's words, as Auto-Sync saved them (`lyricsync sync --words`)."""
    if not path:
        return None
    try:
        payload = json.loads(Path(path).read_text(encoding="utf-8"))
        items = payload["words"] if isinstance(payload, dict) else payload
        return [Word.from_dict(item) for item in items]
    except (OSError, ValueError, KeyError, TypeError):
        return None


def words_for(document: dict, whisper: list[Word] | None = None) -> list[Word]:
    """The lyrics' words in order, each timed: Whisper's own times while the
    lines still read as Whisper heard them (walking its words in order),
    otherwise spread across the line."""
    words: list[Word] = []
    pool = sorted((word for word in whisper or [] if _normal(word.text)), key=lambda word: word.start)
    pointer = 0
    for entry in document.get("Lyrics") or []:
        if not _is_lyric(entry):
            continue
        start, end = float(entry.get("TimeStart", 0)), float(entry.get("TimeEnd", 0))
        end = max(end, start + 0.05)
        tokens = str(entry["Line"]).split()
        heard = pool[pointer:pointer + len(tokens)]
        if tokens and len(heard) == len(tokens) and all(_normal(w.text) == _normal(t) for w, t in zip(heard, tokens)):
            words.extend(Word(start=word.start, end=word.end, text=token) for word, token in zip(heard, tokens))
            pointer += len(tokens)
            continue
        # (and carry on from the first word heard after this line)
        while pointer < len(pool) and pool[pointer].start < end - 0.01:
            pointer += 1
        # Spread by length: longer words take longer to sing
        weights = [max(1, len(token)) for token in tokens]
        total = sum(weights) or 1
        position = start
        for token, weight in zip(tokens, weights):
            span = (end - start) * weight / total
            words.append(Word(start=round(position, 3), end=round(position + span, 3), text=token))
            position += span
    return words


# ------------------------------------------------------------------ the request

def _request_text(words: list[Word], document: dict, note: str, title: str, artist: str) -> str:
    parts = []
    if title or artist:
        parts.append(f"Song: {title or 'unknown'}" + (f" by {artist}" if artist else ""))
    parts.append("Words (number [start-end] word):")
    parts.extend(f"{i} [{word.start:.2f}-{word.end:.2f}] {word.text}" for i, word in enumerate(words))
    parts.append("")
    parts.append("Current lines ([start-end] text):")
    for entry in document.get("Lyrics") or []:
        if _is_lyric(entry):
            parts.append(f"[{float(entry['TimeStart']):.2f}-{float(entry['TimeEnd']):.2f}] {entry['Line']}")
    parts.append("")
    parts.append(f"Note from the user: {note.strip()}" if note.strip() else "No note from the user: clean it up in general.")
    return "\n".join(parts)


def _ask_claude(api_key: str, text: str, log: Callable[[str], None]) -> dict:
    try:
        import anthropic
    except ImportError as exc:
        raise CleanupError("Clean Up needs the anthropic package: run  pip install -U anthropic") from exc

    client = anthropic.Anthropic(api_key=api_key)
    log(f"asking {MODEL} to clean up the lyrics...")
    try:
        with client.messages.stream(
            model=MODEL,
            max_tokens=32000,
            system=SYSTEM_PROMPT,
            messages=[{"role": "user", "content": text}],
            output_config={"effort": "medium", "format": {"type": "json_schema", "schema": OUTPUT_SCHEMA}},
        ) as stream:
            message = stream.get_final_message()
    except anthropic.AuthenticationError as exc:
        raise CleanupError("Anthropic didn't accept the Claude API key") from exc
    except anthropic.PermissionDeniedError as exc:
        raise CleanupError("this Claude API key can't use " + MODEL) from exc
    except anthropic.RateLimitError as exc:
        raise CleanupError("Anthropic says to slow down; try again in a minute") from exc
    except anthropic.APIStatusError as exc:
        raise CleanupError(f"Anthropic answered {exc.status_code}: {exc.message}") from exc
    except anthropic.APIConnectionError as exc:
        raise CleanupError("couldn't reach Anthropic (check the internet connection)") from exc

    if message.stop_reason == "refusal":
        raise CleanupError("Claude declined to clean up these lyrics")
    if message.stop_reason == "max_tokens":
        raise CleanupError("the song is too long for one Clean Up")
    body = next((block.text for block in message.content if block.type == "text"), "")
    try:
        answer = json.loads(body)
    except json.JSONDecodeError as exc:
        raise CleanupError("Claude's answer wasn't readable") from exc
    usage = message.usage
    log(f"Claude used {usage.input_tokens} input and {usage.output_tokens} output tokens")
    return answer


# ------------------------------------------------------------------ the result

def _rebuild(document: dict, new_lines: list[LyricLine], duration: float | None) -> dict:
    """The document with its lyric lines replaced, keeping its instrumental
    gaps, its credits and how it holds lines on screen."""
    entries = document.get("Lyrics") or []
    lyrics = [entry for entry in entries if _is_lyric(entry)]
    certification = next((entry for entry in entries if entry.get("Id") == roblox.CERTIFICATION_ID), None)
    gaps = [entry for entry in entries if str(entry.get("Id", "")).startswith("GAP_")]
    # Held on screen until the next line (lyricsync's default) or not?
    held = sum(1 for a, b in zip(lyrics, lyrics[1:]) if abs(float(a["TimeEnd"]) - float(b["TimeStart"])) < 0.002)
    chain = held >= max(1, (len(lyrics) - 1) // 2)
    if not duration:
        duration = float(certification["TimeEnd"]) if certification else (new_lines[-1].end + 5.0)
    rebuilt = roblox.build_document(
        int(document.get("SoundId") or 0), new_lines, duration,
        written_by="", chain=chain, gap_threshold=6.0 if gaps else 0.0, include_certification=False,
    )
    if certification:
        last_end = rebuilt["Lyrics"][-1]["TimeEnd"]
        rebuilt["Lyrics"].append({**certification, "TimeStart": last_end,
                                  "TimeEnd": max(float(certification["TimeEnd"]), last_end + 0.05)})
    for key, value in document.items():
        if key not in ("Lyrics", "SoundId"):
            rebuilt.setdefault(key, value)
    rebuilt["Unsynced"] = bool(document.get("Unsynced"))
    return rebuilt


def clean_up(document: dict, *, note: str = "", title: str = "", artist: str = "",
             words_path: Path | str | None = None, duration: float | None = None,
             api_key: str | None = None, log: Callable[[str], None] = print,
             ask: Callable[[str, str, Callable[[str], None]], dict] | None = None) -> tuple[dict, str]:
    """Returns (the cleaned-up document, Claude's notes). `ask` stands in for
    the API call in tests."""
    if not any(_is_lyric(entry) for entry in document.get("Lyrics") or []):
        raise CleanupError("there are no lyrics to clean up yet")
    if api_key is None:
        api_key, _ = find_key()
    if not api_key and ask is None:
        raise CleanupError("no Claude API key: add one with Set Key… (it's kept in ~/.lyricsync)")
    words = words_for(document, load_words(words_path))
    answer = (ask or _ask_claude)(api_key or "", _request_text(words, document, note, title, artist), log)

    lines: list[LyricLine] = []
    previous = -1
    for item in answer.get("lines") or []:
        first, last = int(item.get("first_word", -1)), int(item.get("last_word", -1))
        text = str(item.get("text", "")).strip()
        if not text:
            continue
        if not (0 <= first <= last < len(words)) or first <= previous:
            raise CleanupError("Claude's lines didn't match the song's words; nothing was changed")
        previous = last
        lines.append(LyricLine(text=text, start=words[first].start, end=words[last].end))
    if not lines:
        raise CleanupError("Claude returned no lines; nothing was changed")
    return _rebuild(document, lines, duration), str(answer.get("notes") or "").strip()
