"""The checks must fail when a rule is broken, so each rule is broken here once."""
import pathlib
import plistlib
import struct
import subprocess
import sys
import tempfile
import unittest
import zipfile

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent.parent))
import check_ipa  # noqa: E402
import check_repo  # noqa: E402


class Repository(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.root = pathlib.Path(folder.name)
        subprocess.run(["git", "init", "-q"], cwd=self.root, check=True)
        self.write("project.yml", 'MARKETING_VERSION: "1.2.0"\n')
        self.write("CHANGELOG.md", "# Changelog\n\n## 1.2.0\n\n## 1.1.0\n")
        self.write("VoxCore/Sources/VoxCore/A.swift", "import Foundation\n")
        self.write("App/Sources/B.swift", "import SwiftUI\nimport AVFoundation\n")

    def write(self, name, content):
        path = self.root / name
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_bytes(content if isinstance(content, bytes) else content.encode())

    def found(self):
        return " ".join(check_repo.problems(self.root))

    def test_a_clean_repository_passes(self):
        self.assertEqual(self.found(), "")

    def test_audio_is_found_by_name_and_by_content(self):
        self.write("take.m4a", b"")
        self.write("Tests/data.bin", b"RIFF\0\0\0\0WAVEfmt ")
        self.write("raw", b"\xff\xf1\x50\x80")
        self.write("memo.amr", b"#!AMR\n")
        self.assertIn("take.m4a: an audio file", self.found())
        for name in ("Tests/data.bin", "raw", "memo.amr"):
            self.assertIn(f"{name}: an audio file", self.found())

    def test_apple_frameworks_stay_out_of_the_core(self):
        self.write("VoxCore/Sources/VoxCore/A.swift", "import Foundation\n@preconcurrency import AVFoundation\n")
        self.assertIn("imports AVFoundation", self.found())

    def test_networking_is_found(self):
        self.write("App/Sources/B.swift", "let task = URLSession.shared\n")
        self.assertIn("App/Sources/B.swift:1: networking", self.found())
        self.write("App/Sources/B.swift", 'let page = "https://example.com"\n')
        self.assertIn("networking", self.found())

    def test_the_changelog_follows_the_version(self):
        self.write("project.yml", 'MARKETING_VERSION: "1.3.0"\n')
        self.assertIn("CHANGELOG.md", self.found())


class Package(unittest.TestCase):
    def ipa(self, without=None, extra=None, **changes):
        info = {"CFBundleIdentifier": "com.rvmendillo.voxharmony", "CFBundleShortVersionString": "1.2.0", "MinimumOSVersion": "17.0",
                "CFBundleDisplayName": "VoxHarmony", "NSMicrophoneUsageDescription": "To record.", "NSCameraUsageDescription": "To film.", "NSPhotoLibraryAddUsageDescription": "To save.", "UIBackgroundModes": ["audio"],
                "CFBundleIcons": {"CFBundlePrimaryIcon": {}}, "CFBundleExecutable": "VoxHarmony", **changes}
        parts = {"Info.plist": plistlib.dumps(info, fmt=plistlib.FMT_BINARY), "VoxHarmony": struct.pack("<II", 0xFEEDFACF, 0x0100000C)}
        for name in check_ipa.PARTS:
            parts[name + "/data" if name.endswith("mlmodelc") else name] = b"x"
        parts.update(extra or {})
        file = tempfile.NamedTemporaryFile(suffix=".ipa")
        self.addCleanup(file.close)
        with zipfile.ZipFile(file, "w") as z:
            for name, data in parts.items():
                if without is None or not name.startswith(without):
                    z.writestr(check_ipa.APP + name, data)
        file.flush()
        return " ".join(check_ipa.problems(file.name, "1.2.0"))

    def test_a_complete_ipa_passes(self):
        self.assertEqual(self.ipa(), "")

    def test_every_missing_part_is_named(self):
        for name in check_ipa.PARTS:
            self.assertIn(f"({name})", self.ipa(without=name))
        self.assertIn("Info.plist", self.ipa(without="Info.plist"))
        self.assertIn("the program itself", self.ipa(without="VoxHarmony"))

    def test_wrong_values_are_named(self):
        self.assertIn("CFBundleShortVersionString", self.ipa(CFBundleShortVersionString="1.1.0"))
        self.assertIn("microphone", self.ipa(NSMicrophoneUsageDescription=""))
        self.assertIn("camera", self.ipa(NSCameraUsageDescription=""))
        self.assertIn("photos", self.ipa(NSPhotoLibraryAddUsageDescription=""))
        self.assertIn("arm64", self.ipa(extra={"VoxHarmony": struct.pack("<II", 0xFEEDFACF, 0x01000007)}))

    def test_audio_inside_is_refused(self):
        self.assertIn("audio file", self.ipa(extra={"song.mp3": b"x"}))

    def test_the_test_voice_is_refused(self):
        self.assertIn("test voice", self.ipa(extra={"VoxHarmony": struct.pack("<II", 0xFEEDFACF, 0x0100000C) + b"...SyntheticVoice..."}))


if __name__ == "__main__":
    unittest.main()
