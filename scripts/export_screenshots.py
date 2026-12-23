#!/usr/bin/env python3
"""Copies the pictures out of a test result and gives them the names that the tests chose.

Usage: export_screenshots.py <Tests.xcresult> <folder>      (macOS, needs xcresulttool)
"""
import json
import pathlib
import re
import shutil
import subprocess
import sys
import tempfile

result, target = sys.argv[1], pathlib.Path(sys.argv[2])
target.mkdir(parents=True, exist_ok=True)
with tempfile.TemporaryDirectory() as folder:
    subprocess.run(["xcrun", "xcresulttool", "export", "attachments", "--path", result, "--output-path", folder], check=True)
    count = 0
    for test in json.loads((pathlib.Path(folder) / "manifest.json").read_text()):
        for item in test.get("attachments", []):
            # "iphone-takes_0_1F2E….png" becomes "iphone-takes.png".
            name = re.sub(r"_\d+_[0-9A-F-]{36}(?=\.\w+$)", "", item["suggestedHumanReadableName"])
            if name.startswith(("iphone-", "ipad-")):
                shutil.copy(pathlib.Path(folder) / item["exportedFileName"], target / name)
                count += 1
print(f"{count} pictures in {target}")
sys.exit(0 if count else 1)
