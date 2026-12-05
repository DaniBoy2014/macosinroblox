#!/usr/bin/env python3
"""
PC helper for macOS in Roblox (coolui.lua)

Roblox can't see your PC or play YouTube by itself, so this small program
does those parts and talks to the game at http://127.0.0.1:8765. Only your
own PC can reach it. It does three things:

- YouTube: finds and searches videos with yt-dlp, decodes them with ffmpeg,
  and hands the YouTube app its pictures (raw frames) and sound (short mp3
  files). It can also download a video as an .mp4 (into "YouTube downloads"
  next to this file), which then plays from that file. When YouTube refuses
  yt-dlp (asking it to sign in, for example), it tries YouTube's other apps,
  then the public Invidious and Piped servers.
- Battery and Wi-Fi: the menu bar, Control Center and System Settings show
  your PC's real battery and network (Wi-Fi name and signal, or Ethernet).
- Roblox sounds: Roblox only hands most sounds' audio to a signed-in account,
  but the Roblox app keeps a copy of every sound it plays. Lyric Studio's
  Auto-Sync gets a sound from that copy (found by its length).
- Wireless devices: the Batteries widget shows the charge of your headphones,
  mouse or keyboard. Logitech devices come from Logitech G HUB (when it's
  running); Bluetooth devices from Windows (or ioreg on a Mac, upower on Linux).
- Safari: a real web browser. It runs Microsoft Edge (or Google Chrome)
  hidden, with its own profile in "Browser profile" next to this file, and
  shows its pages in the game; your clicks, scrolling and typing go back to it.

Needs:  Python 3.9 or newer
        yt-dlp   (pip install -U yt-dlp)
        ffmpeg   (on your PATH: https://ffmpeg.org/download.html)
        Pillow   (pip install pillow) makes Safari faster; without it the
                 pages are decoded with ffmpeg
        Microsoft Edge or Google Chrome, for Safari

Run it with   python macos_helper.py   and leave it open while you use macOS.
"""

import base64
import collections
import glob
import io
import json
import os
import re
import shutil
import socket
import struct
import subprocess
import sys
import tempfile
import threading
import time
import urllib.error
import urllib.request
import uuid
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import parse_qs, quote_plus, urlparse

try:
    import yt_dlp
except ImportError:  # (battery, Wi-Fi and Safari still work; YouTube says what's missing)
    yt_dlp = None

try:
    from PIL import Image
except ImportError:
    Image = None

HOST, PORT = "127.0.0.1", 8765
VERSION = 5
AUDIO_SEGMENT = 10  # seconds of sound per mp3 file (a video)
LIVE_SEGMENT = 5  # the same for a live stream, which can only be watched once a file is finished
LIVE_BEHIND = LIVE_SEGMENT + 2  # so a live stream plays this many seconds behind the newest picture
AHEAD = 8  # seconds of pictures to decode ahead of what's been asked for...
AHEAD_BYTES = 256 * 1024 * 1024  # ...but no more than this much memory of them
LIVE_KEEP = 12  # seconds of pictures a live stream keeps before dropping old ones
IDLE_STOP = 30  # a session nobody asks about for this long is stopped
CHUNK = 10 * 1024 * 1024  # YouTube slows down single requests for more than this
DOWNLOADS = os.path.join(os.path.dirname(os.path.abspath(__file__)), "YouTube downloads")
DOWNLOAD_INDEX = os.path.join(DOWNLOADS, "downloads.json")
BROWSER = {"User-Agent": "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0 Safari/537.36"}

# YouTube's own search filters (the "sp" parameter): videos only, live now,
# and videos under 4 minutes (with "#shorts" in the search, mostly Shorts)
FILTERS = {"video": "EgIQAQ%3D%3D", "live": "EgJAAQ%3D%3D", "shorts": "EgQQARgB"}

# When YouTube turns yt-dlp away, these of YouTube's own apps are tried next
OTHER_CLIENTS = ("tv", "mweb", "web_safari", "web_embedded")
# ...and then these public servers (more are looked up each time)
INVIDIOUS = ["https://yt.chocolatemoo53.com", "https://inv.thepixora.com"]
PIPED = ["https://api.piped.private.coffee", "https://pipedapi.kavin.rocks"]
# What YouTube says when it won't serve a video to a program like this one
BLOCKED = re.compile(r"sign in|not a bot|cookies|confirm your age|age.restricted|login required|http error 403|forbidden"
                     r"|po.token|requested format is not available|unable to extract|nsig|player response", re.I)


def log(*parts):
    print(time.strftime("%H:%M:%S"), *parts, flush=True)


def ydl(options=None):
    if yt_dlp is None:
        raise RuntimeError("yt-dlp isn't installed. Install it with:  pip install -U yt-dlp")
    settings = {"quiet": True, "no_warnings": True, "skip_download": True, "noprogress": True}
    settings.update(options or {})
    return yt_dlp.YoutubeDL(settings)


def thumbnail(video_id):
    return f"https://i.ytimg.com/vi/{video_id}/mqdefault.jpg"


def json_get(url, timeout=12):
    with urllib.request.urlopen(urllib.request.Request(url, headers=BROWSER), timeout=timeout) as response:
        return json.loads(response.read().decode("utf-8"))


def short_error(error):
    text = re.sub(r"\x1b\[[0-9;]*m", "", str(error)).replace("ERROR: ", "").strip()
    return re.sub(r"^\[youtube\] [\w-]+: ", "", text)[:200]


# ---------- Downloads on disk ----------

download_lock = threading.Lock()


def read_index():
    try:
        with open(DOWNLOAD_INDEX, encoding="utf-8") as file:
            return json.load(file)
    except (OSError, ValueError):
        return {}


def write_index(index):
    os.makedirs(DOWNLOADS, exist_ok=True)
    temporary = DOWNLOAD_INDEX + ".tmp"
    with open(temporary, "w", encoding="utf-8") as file:
        json.dump(index, file, indent=1)
    os.replace(temporary, DOWNLOAD_INDEX)


def downloaded_file(video_id):
    """The finished download of a video, if there is one."""
    for path in glob.glob(os.path.join(glob.escape(DOWNLOADS), f"*[[]{video_id}[]].*")):
        if path.rsplit(".", 1)[-1].lower() in ("mp4", "mkv", "webm", "mov") and os.path.getsize(path) > 0:
            return path
    return None


def probe(path):
    """A file's length, picture size and frame rate (ffprobe)."""
    result = subprocess.run(
        ["ffprobe", "-v", "error", "-print_format", "json", "-show_format", "-show_streams", path],
        capture_output=True, timeout=30)
    data = json.loads(result.stdout or b"{}")
    video = next((s for s in data.get("streams", []) if s.get("codec_type") == "video"), {})
    has_audio = any(s.get("codec_type") == "audio" for s in data.get("streams", []))
    fps = 0.0
    try:
        top, bottom = (video.get("avg_frame_rate") or "0/1").split("/")
        fps = float(top) / float(bottom) if float(bottom) else 0.0
    except ValueError:
        pass
    return {
        "duration": float((data.get("format") or {}).get("duration") or 0) or None,
        "width": video.get("width"), "height": video.get("height"), "fps": fps, "audio": has_audio,
    }


# ---------- Search ----------

def search(query, kind, limit):
    """Videos, Shorts or live streams for a query, newest YouTube ranking first."""
    if kind == "shorts":
        query = query + " #shorts"
    url = "https://www.youtube.com/results?search_query=" + quote_plus(query) + "&sp=" + FILTERS.get(kind, FILTERS["video"])
    with ydl({"extract_flat": "in_playlist", "playlistend": limit * 3}) as y:
        info = y.extract_info(url, download=False)
    results = []
    for entry in info.get("entries") or []:
        video_id = entry.get("id")
        if not video_id or len(video_id) != 11:
            continue
        short = "/shorts/" in (entry.get("url") or "")
        live = entry.get("live_status") == "is_live"
        duration = entry.get("duration")
        if kind == "shorts" and not (short or (duration and duration <= 180)):
            continue
        if kind == "live" and not live:
            continue
        results.append({
            "id": video_id,
            "title": entry.get("title") or "",
            "channel": entry.get("channel") or entry.get("uploader") or "",
            "duration": duration,
            "views": entry.get("view_count") or entry.get("concurrent_view_count"),
            "live": live,
            "short": short or kind == "shorts",
            "thumbnail": thumbnail(video_id),
            "downloaded": downloaded_file(video_id) is not None,
        })
        if len(results) >= limit:
            break
    return results


# ---------- Finding a video's streams ----------

def ytdlp_info(video_id, choice, client=None):
    options = {"format": choice}
    if client:
        options["extractor_args"] = {"youtube": {"player_client": [client]}}
    with ydl(options) as y:
        return y.sanitize_info(y.extract_info("https://www.youtube.com/watch?v=" + video_id, download=False))


def instances(listing, parse, builtin):
    """Public servers of a kind: the ones listed online now, then our own list."""
    found = []
    try:
        found = [uri.rstrip("/") for uri in parse(json_get(listing, 8)) if uri]
    except Exception:
        pass
    return found + [uri for uri in builtin if uri not in found]


