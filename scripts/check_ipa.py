#!/usr/bin/env python3
"""Checks that an IPA holds everything the app needs. Runs on macOS and Linux.

Usage: check_ipa.py <file.ipa> <version>      Exits with 1 and names what is missing.
"""
import plistlib
import struct
import sys
import zipfile

APP = "Payload/VoxHarmony.app/"
PARTS = {
    "Assets.car": "the icon and colours",
    "PrivacyInfo.xcprivacy": "the privacy manifest",
    "THIRD_PARTY_NOTICES.md": "the third-party licences",
    "NMPModel.mlmodelc": "the compiled Basic Pitch model",
    "guide.md": "the user guide",
    "Bravura.otf": "the music font",
    "GeneralUser-GS.sf2": "the sounds of the instruments",
}
LARGEST = 45_000_000
AUDIO = (".m4a", ".mp3", ".mp4", ".mov", ".wav", ".caf", ".aac", ".aiff", ".flac")


def problems(path, version):
    with zipfile.ZipFile(path) as ipa:
        sizes = {i.filename: i.file_size for i in ipa.infolist()}
        if APP + "Info.plist" not in sizes:
            yield f"Missing: {APP}Info.plist"
            return
        info = plistlib.loads(ipa.read(APP + "Info.plist"))
        for key, expected in {"CFBundleIdentifier": "com.rvmendillo.voxharmony", "CFBundleShortVersionString": version,
                              "MinimumOSVersion": "17.0", "CFBundleDisplayName": "VoxHarmony"}.items():
            if info.get(key) != expected:
                yield f"Wrong: {key} is {info.get(key)!r}, not {expected!r}"
        for key, what in {"NSMicrophoneUsageDescription": "using the microphone", "NSCameraUsageDescription": "using the camera",
                          "NSPhotoLibraryAddUsageDescription": "saving a video to the photos"}.items():
            if not info.get(key):
                yield f"Missing: the reason for {what}"
        if "audio" not in info.get("UIBackgroundModes", []):
            yield "Missing: the audio background mode"
        if not info.get("CFBundleIcons"):
            yield "Missing: the app icon in Info.plist"
        program = APP + info.get("CFBundleExecutable", "VoxHarmony")
        if program not in sizes:
            yield "Missing: the program itself"
        else:
            code = ipa.read(program)
            magic, processor = struct.unpack("<II", code[:8])
            if (magic, processor) != (0xFEEDFACF, 0x0100000C):
                yield "Wrong: the program is not built for iPhone and iPad (arm64)"
            if b"SyntheticVoice" in code:
                yield "Unexpected: the test voice is inside the app (AD-11)"
        for name, what in PARTS.items():
            inside = [f for f in sizes if f == APP + name or f.startswith(APP + name + "/")]
            if not any(sizes[f] for f in inside):
                yield f"Missing: {what} ({name})"
        for name in sizes:
            if name.lower().endswith(AUDIO):
                yield f"Unexpected: an audio file ({name})"
    if (size := sum(i.compress_size for i in zipfile.ZipFile(path).infolist())) > LARGEST:
        yield f"Too large: {size / 1e6:.1f} MB, the limit is {LARGEST / 1e6:.0f} MB"


if __name__ == "__main__":
    found = list(problems(sys.argv[1], sys.argv[2]))
    print("\n".join(found) if found else f"The IPA is complete: version {sys.argv[2]}.")
    sys.exit(1 if found else 0)
