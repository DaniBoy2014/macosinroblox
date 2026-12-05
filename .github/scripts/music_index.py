"""Writes music-index.json: every file in the music folder with its git id and
size, as committed. macOS in Roblox reads it to see what's new instead of
asking GitHub's API, which only allows 60 requests an hour per internet
address.

It also checks the music tree's JSON files (info.json and lyrics) and says
which file and line is broken, and warns about pictures, lyrics or songs that
an info.json names but that aren't there. Broken JSON makes it exit with 1
(after writing the index), so GitHub marks the push with a red cross.

Run from anywhere inside the repo:  python .github/scripts/music_index.py
"""
from __future__ import annotations

import hashlib
import json
import re
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
MUSIC = "music/"
INDEX = ROOT / "music-index.json"
AUDIO = {".mp3", ".ogg", ".wav", ".flac", ".sound"}  # (.sound: a Roblox sound id)


def git(*args: str) -> str:
    return subprocess.run(["git", *args], cwd=ROOT, capture_output=True, text=True, check=True).stdout


def annotate(level: str, path: str, message: str, line: int | None = None, column: int | None = None) -> None:
    """A GitHub annotation (shown on the commit), plain text elsewhere."""
    where = f"file={path}" + (f",line={line}" if line else "") + (f",col={column}" if column else "")
    print(f"::{level} {where}::{message}")


def committed_files() -> list[dict]:
    files = []
    for record in git("ls-tree", "-r", "-l", "-z", "HEAD", "--", MUSIC).split("\0"):
        if not record:
            continue
        meta, path = record.split("\t", 1)
        _mode, kind, sha, size = meta.split()
        if kind == "blob":
            files.append({"path": path[len(MUSIC):], "sha": sha, "size": int(size)})
    files.sort(key=lambda item: item["path"].lower())
    return files


def is_local_name(value: object) -> bool:
    """A picture or file named by path (not a link, asset id or number)."""
    return (isinstance(value, str) and value.strip() != ""
            and not re.match(r"^\s*(https?://|rbx\w*://|\d+\s*$)", value))


def check(files: list[dict]) -> int:
    present = {item["path"].lower() for item in files}
    errors = 0
    for item in files:
        path = item["path"]
        if not path.lower().endswith(".json"):
            continue
        shown = MUSIC + path
        # (as committed, whatever the checkout did to line endings)
        data = subprocess.run(["git", "cat-file", "blob", item["sha"]], cwd=ROOT, capture_output=True, check=True).stdout
        try:
            text = data.decode("utf-8")
            document = json.loads(text)
        except UnicodeDecodeError:
            annotate("error", shown, "Not UTF-8 text. Save it as UTF-8.")
            errors += 1
            continue
        except json.JSONDecodeError as exc:
            hint = " (a missing comma at the end of the line before?)" if "Expecting ',' delimiter" in exc.msg else ""
            annotate("error", shown, f"Not valid JSON: {exc.msg}{hint}. macOS skips this file until it's fixed.",
                     exc.lineno, exc.colno)
            errors += 1
            continue

        if not path.lower().endswith("info.json") or not isinstance(document, dict):
            continue
        folder = path.rsplit("/", 1)[0] + "/" if "/" in path else ""

        def missing(name: str) -> bool:
            relative = name.strip().replace("\\", "/").removeprefix("./")
            return (folder + relative).lower() not in present and relative.lower() not in present

        for key in ("image", "cover"):
            if is_local_name(document.get(key)) and missing(document[key]):
                annotate("warning", shown, f'"{key}": "{document[key]}" isn\'t in {MUSIC}{folder or ""}')
        songs = document.get("songs")
        entries = (songs.items() if isinstance(songs, dict)
                   else ((entry.get("file"), entry) for entry in songs if isinstance(entry, dict)) if isinstance(songs, list)
                   else ())
        for name, entry in entries:
            if not isinstance(name, str) or not isinstance(entry, dict):
                continue
            if Path(name).suffix.lower() in AUDIO and missing(name):
                annotate("warning", shown, f'The song "{name}" isn\'t in {MUSIC}{folder}')
            for key in ("image", "cover", "lyrics"):
                if is_local_name(entry.get(key)) and missing(entry[key]):
                    annotate("warning", shown, f'"{name}": "{key}": "{entry[key]}" isn\'t in {MUSIC}{folder}')
    return errors


def main() -> int:
    files = committed_files()
    version = hashlib.sha1("\n".join(f"{item['path']} {item['sha']}" for item in files).encode()).hexdigest()
    index = {
        "about": "Made by .github/scripts/music_index.py after every change to music/. Don't edit it by hand.",
        "version": version,
        "commit": git("rev-parse", "HEAD").strip(),
        "files": files,
    }
    old = None
    if INDEX.exists():
        try:
            old = json.loads(INDEX.read_text(encoding="utf-8"))
        except (OSError, json.JSONDecodeError):
            old = None
    if not (isinstance(old, dict) and old.get("version") == version):
        INDEX.write_text(json.dumps(index, indent=1, ensure_ascii=False) + "\n", encoding="utf-8")
        print(f"music-index.json: {len(files)} files, version {version[:12]}")
    else:
        print("music-index.json is already up to date")
    errors = check(files)
    if errors:
        print(f"{errors} broken JSON file(s) in {MUSIC}: see the errors above")
    return 1 if errors else 0


if __name__ == "__main__":
    sys.exit(main())