def invidious_streams(video_id, limit, dimension):
    """(info, video format, audio format) from a public Invidious server, or raises."""
    servers = instances("https://api.invidious.io/instances.json?sort_by=type,health",
                        lambda data: [i[1]["uri"] for i in data if i[1].get("api") and i[1].get("type") == "https"], INVIDIOUS)
    problems = []
    for server in servers[:6]:
        try:
            data = json_get(f"{server}/api/v1/videos/{video_id}?local=true", 15)
        except Exception as error:
            problems.append(f"{server}: {short_error(error)}")
            continue

        def absolute(url):
            return url if url.startswith("http") else server + url

        videos, audios = [], []
        for fmt in data.get("adaptiveFormats") or []:
            kind = fmt.get("type") or ""
            size = re.match(r"(\d+)x(\d+)", fmt.get("size") or fmt.get("resolution") or "")
            if kind.startswith("video/mp4") and size:
                width, height = int(size.group(1)), int(size.group(2))
                videos.append({"url": absolute(fmt["url"]), "format_id": "inv" + str(fmt.get("itag")), "width": width, "height": height,
                               "vcodec": kind.split('codecs="')[-1].rstrip('"'), "acodec": "none", "fps": fmt.get("fps"),
                               "filesize": int(fmt["clen"]) if str(fmt.get("clen") or "").isdigit() else None, "http_headers": BROWSER})
            elif kind.startswith("audio/mp4"):
                audios.append({"url": absolute(fmt["url"]), "format_id": "inv" + str(fmt.get("itag")), "vcodec": "none",
                               "acodec": "mp4a", "abr": int(fmt.get("bitrate") or 0) // 1000,
                               "filesize": int(fmt["clen"]) if str(fmt.get("clen") or "").isdigit() else None, "http_headers": BROWSER})
        if not videos:
            for fmt in data.get("formatStreams") or []:
                size = re.match(r"(\d+)x(\d+)", fmt.get("size") or "")
                if size:
                    videos.append({"url": absolute(fmt["url"]), "format_id": "inv" + str(fmt.get("itag")), "width": int(size.group(1)),
                                   "height": int(size.group(2)), "vcodec": "avc1", "acodec": "mp4a", "fps": fmt.get("fps"), "http_headers": BROWSER})
        video = pick_video(videos, limit, dimension)
        if not video:
            problems.append(f"{server}: no playable streams")
            continue
        audio = None if video.get("acodec") != "none" else max(audios, key=lambda f: f.get("abr") or 0, default=None)
        info = {"title": data.get("title") or "", "channel": data.get("author") or "", "duration": data.get("lengthSeconds"),
                "is_live": bool(data.get("liveNow")), "width": video["width"], "height": video["height"]}
        return info, video, audio, "Invidious (" + urlparse(server).hostname + ")"
    raise RuntimeError("Invidious: " + ("; ".join(problems[:3]) or "no servers"))


