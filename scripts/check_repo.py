#!/usr/bin/env python3
"""Checks the rules of the constitution that can be read from the files of this repository.

Usage: check_repo.py [folder]      Exits with 1 and a list when a rule is broken.
"""
import pathlib
import re
import subprocess
import sys

AUDIO_ENDINGS = {".3gp", ".aac", ".ac3", ".aif", ".aiff", ".alac", ".amr", ".ape", ".au", ".caf", ".dts", ".flac", ".m4a", ".m4b", ".m4v", ".mid",
                 ".mka", ".mkv", ".mov", ".mp2", ".mp3", ".mp4", ".oga", ".ogg", ".opus", ".ra", ".sf2", ".sf3", ".snd", ".tta", ".wav", ".weba", ".webm", ".wma", ".wv"}
# First bytes of MP3 (with and without tags), raw AAC, FLAC, Ogg, CAF, AIFF, AMR, Matroska and WebM, Windows Media, Sun audio, WavPack, Monkey's Audio.
AUDIO_STARTS = (b"ID3", b"\xff\xfb", b"\xff\xf3", b"\xff\xf2", b"\xff\xf1", b"\xff\xf9", b"fLaC", b"OggS", b"caff", b"FORM", b"#!AMR",
                b"\x1a\x45\xdf\xa3", b"\x30\x26\xb2\x75", b".snd", b"wvpk", b"MAC ")
NETWORK = re.compile(r"\b(URLSession|URLRequest|URLProtocol|NWConnection|NWListener|NWBrowser|CFNetwork|CFSocket|CFStream\w*|"
                     r"WKWebView|SFSafariViewController|AsyncImage|MultipeerConnectivity|NSURLConnection|import Network)\b|https?://")
IMPORT = re.compile(r"^\s*(?:@\w+(?:\([^)]*\))?\s+)*import\s+(?:(?:struct|class|enum|protocol|func|var|let|typealias)\s+)?(\w+)", re.M)


def is_audio(path):
    if path.suffix.lower() in AUDIO_ENDINGS:
        return True
    with path.open("rb") as file:
        start = file.read(16)
    return start.startswith(AUDIO_STARTS) or (start[:4] == b"RIFF" and start[8:12] == b"WAVE") or start[4:8] == b"ftyp"


def problems(root):
    listed = subprocess.run(["git", "ls-files", "-z", "--cached", "--others", "--exclude-standard"], cwd=root, capture_output=True, check=True)
    files = [root / name for name in listed.stdout.decode().split("\0") if name and (root / name).is_file()]
    for path in files:
        if is_audio(path):
            yield f"{path.relative_to(root)}: an audio file. Singing and songs stay out of the repository (constitution III)."
    for path in files:
        name = path.relative_to(root).as_posix()
        if path.suffix != ".swift":
            continue
        text = path.read_text(encoding="utf-8")
        if name.startswith("VoxCore/Sources/VoxCore/"):
            for module in set(IMPORT.findall(text)) - {"Foundation"}:
                yield f"{name}: imports {module}. VoxCore uses Foundation only (AD-1)."
        if name.startswith(("App/Sources/", "VoxCore/Sources/")):
            for number, line in enumerate(text.splitlines(), 1):
                if NETWORK.search(line):
                    yield f"{name}:{number}: networking. The app makes no network request (INV-2)."
    project, log = root / "project.yml", root / "CHANGELOG.md"
    if project.exists():
        version = re.search(r'MARKETING_VERSION: "([\d.]+)"', project.read_text())
        latest = re.search(r"^## ([\d.]+)", log.read_text(), re.M) if log.exists() else None
        if not version or not latest or version.group(1) != latest.group(1):
            yield "CHANGELOG.md: the newest entry must be the version in project.yml."


if __name__ == "__main__":
    found = list(problems(pathlib.Path(sys.argv[1] if len(sys.argv) > 1 else ".").resolve()))
    print("\n".join(found) if found else "Repository rules hold.")
    sys.exit(1 if found else 0)