def piped_streams(video_id, limit, dimension):
    """The same from a public Piped server."""
    servers = instances("https://piped-instances.kavin.rocks/", lambda data: [i.get("api_url") for i in data], PIPED)
    problems = []
    for server in servers[:6]:
        try:
            data = json_get(f"{server}/streams/{video_id}", 15)
        except Exception as error:
            problems.append(f"{server}: {short_error(error)}")
            continue
        videos = []
        for fmt in data.get("videoStreams") or []:
            if fmt.get("format") == "MPEG_4" and fmt.get("width") and fmt.get("height"):
                videos.append({"url": fmt["url"], "format_id": "piped" + str(fmt.get("itag")), "width": fmt["width"], "height": fmt["height"],
                               "vcodec": fmt.get("codec") or "avc1", "acodec": "none" if fmt.get("videoOnly") else "mp4a",
                               "fps": fmt.get("fps"), "filesize": fmt.get("contentLength") or None, "http_headers": BROWSER})
        audios = [{"url": fmt["url"], "format_id": "piped" + str(fmt.get("itag")), "vcodec": "none", "acodec": "mp4a",
                   "abr": int(fmt.get("bitrate") or 0) // 1000, "filesize": fmt.get("contentLength") or None, "http_headers": BROWSER}
                  for fmt in data.get("audioStreams") or [] if fmt.get("format") == "M4A"]
        video = pick_video(videos, limit, dimension)
        if not video:
            problems.append(f"{server}: no playable streams")
            continue
        audio = None if video.get("acodec") != "none" else max(audios, key=lambda f: f.get("abr") or 0, default=None)
        info = {"title": data.get("title") or "", "channel": data.get("uploader") or "", "duration": data.get("duration"),
                "is_live": bool(data.get("livestream")), "width": video["width"], "height": video["height"]}
        return info, video, audio, "Piped (" + urlparse(server).hostname + ")"
    raise RuntimeError("Piped: " + ("; ".join(problems[:3]) or "no servers"))


def pick_video(videos, limit, dimension):
    """The biggest picture within `limit` (H.264 first: quickest to decode)."""
    fitting = [v for v in videos if (v.get(dimension) or 0) <= limit] or videos
    if not fitting:
        return None
    return max(fitting, key=lambda v: ((v.get(dimension) or 0), "avc1" in str(v.get("vcodec"))))


def find_streams(video_id, limit, dimension):
    """(info, video format, audio format, where they came from). yt-dlp first,
    then YouTube's other apps, then the public servers, when YouTube refuses."""
    choice = (f"(bv*[{dimension}<={limit}][vcodec^=avc1]/bv*[{dimension}<={limit}])+(ba[ext=m4a]/ba[abr<=160]/ba)"
              f"/b[{dimension}<={limit}]/bv*+ba/b")
    problems = []
    for client in (None,) + OTHER_CLIENTS:
        try:
            info = ytdlp_info(video_id, choice, client)
        except Exception as error:
            problems.append(short_error(error))
            if not BLOCKED.search(str(error)):
                raise RuntimeError(short_error(error))
            continue
        parts = info.get("requested_formats") or [info]
        # (live streams list their sound's codec as unknown, so "no picture" is the test)
        video = next((p for p in parts if p.get("vcodec") not in (None, "none")), parts[0])
        audio = next((p for p in parts if p is not video and p.get("vcodec") in (None, "none")), None)
        if audio is None and video.get("acodec") != "none":
            audio = video
        return info, video, audio, "yt-dlp" + (f" ({client} app)" if client else "")
    for fallback in (invidious_streams, piped_streams):
        try:
            info, video, audio, via = fallback(video_id, limit, dimension)
            if audio is None and video.get("acodec") != "none":
                audio = video
            log(f"{video_id}: YouTube refused yt-dlp ({problems[0] if problems else '?'}), using {via}")
            return info, video, audio, via
        except Exception as error:
            problems.append(short_error(error))
    raise RuntimeError("YouTube wouldn't hand this video over, and the public servers couldn't either. " + (problems[0] if problems else ""))


# A video's streams for half an hour, so seeking doesn't look the video up again
stream_cache = {}
stream_lock = threading.Lock()


def video_streams(video_id, limit, dimension):
    key = (video_id, limit, dimension)
    with stream_lock:
        cached = stream_cache.get(key)
    if cached and time.time() - cached[0] < 1800:
        return cached[1]
    found = find_streams(video_id, limit, dimension)
    if not found[0].get("is_live"):  # (a live stream's links expire quickly)
        with stream_lock:
            stream_cache[key] = (time.time(), found)
    return found


def remote_size(fmt):
    """A stream's length in bytes (None if YouTube won't say)."""
    if fmt.get("_size"):
        return fmt["_size"]
    size = fmt.get("filesize")
    if not size:
        match = re.search(r"[?&]clen=(\d+)", fmt.get("url") or "")
        size = int(match.group(1)) if match else None
    if not size:
        request = urllib.request.Request(fmt["url"], headers={**(fmt.get("http_headers") or {}), "Range": "bytes=0-0"})
        with urllib.request.urlopen(request, timeout=20) as response:
            total = (response.headers.get("Content-Range") or "").rsplit("/", 1)[-1]
            size = int(total) if total.isdigit() else None
    fmt["_size"] = size
    return size


def copy_range(fmt, start, end, write, stopped=lambda: False):
    """Bytes start..end of a stream, fetched 10 MB at a time (as yt-dlp does,
    since YouTube slows down bigger requests), handed to write(). A problem
    fetching is tried again; one in write() (ffmpeg hung up) ends it."""
    position = start
    failures = 0
    while position <= end and not stopped():
        last = min(end, position + CHUNK - 1)
        request = urllib.request.Request(fmt["url"], headers={**(fmt.get("http_headers") or {}), "Range": f"bytes={position}-{last}"})
        before = position
        try:
            response = urllib.request.urlopen(request, timeout=30)
        except (urllib.error.URLError, TimeoutError, ConnectionError) as error:
            response, problem = None, error
        if response is not None:
            problem = None
            with response:
                while position <= last and not stopped():
                    try:
                        data = response.read(min(256 * 1024, last - position + 1))
                    except (urllib.error.URLError, TimeoutError, ConnectionError) as error:
                        problem = error
                        break
                    if not data:
                        break
                    write(data)
                    position += len(data)
            if problem is None and position <= last:
                return position  # (the stream ended: it was shorter than we were told)
        if position > before:
            failures = 0
        elif problem is not None:
            failures += 1
            if failures > 3:
                raise RuntimeError(short_error(problem))
            time.sleep(1)
    return position


# ---------- Playback ----------

class Session:
    """One video playing from `start` seconds: an ffmpeg decoding pictures
    into memory, and one cutting the sound into mp3 files. A video is read
    from its download if there is one, otherwise through /source here (which
    fetches it from YouTube a piece at a time, so ffmpeg can seek in it);
    a live stream comes in short pieces that ffmpeg can fetch itself."""

    def __init__(self, video_id, start, width, height, fps):
        self.id = uuid.uuid4().hex[:12]
        self.video_id = video_id
        self.start = max(0.0, start)
        self.width, self.height = width, height
        self.frame_size = width * height * 4
        self.frames = collections.deque()  # (index, bytes)
        self.wanted = 0  # the first frame the game still needs
        self.video_done = False
        self.audio_done = False
        self.closed = False
        self.cond = threading.Condition()
        self.last_seen = time.time()
        self.folder = tempfile.mkdtemp(prefix="coolui_youtube_")
        self.processes = []
        self.sources = {}
        vertical = height > width
        local = downloaded_file(video_id)
        if local:
            facts = probe(local)
            saved = read_index().get(video_id, {})
            info = {"title": saved.get("title") or "", "channel": saved.get("channel") or "", "duration": facts["duration"],
                    "is_live": False, "width": facts["width"], "height": facts["height"]}
            source_fps = facts["fps"]
            via = "download"
            video_input = audio_input = ["-i", local]
            has_audio = facts["audio"]
        else:
            # Sharper when scaled down from a bigger picture than the one shown
            dimension = "width" if vertical else "height"
            target = width if vertical else height
            limit = 480 if target <= 300 else 720 if target <= 600 else 1080
            info, video, audio, via = video_streams(video_id, limit, dimension)
            source_fps = video.get("fps") or 0
            has_audio = audio is not None
            if info.get("is_live"):
                video_input = header_args(video) + ["-i", video["url"]]
                audio_input = (header_args(audio) + ["-i", audio["url"]]) if audio else None
            else:
                self.sources = {"video": video, "audio": audio}
                video_input = ["-i", f"http://{HOST}:{PORT}/source?session={self.id}&kind=video"]
                audio_input = ["-i", f"http://{HOST}:{PORT}/source?session={self.id}&kind=" + ("audio" if audio is not video else "video")]
        self.live = bool(info.get("is_live"))
        # No more pictures a second than the video has (a 25 fps video stays 25)
        self.fps = max(5, min(fps, round(source_fps))) if source_fps and source_fps >= 5 else fps
        self.segment = LIVE_SEGMENT if self.live else AUDIO_SEGMENT
        self.ahead = max(self.fps * 2, min(self.fps * AHEAD, AHEAD_BYTES // self.frame_size))
        self.info = {
            "session": self.id,
            "id": video_id,
            "title": info.get("title") or "",
            "channel": info.get("channel") or info.get("uploader") or "",
            "duration": None if self.live else info.get("duration"),
            "live": self.live,
            "width": width,
            "height": height,
            "fps": self.fps,
            "start": 0 if self.live else self.start,
            "segment": self.segment,
            "sourceWidth": info.get("width"),
            "sourceHeight": info.get("height"),
            "thumbnail": thumbnail(video_id),
            "downloaded": local is not None,
            "via": via,
        }
        seek = ["-ss", f"{self.start:.3f}"] if self.start > 0 and not self.live else []

        picture = (
            f"scale={width}:{height}:force_original_aspect_ratio=decrease:flags=lanczos,"
            f"pad={width}:{height}:(ow-iw)/2:(oh-ih)/2:color=black,fps={self.fps}"
        )
        self.video_process = subprocess.Popen(
            ["ffmpeg", "-nostdin", "-loglevel", "error"] + seek + video_input
            + ["-an", "-vf", picture, "-f", "rawvideo", "-pix_fmt", "rgba", "pipe:1"],
            stdin=subprocess.DEVNULL, stdout=subprocess.PIPE, stderr=subprocess.PIPE)
        self.processes.append(self.video_process)
        threading.Thread(target=self._read_pictures, daemon=True).start()
        threading.Thread(target=self._report, args=(self.video_process, "pictures"), daemon=True).start()

        if has_audio and audio_input:
            self.audio_process = subprocess.Popen(
                ["ffmpeg", "-nostdin", "-loglevel", "error"] + seek + audio_input
                + ["-vn", "-ac", "2", "-ar", "44100", "-c:a", "libmp3lame", "-b:a", "160k",
                   "-f", "segment", "-segment_time", str(self.segment), "-reset_timestamps", "1",
                   os.path.join(self.folder, "seg%05d.mp3")],
                stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.PIPE)
            self.processes.append(self.audio_process)
            threading.Thread(target=self._wait_for_audio, daemon=True).start()
            threading.Thread(target=self._report, args=(self.audio_process, "sound"), daemon=True).start()
        else:
            self.audio_done = True
            self.info["silent"] = True
        where = "live" if self.live else "from %.0fs" % self.start
        log(f"playing {video_id} ({where}) at {width}x{height} {self.fps}fps via {via}")

    def _report(self, process, what):
        """ffmpeg's complaints, in this window (not when it was stopped on purpose)"""
        output = process.stderr.read().decode("utf-8", "replace").strip()
        if output and not self.closed:
            log(f"{self.video_id} {what}: {output.splitlines()[-1][:200]}")

    def _read_pictures(self):
        index = 0
        stream = self.video_process.stdout
        while True:
            data = stream.read(self.frame_size)
            if not data or len(data) < self.frame_size:
                break
            with self.cond:
                # A video waits for the game to catch up; live just drops old pictures
                while not self.closed and not self.live and index - self.wanted > self.ahead:
                    self.cond.wait(0.5)
                if self.closed:
                    break
                self.frames.append((index, data))
                while self.live and len(self.frames) > self.fps * LIVE_KEEP:
                    self.frames.popleft()
                index += 1
                self.cond.notify_all()
        with self.cond:
            self.video_done = True
            self.cond.notify_all()

    def _wait_for_audio(self):
        self.audio_process.wait()
        self.audio_done = True

    def pictures(self, first, most, wait):
        """Up to `most` pictures from number `first` on (fewer if they aren't
        decoded yet). Returns (number of the first one sent, list, finished)."""
        self.last_seen = time.time()
        with self.cond:
            self.wanted = max(self.wanted, first)
            self.cond.notify_all()
            deadline = time.time() + wait
            while (not self.video_done and (not self.frames or self.frames[-1][0] < first)
                   and time.time() < deadline):
                self.cond.wait(0.1)
            # A live stream starts with a burst of the last several seconds. Watch
            # LIVE_BEHIND seconds behind the newest picture rather than at the start
            # of the burst (or the oldest pictures would be dropped just as they're
            # needed), which also gives each sound file time to finish.
            if self.live and self.frames and first < self.frames[-1][0] - self.fps * (LIVE_BEHIND + 3):
                first = max(self.frames[0][0], self.frames[-1][0] - self.fps * LIVE_BEHIND)
                self.wanted = first
            # What's been asked past is no longer needed
            while self.frames and self.frames[0][0] < first and not self.live:
                self.frames.popleft()
            chosen = [frame for frame in self.frames if frame[0] >= first][:most]
            if not chosen and self.live and self.frames:
                # The game fell behind a live stream: send the oldest we still have
                chosen = list(self.frames)[:most]
            finished = self.video_done and (not self.frames or self.frames[-1][0] < first + len(chosen))
        start = chosen[0][0] if chosen else first
        return start, [data for _, data in chosen], finished

    def sound(self, number):
        """The mp3 for audio segment `number`, "wait" if it isn't finished, or None past the end."""
        self.last_seen = time.time()
        path = os.path.join(self.folder, f"seg{number:05d}.mp3")
        following = os.path.join(self.folder, f"seg{number + 1:05d}.mp3")
        if os.path.exists(path) and (os.path.exists(following) or self.audio_done):
            with open(path, "rb") as file:
                return file.read()
        if self.audio_done and not os.path.exists(path):
            return None
        return "wait"

    def close(self):
        with self.cond:
            self.closed = True
            self.cond.notify_all()
        for process in self.processes:
            try:
                process.kill()
            except Exception:
                pass
        shutil.rmtree(self.folder, ignore_errors=True)


def header_args(fmt):
    headers = fmt.get("http_headers") or {}
    if not headers:
        return []
    return ["-headers", "".join(f"{key}: {value}\r\n" for key, value in headers.items())]


sessions = {}
sessions_lock = threading.Lock()


def janitor():
    while True:
        time.sleep(5)
        with sessions_lock:
            stale = [s for s in sessions.values() if time.time() - s.last_seen > IDLE_STOP]
            for session in stale:
                del sessions[session.id]
        for session in stale:
            log(f"stopped {session.video_id} (nothing asked for it)")
            session.close()
        if browser.idle():
            log("closed Safari's browser (the game stopped asking for it)")
            browser.close()


# ---------- Downloading ----------

jobs = {}  # video id -> {"state": "downloading"/"failed", "percent", "error", "title", ...}


def start_download(video_id):
    with download_lock:
        job = jobs.get(video_id)
        if job and job["state"] == "downloading":
            return job
        if downloaded_file(video_id):
            return {"state": "done"}
        job = {"id": video_id, "state": "downloading", "percent": 0, "error": None, "title": "", "via": None}
        jobs[video_id] = job
    threading.Thread(target=download, args=(video_id, job), daemon=True).start()
    return job


def download(video_id, job):
    """yt-dlp (up to 1080p, H.264 first), YouTube's other apps, then the public servers."""
    os.makedirs(DOWNLOADS, exist_ok=True)
    problems = []
    try:
        for client in (None,) + OTHER_CLIENTS:
            try:
                info, path = ytdlp_download(video_id, job, client)
                return finish_download(video_id, job, info, path, "yt-dlp" + (f" ({client} app)" if client else ""))
            except Exception as error:
                problems.append(short_error(error))
                if not BLOCKED.search(str(error)):
                    raise RuntimeError(short_error(error))
                log(f"download {video_id}: YouTube refused ({short_error(error)[:80]}), trying another way")
        for fallback in (invidious_streams, piped_streams):
            try:
                info, video, audio, via = fallback(video_id, 1080, "height")
                path = api_download(video_id, job, info, video, audio)
                return finish_download(video_id, job, info, path, via)
            except Exception as error:
                problems.append(short_error(error))
                log(f"download {video_id}: {short_error(error)[:120]}")
        raise RuntimeError("YouTube wants a sign-in for this video, and the public servers couldn't get it either. " + problems[0])
    except Exception as error:
        job["state"], job["error"] = "failed", short_error(error)
        log(f"download {video_id} failed: {job['error']}")
        for leftover in glob.glob(os.path.join(glob.escape(DOWNLOADS), f"*{video_id}*.part")) + glob.glob(os.path.join(glob.escape(DOWNLOADS), f".{video_id}.*")):
            try:
                os.remove(leftover)
            except OSError:
                pass


def ytdlp_download(video_id, job, client):
    seen = []

    def progress(status):
        name = status.get("filename") or ""
        if name not in seen:
            seen.append(name)
        if status.get("status") == "downloading":
            total = status.get("total_bytes") or status.get("total_bytes_estimate") or 0
            part = (status.get("downloaded_bytes") or 0) / total if total else 0
            # (the picture comes first and is most of it, then the sound)
            stage = seen.index(name)
            job["percent"] = round(min(98, (part * 85) if stage == 0 else (85 + part * 13)), 1)

    options = {
        "format": "bv*[height<=1080][vcodec^=avc1]+ba[ext=m4a]/bv*[height<=1080]+ba/b[height<=1080]/b",
        "merge_output_format": "mp4", "outtmpl": os.path.join(DOWNLOADS, "%(title).80B [%(id)s].%(ext)s"),
        "windowsfilenames": True, "noplaylist": True, "quiet": True, "no_warnings": True, "noprogress": True,
        "progress_hooks": [progress], "retries": 3,
    }
    if client:
        options["extractor_args"] = {"youtube": {"player_client": [client]}}
    with yt_dlp.YoutubeDL(options) as y:
        info = y.extract_info("https://www.youtube.com/watch?v=" + video_id, download=True)
        job["title"] = info.get("title") or ""
    path = downloaded_file(video_id)
    if not path:
        raise RuntimeError("yt-dlp finished but the file isn't there")
    return {"title": info.get("title"), "channel": info.get("channel") or info.get("uploader"),
            "duration": info.get("duration"), "height": info.get("height")}, path


def api_download(video_id, job, info, video, audio):
    """Fetches the streams a public server handed over and joins them into an mp4."""
    job["title"] = info.get("title") or job["title"]
    parts = [video] + ([audio] if audio and audio is not video else [])
    sizes = [remote_size(part) or 0 for part in parts]
    total = sum(sizes) or 1
    done_before = 0
    files = []
    for part, size in zip(parts, sizes):
        path = os.path.join(DOWNLOADS, f".{video_id}.{part['format_id']}.part")
        with open(path, "wb") as file:
            counted = [0]

            def write(data, file=file, counted=counted):
                file.write(data)
                counted[0] += len(data)
                job["percent"] = round(min(98, (done_before + counted[0]) * 98 / total), 1)

            copy_range(part, 0, (size or 1 << 40) - 1, write)
        done_before += size
        files.append(path)
    safe = re.sub(r'[<>:"/\\|?*\x00-\x1f]', "", info.get("title") or video_id)[:80].strip() or video_id
    final = os.path.join(DOWNLOADS, f"{safe} [{video_id}].mp4")
    inputs = sum((["-i", path] for path in files), [])
    result = subprocess.run(["ffmpeg", "-nostdin", "-loglevel", "error", "-y"] + inputs + ["-c", "copy", "-movflags", "+faststart", final],
                            capture_output=True, timeout=600)
    for path in files:
        try:
            os.remove(path)
        except OSError:
            pass
    if result.returncode != 0 or not os.path.exists(final):
        raise RuntimeError("couldn't join the picture and sound: " + result.stderr.decode("utf-8", "replace")[-160:])
    return final


def finish_download(video_id, job, info, path, via):
    with download_lock:
        index = read_index()
        facts = probe(path)
        index[video_id] = {
            "title": info.get("title") or job.get("title") or "", "channel": info.get("channel") or "",
            "duration": facts["duration"] or info.get("duration"), "height": facts["height"], "width": facts["width"],
            "file": os.path.basename(path), "via": via, "saved": int(time.time()),
        }
        write_index(index)
    job.update(state="done", percent=100, via=via)
    log(f"downloaded {video_id} ({facts['width']}x{facts['height']}) via {via}: {path}")


def download_list():
    """Finished downloads (newest first) and the ones still going or failed."""
    index = read_index()
    out = []
    for video_id, saved in index.items():
        path = downloaded_file(video_id)
        if path:
            out.append({"id": video_id, "title": saved.get("title") or "", "channel": saved.get("channel") or "",
                        "duration": saved.get("duration"), "quality": f"{min(saved.get('width') or 0, saved.get('height') or 0)}p",
                        "short": (saved.get("height") or 0) > (saved.get("width") or 0), "via": saved.get("via"),
                        "size": os.path.getsize(path), "state": "done", "saved": saved.get("saved") or 0, "thumbnail": thumbnail(video_id)})
    out.sort(key=lambda item: -item["saved"])
    for video_id, job in list(jobs.items()):
        if job["state"] != "done" and not any(item["id"] == video_id for item in out):
            out.insert(0, {"id": video_id, "title": job.get("title") or "", "state": job["state"], "percent": job.get("percent"),
                           "error": job.get("error"), "thumbnail": thumbnail(video_id)})
    return out


# ---------- Pictures ----------
# Roblox only edits pictures of up to 1024 pixels a side, and only PNGs and
# JPEGs, so Lyric Studio has bigger ones (or WebPs and GIFs) shrunk here.

MAX_UPLOAD = 64 * 1024 * 1024


def fit_picture(data, limit):
    """(bytes, content type): `data` as a JPEG or PNG of at most `limit` pixels a side."""
    if Image is not None:
        picture = Image.open(io.BytesIO(data))
        picture.seek(0)  # (a GIF's first frame)
        see_through = picture.mode in ("RGBA", "LA", "P") and (picture.mode != "P" or "transparency" in picture.info)
        picture = picture.convert("RGBA" if see_through else "RGB")
        picture.thumbnail((limit, limit), Image.LANCZOS)
        out = io.BytesIO()
        if see_through:
            picture.save(out, "PNG", optimize=True)
            return out.getvalue(), "image/png"
        picture.save(out, "JPEG", quality=92)
        return out.getvalue(), "image/jpeg"
    done = subprocess.run(["ffmpeg", "-v", "error", "-i", "pipe:0", "-frames:v", "1",
                           "-vf", f"scale='min({limit},iw)':'min({limit},ih)':force_original_aspect_ratio=decrease",
                           "-f", "image2", "-c:v", "png", "pipe:1"],
                          input=data, capture_output=True, timeout=30,
                          creationflags=0x08000000 if os.name == "nt" else 0)
    if not done.stdout.startswith(b"\x89PNG"):
        raise RuntimeError("that picture couldn't be read")
    return done.stdout, "image/png"


# ---------- Battery and network ----------

status_cache = {"at": 0, "value": None}
status_lock = threading.Lock()


def run_quiet(args, timeout=4):
    """A command's output, or "" if it couldn't run. (No console window flashes on Windows.)"""
    try:
        flags = 0x08000000 if os.name == "nt" else 0  # CREATE_NO_WINDOW
        done = subprocess.run(args, capture_output=True, timeout=timeout, creationflags=flags)
        return done.stdout.decode("utf-8", "replace")
    except Exception:
        return ""


def battery_status():
    """{percent, charging, plugged, minutes_left} or None when the PC has no battery."""
    if os.name == "nt":
        import ctypes

        class PowerStatus(ctypes.Structure):
            _fields_ = [("ac", ctypes.c_ubyte), ("flag", ctypes.c_ubyte), ("percent", ctypes.c_ubyte),
                        ("saver", ctypes.c_ubyte), ("seconds", ctypes.c_ulong), ("full_seconds", ctypes.c_ulong)]

        status = PowerStatus()
        if not ctypes.windll.kernel32.GetSystemPowerStatus(ctypes.byref(status)):
            return None
        if status.flag & 128 or status.percent == 255:  # (128: no battery, like a desktop PC)
            return None
        seconds = status.seconds if status.seconds != 0xFFFFFFFF else None
        return {"percent": status.percent, "charging": bool(status.flag & 8), "plugged": status.ac == 1,
                "minutes_left": seconds // 60 if seconds else None, "saver": status.saver == 1}
    if sys.platform == "darwin":
        text = run_quiet(["pmset", "-g", "batt"])
        found = re.search(r"(\d+)%;\s*([\w ]+);\s*(\d+:\d+|\(no estimate\))?", text)
        if not found:
            return None
        state = found.group(2).strip().lower()
        left = found.group(3) or ""
        minutes = int(left.split(":")[0]) * 60 + int(left.split(":")[1]) if ":" in left else None
        return {"percent": int(found.group(1)), "charging": state == "charging", "plugged": "AC Power" in text,
                "minutes_left": minutes, "saver": False}
    for folder in glob.glob("/sys/class/power_supply/BAT*"):
        try:
            percent = int(open(os.path.join(folder, "capacity")).read())
            state = open(os.path.join(folder, "status")).read().strip().lower()
            return {"percent": percent, "charging": state == "charging", "plugged": state in ("charging", "full", "not charging"),
                    "minutes_left": None, "saver": False}
        except (OSError, ValueError):
            continue
    return None


def network_status():
    """{"wifi": {connected, ssid, signal, radio} or None, "ethernet": bool, "wifi_on": bool}"""
    result = {"wifi": None, "ethernet": False, "wifi_on": False}
    if os.name == "nt":
        text = run_quiet(["netsh", "wlan", "show", "interfaces"])
        fields = {}
        for line in text.splitlines():
            if ":" in line:
                key, _, value = line.partition(":")
                fields.setdefault(key.strip().lower(), value.strip())
        if "state" in fields:
            connected = fields.get("state", "").lower() == "connected"
            signal = re.match(r"(\d+)", fields.get("signal", ""))
            radio_off = "off" in fields.get("radio status", "").lower()
            result["wifi_on"] = not radio_off
            result["wifi"] = {"connected": connected, "ssid": fields.get("ssid") if connected else None,
                              "signal": int(signal.group(1)) if signal else None, "radio": fields.get("radio type")}
        # Ethernet: any wired adapter that's up (not Wi-Fi, not a virtual one)
        for line in run_quiet(["netsh", "interface", "show", "interface"]).splitlines():
            parts = line.split(None, 3)
            if len(parts) == 4 and parts[1].lower() == "connected":
                name = parts[3].lower()
                if not any(word in name for word in ("wi-fi", "wifi", "wlan", "wireless", "vmware", "virtual", "vethernet", "loopback", "bluetooth")):
                    result["ethernet"] = True
    elif sys.platform == "darwin":
        text = run_quiet(["networksetup", "-getairportnetwork", "en0"])
        found = re.search(r"Current Wi-Fi Network:\s*(.+)", text)
        result["wifi_on"] = "power" not in text.lower() or "on" in run_quiet(["networksetup", "-getairportpower", "en0"]).lower()
        result["wifi"] = {"connected": bool(found), "ssid": found.group(1).strip() if found else None, "signal": None, "radio": None}
    else:
        text = run_quiet(["nmcli", "-t", "-f", "ACTIVE,SSID,SIGNAL", "dev", "wifi"])
        for line in text.splitlines():
            active, _, rest = line.partition(":")
            ssid, _, signal = rest.rpartition(":")
            if active == "yes":
                result["wifi"] = {"connected": True, "ssid": ssid, "signal": int(signal) if signal.isdigit() else None, "radio": None}
                result["wifi_on"] = True
        result["ethernet"] = "ethernet:connected" in run_quiet(["nmcli", "-t", "-f", "TYPE,STATE", "dev"])
    return result


def system_status():
    """Battery and network, read at most every 3 seconds (netsh takes a moment)."""
    with status_lock:
        if status_cache["value"] is None or time.time() - status_cache["at"] > 3:
            status_cache["value"] = {"battery": battery_status(), "network": network_status()}
            status_cache["at"] = time.time()
        return dict(status_cache["value"], devices=devices_status())


# ---------- Wireless devices: headphones, mice, keyboards ----------
# For the Batteries widget. Logitech G HUB knows its devices' batteries (a
# headset on a LIGHTSPEED receiver, say) and answers on a local WebSocket;
# Windows knows Bluetooth devices' batteries; a Mac lists them with ioreg and
# Linux with upower. They're read in the background (G HUB every 15 seconds,
# the rest every minute) while the game keeps asking, so /status never waits.

GHUB_URL = "ws://127.0.0.1:9010/"
GHUB_KINDS = {"HEADSET": "headphones", "MOUSE": "mouse", "KEYBOARD": "keyboard", "GAMEPAD": "gamepad",
              "STEERING_WHEEL": "gamepad", "SPEAKER": "speaker", "MICROPHONE": "mic"}
# DEVPKEY_Bluetooth_Battery, and the key Windows sets True while a device is connected
BLUETOOTH_SCRIPT = r"""
$ErrorActionPreference = 'SilentlyContinue'
[Console]::OutputEncoding = [Text.Encoding]::UTF8
$devices = @(Get-PnpDevice -PresentOnly | Where-Object { $_.InstanceId -match '^(BTHENUM|BTHLE)\\' })
$found = @()
if ($devices.Count -gt 0) {
  foreach ($property in Get-PnpDeviceProperty -InstanceId $devices.InstanceId -KeyName '{104EA319-6EE2-4701-BD47-8DDBF425BBE5} 2') {
    if ($null -eq $property.Data) { continue }
    $device = $devices | Where-Object { $_.InstanceId -eq $property.InstanceId } | Select-Object -First 1
    $connected = (Get-PnpDeviceProperty -InstanceId $property.InstanceId -KeyName '{83DA6326-97A6-4088-9453-A1923F573B29} 15').Data
    $found += [pscustomobject]@{ name = $device.FriendlyName; percent = [int]$property.Data; connected = $connected; class = [string]$device.Class }
  }
}
ConvertTo-Json -Compress -InputObject @($found)
"""
devices_state = {"ghub": [], "ghub_at": 0, "other": [], "other_at": 0, "asked": 0, "thread": None}
devices_lock = threading.Lock()


def device_kind(name, hint=""):
    """headphones, mouse, keyboard, gamepad, speaker or device, from a name (and a class or type)"""
    text = f"{name} {hint}".lower()
    for kind, words in (("headphones", ("headphone", "headset", "earbud", "buds", "airpods", "audio", "hands-free", "wh-", "wf-")),
                        ("mouse", ("mouse", "trackpad", "mx master", "mx anywhere")),
                        ("keyboard", ("keyboard",)), ("gamepad", ("controller", "gamepad", "joystick", "xbox", "dualsense")),
                        ("speaker", ("speaker", "soundbar"))):
        if any(word in text for word in words):
            return kind
    return "device"


def ghub_devices():
    """Logitech G HUB's devices that report a battery ([] when G HUB isn't running)."""
    try:
        connection = WebSocket(GHUB_URL, {"Sec-WebSocket-Protocol": "json", "Origin": "file://"}, timeout=2)
    except (OSError, ConnectionError):
        return []
    found = []
    try:
        connection.sock.settimeout(3)

        def ask(path):
            connection.send(json.dumps({"msgId": path, "verb": "GET", "path": path}))
            while True:  # (G HUB says hello first, and may send other news)
                message = json.loads(connection.receive())
                if message.get("msgId") == path:
                    ok = (message.get("result") or {}).get("code") == "SUCCESS"
                    return (message.get("payload") or {}) if ok else None

        for info in (ask("/devices/list") or {}).get("deviceInfos") or []:
            if info.get("state") != "ACTIVE" or not info.get("id"):
                continue
            battery = ask(f"/battery/{info['id']}/state")
            percent = battery.get("percentage") if battery else None
            if not isinstance(percent, (int, float)):
                continue  # (a wired device, or one that's switched off)
            hours = battery.get("mileage")
            found.append({
                "name": info.get("givenName") or info.get("displayName") or "Logitech device",
                "kind": GHUB_KINDS.get(info.get("deviceType"), device_kind(info.get("displayName") or "")),
                "percent": max(0, min(100, int(percent))), "charging": bool(battery.get("charging")),
                "hours_left": hours if isinstance(hours, (int, float)) and battery.get("batteryMileageSupport") == "MILEAGE_SUPPORTED" else None,
                "via": info.get("displayConnectionType") or info.get("connectionType") or "Logitech",
            })
    except (OSError, ConnectionError, ValueError):
        pass
    finally:
        connection.close()
    return found


def other_devices():
    """Bluetooth devices (Windows), Bluetooth accessories (Mac) or upower's devices (Linux) with a battery."""
    found = []
    if os.name == "nt":
        text = run_quiet(["powershell", "-NoProfile", "-NonInteractive", "-Command", BLUETOOTH_SCRIPT], timeout=20).strip()
        try:
            listing = json.loads(text) if text else []
        except ValueError:
            listing = []
        seen = set()
        for item in listing if isinstance(listing, list) else [listing]:
            if not isinstance(item, dict) or item.get("connected") is False or not isinstance(item.get("percent"), int):
                continue
            # (a device has a node per service: "WH-1000XM4 Hands-Free AG", "WH-1000XM4 Avrcp Transport")
            name = re.sub(r"\s+(hands-free( ag)?( audio)?|avrcp transport|stereo|a2dp.*)$", "", str(item.get("name") or "Bluetooth device"), flags=re.I)
            if name.lower() in seen:
                continue
            seen.add(name.lower())
            found.append({"name": name, "kind": device_kind(name, item.get("class") or ""), "percent": max(0, min(100, item["percent"])),
                          "charging": False, "hours_left": None, "via": "Bluetooth"})
    elif sys.platform == "darwin":
        name = None
        for line in run_quiet(["ioreg", "-r", "-l", "-k", "BatteryPercent"], timeout=8).splitlines():
            product = re.search(r'"Product" = "(.+)"', line)
            if product:
                name = product.group(1)
            percent = re.search(r'"BatteryPercent" = (\d+)', line)
            if percent and name:
                found.append({"name": name, "kind": device_kind(name), "percent": int(percent.group(1)), "charging": False,
                              "hours_left": None, "via": "Bluetooth"})
                name = None
    else:
        for path in run_quiet(["upower", "-e"]).split():
            if "battery_BAT" in path or "line_power" in path or "DisplayDevice" in path:
                continue  # (the PC's own battery and charger)
            fields = {}
            for line in run_quiet(["upower", "-i", path]).splitlines():
                key, _, value = line.partition(":")
                fields.setdefault(key.strip(), value.strip())
            percent = re.match(r"(\d+)", fields.get("percentage", ""))
            if percent:
                name = fields.get("model") or fields.get("native-path") or "Device"
                found.append({"name": name, "kind": device_kind(name, path), "percent": int(percent.group(1)),
                              "charging": fields.get("state") == "charging", "hours_left": None, "via": "Bluetooth"})
    return found


def devices_reader():
    while time.time() - devices_state["asked"] < 60:  # (stops once the game stops asking)
        now = time.time()
        if now - devices_state["ghub_at"] >= 15:
            devices_state["ghub"], devices_state["ghub_at"] = ghub_devices(), now
        if now - devices_state["other_at"] >= 60:
            try:
                devices_state["other"] = other_devices()
            except Exception as error:
                log("couldn't read the Bluetooth devices:", short_error(error))
            devices_state["other_at"] = time.time()
        time.sleep(1)
    with devices_lock:
        devices_state["thread"] = None


def devices_status():
    """[{name, kind, percent, charging, hours_left, via}], as last read (and keeps them being read)"""
    with devices_lock:
        devices_state["asked"] = time.time()
        if devices_state["thread"] is None:
            devices_state["thread"] = threading.Thread(target=devices_reader, daemon=True)
            devices_state["thread"].start()
    return devices_state["ghub"] + devices_state["other"]


# ---------- Roblox's own copy of a sound ----------
# Roblox's asset server only hands most sounds' audio to a signed-in account,
# so the game can't download it. The Roblox app itself can play it, though,
# and keeps a copy of everything it plays: in rbx-storage (behind a short
# "RBXH" header) and as plain files in Temp\Roblox\sounds. Once macOS has
# loaded a sound in the game, it asks for the copy whose length matches.

ROBLOX_AUDIO_MAGIC = (b"OggS", b"ID3", b"fLaC", b"RIFF")
roblox_lengths = {}  # path -> (size, mtime, seconds): ffprobe results, kept


def roblox_cache_folders():
    """Where the Roblox app keeps its copies on this PC."""
    home, temp = os.path.expanduser("~"), tempfile.gettempdir()
    if os.name == "nt":
        local = os.environ.get("LOCALAPPDATA", "")
        folders = [os.path.join(local, "Roblox", "rbx-storage"), os.path.join(temp, "Roblox", "sounds"),
                   os.path.join(local, "Temp", "Roblox", "sounds")]
    elif sys.platform == "darwin":
        folders = [os.path.join(home, "Library", "Roblox", "rbx-storage"), os.path.join(temp, "Roblox", "sounds")]
    else:  # (Sober, Roblox on Linux)
        folders = glob.glob(os.path.join(home, ".var", "app", "org.vinegarhq.Sober", "**", "rbx-storage"), recursive=True)
    return [folder for folder in dict.fromkeys(folders) if os.path.isdir(folder)]


def roblox_audio_start(head):
    """Where the audio starts in a cached file (after the RBXH header), or None if it isn't audio."""
    if head.startswith(ROBLOX_AUDIO_MAGIC) or head[:2] in (b"\xff\xfb", b"\xff\xf3", b"\xff\xf2", b"\xff\xfa"):
        return 0
    if head[:4] != b"RBXH":
        return None
    found = [at for at in (head.find(magic, 4) for magic in ROBLOX_AUDIO_MAGIC) if at != -1]
    if found:
        return min(found)
    for sync in (b"\xff\xfb", b"\xff\xf3", b"\xff\xf2", b"\xff\xfa"):  # (an mp3 with no tag)
        at = head.find(sync, 4)
        if at != -1:
            return at
    return None


def roblox_audio_length(path, start, size, mtime):
    known = roblox_lengths.get(path)
    if known and known[0] == size and known[1] == mtime:
        return known[2]
    text = run_quiet(["ffprobe", "-v", "error", "-skip_initial_bytes", str(start), "-show_entries", "format=duration",
                      "-of", "default=nw=1:nk=1", path], timeout=10).strip()
    try:
        seconds = float(text.splitlines()[0])
    except (ValueError, IndexError):
        seconds = None
    roblox_lengths[path] = (size, mtime, seconds)
    return seconds


def roblox_recent_files(folder, low, high):
    """rbx-storage's files that size, the 60 most recently used first, from the Roblox
    app's own index (rbx-storage.db notes when each was last used), or None
    when there's no index to read."""
    index = os.path.join(os.path.dirname(folder), "rbx-storage.db")
    if os.path.basename(folder) != "rbx-storage" or not os.path.isfile(index):
        return None
    try:
        import sqlite3
        connection = sqlite3.connect("file:" + index.replace("\\", "/") + "?mode=ro", uri=True, timeout=2)
        try:
            rows = connection.execute("SELECT lower(hex(id)), size FROM files WHERE content IS NULL AND size BETWEEN ? AND ? "
                                      "ORDER BY atime DESC LIMIT 60", (int(low), int(high))).fetchall()
        finally:
            connection.close()
    except Exception:
        return None
    return [os.path.join(folder, name[:2], name) for name, _ in rows]


def roblox_sound(seconds):
    """(audio bytes, kind) of the copy that's `seconds` long (the most recently used, if several are), or None."""
    if not shutil.which("ffprobe"):
        raise RuntimeError("ffprobe (part of ffmpeg) isn't on your PATH, so the helper can't tell Roblox's sounds apart")
    low, high = seconds * 2500, seconds * 60000 + 4096  # (20 to 480 kbps, plus a header)
    candidates = []
    for folder in roblox_cache_folders():
        recent = roblox_recent_files(folder, low, high)
        if recent is not None:
            # (the sound macOS just loaded is at the top)
            candidates.extend(recent)
            continue
        found = []
        for root, _, names in os.walk(folder):
            for name in names:
                path = os.path.join(root, name)
                try:
                    info = os.stat(path)
                except OSError:
                    continue
                if low <= info.st_size <= high:
                    found.append((info.st_mtime, path))
        found.sort(reverse=True)  # (newest first)
        candidates.extend(path for _, path in found[:60])
    tolerance = max(0.3, seconds * 0.003)
    for path in candidates:
        try:
            info = os.stat(path)
        except OSError:
            continue
        mtime, size = info.st_mtime, info.st_size
        try:
            with open(path, "rb") as handle:
                start = roblox_audio_start(handle.read(4096))
        except OSError:
            continue
        if start is None:
            continue
        length = roblox_audio_length(path, start, size, mtime)
        if length is not None and abs(length - seconds) <= tolerance:
            with open(path, "rb") as handle:
                handle.seek(start)
                data = handle.read()
            kind = "audio/ogg" if data[:4] == b"OggS" else "audio/wav" if data[:4] == b"RIFF" else "audio/flac" if data[:4] == b"fLaC" else "audio/mpeg"
            return data, kind
    return None


# ---------- Safari: a real browser, shown in the game ----------
# Edge or Chrome runs headless with its own profile. Its pages come over the
# DevTools protocol as JPEG pictures (only when something changes); they're
# turned into raw RGBA here, which the game paints into an EditableImage.
# Clicks, scrolling and typing go back the same way.

BROWSER_PROFILE = os.path.join(os.path.dirname(os.path.abspath(__file__)), "Browser profile")
BROWSER_IDLE = 180  # seconds without the game asking before the browser is closed
SEARCH_URL = "https://duckduckgo.com/?q="
SAME_TAB_SCRIPT = """(() => {
  // One tab: links and pop-ups that would open a new one open here instead
  window.open = function (url) {
    if (url) { location.href = new URL(url, location.href).href; }
    return window;
  };
  document.addEventListener("click", (event) => {
    const link = event.target && event.target.closest && event.target.closest("a[target]");
    if (link && link.target !== "_self") { link.target = "_self"; }
  }, true);
})();"""
KEYS = {
    "Enter": (13, "Enter", "\r"), "Backspace": (8, "Backspace", None), "Tab": (9, "Tab", None),
    "Escape": (27, "Escape", None), "Delete": (46, "Delete", None), "Home": (36, "Home", None), "End": (35, "End", None),
    "PageUp": (33, "PageUp", None), "PageDown": (34, "PageDown", None), "ArrowLeft": (37, "ArrowLeft", None),
    "ArrowUp": (38, "ArrowUp", None), "ArrowRight": (39, "ArrowRight", None), "ArrowDown": (40, "ArrowDown", None),
}


def find_browser():
    custom = os.environ.get("MACOS_HELPER_BROWSER")
    if custom and os.path.isfile(custom):
        return custom
    if os.name == "nt":
        roots = [os.environ.get(name) for name in ("PROGRAMFILES(X86)", "PROGRAMFILES", "LOCALAPPDATA")]
        for root in filter(None, roots):
            for tail in (r"Microsoft\Edge\Application\msedge.exe", r"Google\Chrome\Application\chrome.exe"):
                path = os.path.join(root, tail)
                if os.path.isfile(path):
                    return path
        return None
    if sys.platform == "darwin":
        for path in ("/Applications/Google Chrome.app/Contents/MacOS/Google Chrome",
                     "/Applications/Microsoft Edge.app/Contents/MacOS/Microsoft Edge",
                     "/Applications/Chromium.app/Contents/MacOS/Chromium"):
            if os.path.isfile(path):
                return path
        return None
    for name in ("google-chrome", "chromium", "chromium-browser", "microsoft-edge"):
        if shutil.which(name):
            return shutil.which(name)
    return None


def page_url(text):
    """What was typed in the address bar, as a link (or a search)."""
    text = text.strip()
    if re.match(r"(?i)^https?://", text) or text == "about:blank":
        return text
    if re.match(r"^[a-z][a-z0-9+.-]*:", text, re.I) and not re.match(r"^[\w.-]+:\d+", text):
        raise ValueError("Safari only opens web pages (http and https)")
    if " " not in text and ("." in text or text.startswith("localhost")):
        return ("http://" if text.startswith(("localhost", "127.")) else "https://") + text
    return SEARCH_URL + quote_plus(text)


class WebSocket:
    """Just enough of a WebSocket client for the DevTools protocol (and G HUB's)."""

    def __init__(self, url, headers=None, timeout=10):
        parts = urlparse(url)
        self.sock = socket.create_connection((parts.hostname, parts.port), timeout=timeout)
        key = base64.b64encode(os.urandom(16)).decode()
        path = parts.path + ("?" + parts.query if parts.query else "")
        extra = "".join(f"{name}: {value}\r\n" for name, value in (headers or {}).items())
        self.sock.sendall((f"GET {path} HTTP/1.1\r\nHost: {parts.hostname}:{parts.port}\r\nUpgrade: websocket\r\n"
                           f"Connection: Upgrade\r\nSec-WebSocket-Key: {key}\r\nSec-WebSocket-Version: 13\r\n{extra}\r\n").encode())
        self.buffer = bytearray()
        while b"\r\n\r\n" not in self.buffer:
            chunk = self.sock.recv(4096)
            if not chunk:
                raise ConnectionError("the browser closed the connection")
            self.buffer += chunk
        end = self.buffer.index(b"\r\n\r\n")
        status = bytes(self.buffer[:end]).split(b"\r\n")[0]
        del self.buffer[:end + 4]
        if b" 101" not in status:
            raise ConnectionError("the browser refused the connection: " + status.decode(errors="replace"))
        self.sock.settimeout(None)
        self.send_lock = threading.Lock()

    def _read(self, count):
        while len(self.buffer) < count:
            chunk = self.sock.recv(max(65536, count - len(self.buffer)))
            if not chunk:
                raise ConnectionError("the browser closed the connection")
            self.buffer += chunk
        data = bytes(self.buffer[:count])
        del self.buffer[:count]
        return data

    def _frame(self, opcode, payload):
        header = bytearray([0x80 | opcode])
        size = len(payload)
        if size < 126:
            header.append(0x80 | size)
        elif size < 65536:
            header.append(0x80 | 126)
            header += struct.pack(">H", size)
        else:
            header.append(0x80 | 127)
            header += struct.pack(">Q", size)
        mask = os.urandom(4)
        header += mask
        if size:
            repeated = (mask * (size // 4 + 1))[:size]
            payload = (int.from_bytes(payload, "big") ^ int.from_bytes(repeated, "big")).to_bytes(size, "big")
        with self.send_lock:
            self.sock.sendall(bytes(header) + payload)

    def send(self, text):
        self._frame(0x1, text.encode())

    def receive(self):
        message, kind = bytearray(), 1
        while True:
            first, second = self._read(2)
            size = second & 0x7F
            if size == 126:
                size = struct.unpack(">H", self._read(2))[0]
            elif size == 127:
                size = struct.unpack(">Q", self._read(8))[0]
            if second & 0x80:
                self._read(4)  # (servers don't mask, but just in case)
            data = self._read(size)
            opcode = first & 0x0F
            if opcode == 0x8:
                raise ConnectionError("the browser closed the connection")
            if opcode == 0x9:
                self._frame(0xA, data)
                continue
            if opcode == 0xA:
                continue
            if opcode in (0x1, 0x2):
                kind = opcode
            message += data
            if first & 0x80:
                return message.decode("utf-8", "replace") if kind == 1 else bytes(message)

    def close(self):
        try:
            self.sock.close()
        except OSError:
            pass


class DevTools:
    """Commands to a page over the DevTools protocol; events go to on_event (on the reading thread)."""

    def __init__(self, url, on_event):
        self.ws = WebSocket(url)
        self.on_event = on_event
        self.next_id = 0
        self.waiting = {}
        self.lock = threading.Lock()
        self.alive = True
        threading.Thread(target=self._read, daemon=True).start()

    def _read(self):
        try:
            while True:
                message = json.loads(self.ws.receive())
                if "id" in message:
                    waiter = self.waiting.pop(message["id"], None)
                    if waiter:
                        waiter[1] = message
                        waiter[0].set()
                elif "method" in message:
                    try:
                        self.on_event(message["method"], message.get("params", {}))
                    except Exception as error:
                        log("browser event failed:", short_error(error))
        except Exception:
            pass
        finally:
            self.alive = False
            for waiter in list(self.waiting.values()):
                waiter[0].set()

    def _send(self, method, params, waiter=None):
        with self.lock:
            self.next_id += 1
            if waiter:
                self.waiting[self.next_id] = waiter
            self.ws.send(json.dumps({"id": self.next_id, "method": method, "params": params or {}}))
            return self.next_id

    def call(self, method, params=None, timeout=15):
        waiter = [threading.Event(), None]
        sent = self._send(method, params, waiter)
        if not waiter[0].wait(timeout):
            self.waiting.pop(sent, None)
            raise TimeoutError(method + " took too long")
        answer = waiter[1]
        if answer is None:
            raise ConnectionError("the browser went away")
        if "error" in answer:
            raise RuntimeError(answer["error"].get("message", "the browser said no"))
        return answer.get("result", {})

    def notify(self, method, params=None):
        """Sends without waiting for the answer (safe from on_event)."""
        self._send(method, params)

    def close(self):
        self.alive = False
        self.ws.close()


def decode_jpeg(data, width, height):
    """A JPEG picture as raw RGBA bytes, width x height."""
    if Image is not None:
        picture = Image.open(io.BytesIO(data)).convert("RGBA")
        if picture.size != (width, height):
            picture = picture.resize((width, height), Image.BILINEAR)
        return picture.tobytes()
    done = subprocess.run(["ffmpeg", "-v", "error", "-f", "image2pipe", "-c:v", "mjpeg", "-i", "-",
                           "-vf", f"scale={width}:{height}", "-f", "rawvideo", "-pix_fmt", "rgba", "-"],
                          input=data, capture_output=True, timeout=10,
                          creationflags=0x08000000 if os.name == "nt" else 0)
    if len(done.stdout) != width * height * 4:
        raise RuntimeError("ffmpeg couldn't decode the page's picture")
    return done.stdout


class Browser:
    def __init__(self):
        self.lock = threading.RLock()
        self.process = None
        self.port = None
        self.tools = None
        self.width, self.height = 1024, 576
        self.casting = False
        self.main_frame = None
        self.loading = False
        self.url = ""
        self.last_seen = 0
        self.frame = None  # (rgba, width, height)
        self.seq = 0
        self.frame_changed = threading.Condition()
        self.jpeg = None
        self.jpeg_ready = threading.Event()
        threading.Thread(target=self._decode, daemon=True).start()

    def running(self):
        return self.tools is not None and self.tools.alive

    def _live_port(self):
        """The DevTools port of a browser running with Safari's profile, if one answers."""
        try:
            with open(os.path.join(BROWSER_PROFILE, "DevToolsActivePort")) as handle:
                port = int(handle.read().split()[0])
            urllib.request.urlopen(f"http://127.0.0.1:{port}/json/version", timeout=2).read()
            return port
        except (OSError, ValueError, IndexError):
            return None

    def _start(self):
        self.close()
        deadline = time.time() + 15
        # (one left running by an earlier helper is used as it is)
        port = self._live_port()
        if port is None:
            exe = find_browser()
            if not exe:
                raise RuntimeError("Safari needs Microsoft Edge or Google Chrome on this PC")
            os.makedirs(BROWSER_PROFILE, exist_ok=True)
            try:
                os.remove(os.path.join(BROWSER_PROFILE, "DevToolsActivePort"))
            except OSError:
                pass
            # (Edge's launcher exits straight away; the browser carries on by itself)
            self.process = subprocess.Popen(
                [exe, "--headless=new", "--remote-debugging-port=0", "--user-data-dir=" + BROWSER_PROFILE,
                 "--no-first-run", "--no-default-browser-check", "--mute-audio", "--disable-features=Translate",
                 f"--window-size={self.width},{self.height}", "about:blank"],
                stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
                creationflags=0x08000000 if os.name == "nt" else 0)
            while time.time() < deadline and port is None:
                time.sleep(0.15)
                port = self._live_port()
            if port is None:
                raise RuntimeError("the browser didn't start")
            log(f"Safari started ({os.path.basename(exe)})")
        self.port = port
        page = None
        while time.time() < deadline and page is None:
            try:
                targets = json.loads(urllib.request.urlopen(f"http://127.0.0.1:{port}/json/list", timeout=5).read())
                page = next((t for t in targets if t.get("type") == "page"), None)
            except Exception:
                pass
            if page is None:
                time.sleep(0.2)
        if page is None:
            raise RuntimeError("the browser has no page to show")
        self.tools = DevTools(page["webSocketDebuggerUrl"], self._event)
        self.tools.call("Page.enable")
        self.main_frame = self.tools.call("Page.getFrameTree")["frameTree"]["frame"]["id"]
        agent = self.tools.call("Browser.getVersion").get("userAgent", "")
        # (sites treat a "headless" browser as a robot)
        self.tools.call("Network.setUserAgentOverride", {"userAgent": agent.replace("HeadlessChrome", "Chrome")})
        self.tools.call("Page.addScriptToEvaluateOnNewDocument", {"source": SAME_TAB_SCRIPT})
        try:
            self.tools.call("Browser.setDownloadBehavior", {"behavior": "deny"})
        except Exception:
            pass
        self.casting = False

    def _event(self, method, params):
        if method == "Page.screencastFrame":
            self.tools.notify("Page.screencastFrameAck", {"sessionId": params.get("sessionId")})
            self.jpeg = base64.b64decode(params.get("data", ""))
            self.jpeg_ready.set()
        elif method == "Page.frameStartedLoading" and params.get("frameId") == self.main_frame:
            self.loading = True
        elif method in ("Page.frameStoppedLoading", "Page.loadEventFired") and params.get("frameId", self.main_frame) == self.main_frame:
            self.loading = False
        elif method == "Page.frameNavigated" and not params.get("frame", {}).get("parentId"):
            self.url = params["frame"].get("url", self.url)
        elif method == "Page.navigatedWithinDocument" and params.get("frameId") == self.main_frame:
            self.url = params.get("url", self.url)
        elif method == "Page.javascriptDialogOpening":
            # (an alert would stop the page until someone answers it)
            self.tools.notify("Page.handleJavaScriptDialog", {"accept": True})

    def _decode(self):
        while True:
            self.jpeg_ready.wait()
            self.jpeg_ready.clear()
            data, self.jpeg = self.jpeg, None
            if not data:
                continue
            width, height = self.width, self.height
            try:
                rgba = decode_jpeg(data, width, height)
            except Exception as error:
                log("couldn't decode a page picture:", short_error(error))
                continue
            with self.frame_changed:
                self.frame = (rgba, width, height)
                self.seq += 1
                self.frame_changed.notify_all()

    def open(self, width, height):
        """Starts the browser if it isn't running and sizes its page; returns the state."""
        width, height = max(200, min(1024, width)), max(150, min(1024, height))
        with self.lock:
            self.last_seen = time.time()
            if not self.running():
                self.width, self.height = width, height
                self._start()
            if (width, height) != (self.width, self.height) or not self.casting:
                self.width, self.height = width, height
                self.tools.call("Emulation.setDeviceMetricsOverride",
                                {"width": width, "height": height, "deviceScaleFactor": 1, "mobile": False})
                if self.casting:
                    self.tools.call("Page.stopScreencast")
                self.tools.call("Page.startScreencast", {"format": "jpeg", "quality": 85, "maxWidth": width,
                                                         "maxHeight": height, "everyNthFrame": 1})
                self.casting = True
                self._refresh_picture()
        return self.state()

    def _refresh_picture(self):
        """A picture right away (the screencast only sends one when something changes)."""
        def grab():
            try:
                shot = self.tools.call("Page.captureScreenshot", {"format": "jpeg", "quality": 85})
                self.jpeg = base64.b64decode(shot["data"])
                self.jpeg_ready.set()
            except Exception:
                pass
        threading.Thread(target=grab, daemon=True).start()

    def need(self):
        self.last_seen = time.time()
        if not self.running():
            raise RuntimeError("Safari isn't open")
        return self.tools

    def wait_frame(self, after, wait):
        self.last_seen = time.time()
        with self.frame_changed:
            if self.seq <= after and wait > 0:
                self.frame_changed.wait(wait)
            if self.frame is None or self.seq <= after:
                return None, self.seq
            return self.frame, self.seq

    def state(self):
        tools = self.need()
        history = tools.call("Page.getNavigationHistory", timeout=5)
        index, entries = history.get("currentIndex", 0), history.get("entries", [])
        entry = entries[index] if 0 <= index < len(entries) else {}
        url = entry.get("url") or self.url
        return {"url": "" if url == "about:blank" else url, "title": entry.get("title", ""), "loading": self.loading,
                "back": index > 0, "forward": index < len(entries) - 1, "seq": self.seq,
                "width": self.width, "height": self.height}

    def go(self, text):
        self.need().call("Page.navigate", {"url": page_url(text)})
        self.loading = True

    def step(self, offset):
        tools = self.need()
        history = tools.call("Page.getNavigationHistory")
        index = history.get("currentIndex", 0) + offset
        entries = history.get("entries", [])
        if 0 <= index < len(entries):
            tools.call("Page.navigateToHistoryEntry", {"entryId": entries[index]["id"]})

    def input(self, query):
        tools = self.need()
        kind = query.get("kind")
        modifiers = int(query.get("mods", "0"))
        if kind == "mouse":
            event = {"type": query.get("type", "mouseMoved"), "x": float(query.get("x", 0)), "y": float(query.get("y", 0)),
                     "modifiers": modifiers, "button": query.get("button", "none"), "buttons": int(query.get("buttons", "0")),
                     "clickCount": int(query.get("clicks", "0"))}
            if event["type"] == "mouseWheel":
                event["deltaX"], event["deltaY"] = float(query.get("dx", 0)), float(query.get("dy", 0))
            tools.call("Input.dispatchMouseEvent", event)
        elif kind == "text":
            text = query.get("text", "")
            if text:
                tools.call("Input.insertText", {"text": text})
        elif kind == "key":
            name = query.get("key", "")
            if name in KEYS:
                code, key, text = KEYS[name]
                code_name = key
            elif len(name) == 1 and name.isalpha():  # (with Ctrl: Ctrl+A and the like)
                code, key, text, code_name = ord(name.upper()), name.lower(), None, "Key" + name.upper()
            else:
                raise ValueError("unknown key " + name)
            down = {"type": "keyDown" if text else "rawKeyDown", "key": key, "code": code_name,
                    "windowsVirtualKeyCode": code, "nativeVirtualKeyCode": code, "modifiers": modifiers}
            if text:
                down["text"] = down["unmodifiedText"] = text
            tools.call("Input.dispatchKeyEvent", down)
            tools.call("Input.dispatchKeyEvent", {"type": "keyUp", "key": key, "code": code_name,
                                                  "windowsVirtualKeyCode": code, "nativeVirtualKeyCode": code,
                                                  "modifiers": modifiers})
        else:
            raise ValueError("unknown input")

    def idle(self):
        return self.tools is not None and time.time() - self.last_seen > BROWSER_IDLE

    def close(self):
        with self.lock:
            if self.port:
                # The whole browser, not just its page (killing the launcher leaves it running)
                try:
                    info = json.loads(urllib.request.urlopen(f"http://127.0.0.1:{self.port}/json/version", timeout=2).read())
                    socket_ = WebSocket(info["webSocketDebuggerUrl"])
                    socket_.send(json.dumps({"id": 1, "method": "Browser.close"}))
                    time.sleep(0.3)
                    socket_.close()
                except Exception:
                    pass
                self.port = None
            if self.tools:
                self.tools.close()
                self.tools = None
            if self.process and self.process.poll() is None:
                self.process.terminate()
                try:
                    self.process.wait(5)
                except subprocess.TimeoutExpired:
                    self.process.kill()
            self.process = None
            self.casting = False
            self.frame = None


browser = Browser()


# ---------- HTTP ----------

class Handler(BaseHTTPRequestHandler):
    server_version = "CooluiMacHelper/5"

    def log_message(self, *args):
        pass

    def reply(self, status, body=b"", kind="application/json", headers=None):
        if isinstance(body, (dict, list)):
            body = json.dumps(body).encode()
        elif isinstance(body, str):
            body = body.encode()
        self.send_response(status)
        self.send_header("Content-Type", kind)
        self.send_header("Content-Length", str(len(body)))
        for key, value in (headers or {}).items():
            self.send_header(key, str(value))
        self.end_headers()
        self.wfile.write(body)

    def do_POST(self):
        # (a POST's body, for the routes that take one: /image/fit)
        size = int(self.headers.get("Content-Length") or 0)
        if size > MAX_UPLOAD:
            return self.reply(413, {"error": "that's too big"})
        self.body = self.rfile.read(size) if size > 0 else b""
        self.do_GET()

    def do_GET(self):
        url = urlparse(self.path)
        query = {key: values[0] for key, values in parse_qs(url.query).items()}
        try:
            route = getattr(self, "route_" + url.path.strip("/").replace("/", "_"), None)
            if not route:
                return self.reply(404, {"error": "unknown path"})
            route(query)
        except (BrokenPipeError, ConnectionResetError, ConnectionAbortedError):
            pass  # (whoever asked has gone)
        except Exception as error:  # report it to the game instead of dropping the connection
            log("error:", url.path, short_error(error))
            try:
                self.reply(500, {"error": short_error(error)})
            except Exception:
                pass

    def session(self, query):
        with sessions_lock:
            return sessions.get(query.get("session", ""))

    def route_ping(self, query):
        self.reply(200, {"ok": True, "version": VERSION, "downloads": DOWNLOADS, "youtube": yt_dlp is not None,
                         "browser": find_browser() is not None})

    # ---- Pictures ----

    def route_image_fit(self, query):
        """The picture in the body, shrunk to fit max pixels a side, as a JPEG (a PNG if it's see-through)."""
        data = getattr(self, "body", b"")
        if not data:
            return self.reply(400, {"error": "send the picture as the body"})
        picture, kind = fit_picture(data, max(16, min(4096, int(query.get("max", "1024")))))
        self.reply(200, picture, kind)

    # ---- Battery and network ----

    def route_status(self, query):
        self.reply(200, system_status())

    # ---- Roblox sounds ----

    def route_roblox_sound(self, query):
        """The Roblox app's copy of a sound that's ?seconds= long (once the game has loaded it)."""
        try:
            seconds = float(query.get("seconds", ""))
        except ValueError:
            return self.reply(400, {"error": "say how many seconds long the sound is"})
        if not 0.5 <= seconds <= 3600:
            return self.reply(400, {"error": "that length doesn't look like a sound"})
        found = roblox_sound(seconds)
        if not found:
            return self.reply(404, {"error": "Roblox has no copy of a sound that long on this PC"})
        self.reply(200, found[0], found[1])

    # ---- Safari ----

    def route_browser_open(self, query):
        self.reply(200, browser.open(int(query.get("w", "1024")), int(query.get("h", "576"))))

    def route_browser_state(self, query):
        self.reply(200, browser.state())

    def route_browser_frame(self, query):
        frame, seq = browser.wait_frame(int(query.get("after", "-1")), min(2.0, float(query.get("wait", "0.5"))))
        if not frame:
            return self.reply(204, b"", "application/octet-stream", {"X-Seq": seq})
        self.reply(200, frame[0], "application/octet-stream", {"X-Seq": seq, "X-Width": frame[1], "X-Height": frame[2]})

    def route_browser_go(self, query):
        try:
            browser.go(query.get("url", ""))
        except ValueError as error:
            return self.reply(400, {"error": str(error)})
        self.reply(200, {"ok": True})

    def route_browser_back(self, query):
        browser.step(-1)
        self.reply(200, {"ok": True})

    def route_browser_forward(self, query):
        browser.step(1)
        self.reply(200, {"ok": True})

    def route_browser_reload(self, query):
        browser.need().call("Page.reload")
        self.reply(200, {"ok": True})

    def route_browser_stop(self, query):
        browser.need().call("Page.stopLoading")
        self.reply(200, {"ok": True})

    def route_browser_input(self, query):
        try:
            browser.input(query)
        except ValueError as error:
            return self.reply(400, {"error": str(error)})
        self.reply(200, {"ok": True})

    def route_browser_close(self, query):
        browser.close()
        self.reply(200, {"ok": True})

    def route_search(self, query):
        text = query.get("q", "").strip()
        kind = query.get("type", "video")
        limit = max(1, min(40, int(query.get("limit", "24"))))
        if not text:
            return self.reply(400, {"error": "empty search"})
        self.reply(200, {"results": search(text, kind, limit)})

    def route_play(self, query):
        video_id = query.get("id", "")
        if not re.fullmatch(r"[A-Za-z0-9_-]{11}", video_id):
            return self.reply(400, {"error": "that isn't a YouTube video id"})
        width = max(64, min(1024, int(query.get("w", "480"))))
        height = max(64, min(1024, int(query.get("h", "270"))))
        fps = max(5, min(30, int(query.get("fps", "24"))))
        session = Session(video_id, float(query.get("start", "0")), width, height, fps)
        with sessions_lock:
            sessions[session.id] = session
        self.reply(200, session.info)

    def route_source(self, query):
        """A video's stream for this session's ffmpeg, with seeking (Range)."""
        session = self.session(query)
        fmt = session.sources.get(query.get("kind", "")) if session else None
        if not fmt:
            return self.reply(404, {"error": "no such stream"})
        size = remote_size(fmt)
        start, end = 0, (size - 1) if size else (1 << 40)
        asked = re.match(r"bytes=(\d*)-(\d*)", self.headers.get("Range") or "")
        if asked:
            if asked.group(1):
                start = int(asked.group(1))
                if asked.group(2):
                    end = min(end, int(asked.group(2)))
            elif asked.group(2) and size:  # (the last n bytes)
                start = max(0, size - int(asked.group(2)))
        if size and start >= size:
            self.send_response(416)
            self.send_header("Content-Range", f"bytes */{size}")
            self.send_header("Content-Length", "0")
            self.end_headers()
            return
        self.send_response(206 if asked else 200)
        self.send_header("Content-Type", "application/octet-stream")
        self.send_header("Accept-Ranges", "bytes")
        if size:
            self.send_header("Content-Length", str(end - start + 1))
            if asked:
                self.send_header("Content-Range", f"bytes {start}-{end}/{size}")
        else:
            self.close_connection = True
        self.end_headers()
        copy_range(fmt, start, end, self.wfile.write, lambda: session.closed)

    def route_frames(self, query):
        session = self.session(query)
        if not session:
            return self.reply(404, {"error": "no such session"})
        first = int(query.get("from", "0"))
        most = max(1, min(60, int(query.get("max", "12"))))
        start, pictures, finished = session.pictures(first, most, float(query.get("wait", "2")))
        self.reply(200, b"".join(pictures), "application/octet-stream",
                   {"X-First": start, "X-Count": len(pictures), "X-Ended": 1 if finished else 0})

    def route_audio(self, query):
        session = self.session(query)
        if not session:
            return self.reply(404, {"error": "no such session"})
        data = session.sound(int(query.get("seg", "0")))
        if data is None:
            self.reply(410, {"error": "no more sound"})
        elif data == "wait":
            self.reply(202, {"wait": True})
        else:
            self.reply(200, data, "audio/mpeg")

    def route_stop(self, query):
        with sessions_lock:
            session = sessions.pop(query.get("session", ""), None)
        if session:
            session.close()
        self.reply(200, {"ok": True})

    def route_download(self, query):
        video_id = query.get("id", "")
        if not re.fullmatch(r"[A-Za-z0-9_-]{11}", video_id):
            return self.reply(400, {"error": "that isn't a YouTube video id"})
        job = start_download(video_id)
        self.reply(200, {"state": job["state"], "percent": job.get("percent"), "folder": DOWNLOADS})

    def route_downloads(self, query):
        self.reply(200, {"downloads": download_list(), "folder": DOWNLOADS})


def main():
    if not shutil.which("ffmpeg"):
        log("ffmpeg isn't on your PATH, so YouTube won't play. Install it: https://ffmpeg.org/download.html")
    if yt_dlp is None:
        log("yt-dlp isn't installed, so YouTube won't work. Install it with:  pip install -U yt-dlp")
    if not find_browser():
        log("No Microsoft Edge or Google Chrome found, so Safari won't work.")
    threading.Thread(target=janitor, daemon=True).start()
    # (on Windows, address reuse would let a second helper share the port with
    # the first, and the game would talk to whichever Windows picks)
    ThreadingHTTPServer.allow_reuse_address = os.name != "nt"
    try:
        server = ThreadingHTTPServer((HOST, PORT), Handler)
    except OSError:
        sys.exit(f"Something is already using port {PORT}: is the helper already running in another window?")
    server.daemon_threads = True
    log(f"PC helper for macOS in Roblox is running at http://{HOST}:{PORT}")
    log("It shows your battery, Wi-Fi and wireless devices, plays YouTube and runs Safari.")
    log(f"YouTube downloads go to {DOWNLOADS}")
    log("Leave this window open while you use macOS. Press Ctrl+C to stop.")
    try:
        server.serve_forever()
    except KeyboardInterrupt:
        pass
    finally:
        with sessions_lock:
            for session in sessions.values():
                session.close()
        browser.close()


if __name__ == "__main__":
    main()
