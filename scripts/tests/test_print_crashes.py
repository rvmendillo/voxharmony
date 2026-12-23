import json
import pathlib
import sys
import unittest

sys.path.insert(0, str(pathlib.Path(__file__).parents[1]))
from print_crashes import describe  # noqa: E402


class PrintCrashes(unittest.TestCase):
    def test_names_the_reason_and_the_crashed_thread(self):
        body = {"procName": "VoxHarmony", "captureTime": "2026-12-23", "faultingThread": 1,
                "exception": {"type": "EXC_BREAKPOINT", "signal": "SIGTRAP"}, "termination": {"indicator": "Trace/BPT trap: 5"},
                "asi": {"libswiftCore.dylib": ["Fatal error: Index out of range"]}, "usedImages": [{"name": "libswiftCore.dylib"}, {"name": "VoxHarmony"}],
                "threads": [{"frames": [{"imageIndex": 1, "symbol": "main"}]},
                            {"name": "audio", "frames": [{"imageIndex": 1, "symbol": "Mixer.render", "symbolLocation": 12, "sourceFile": "Mixer.swift", "sourceLine": 7},
                                                         {"imageIndex": 0, "imageOffset": 255}]}]}
        text = "\n".join(describe(json.dumps({"app_name": "VoxHarmony"}) + "\n" + json.dumps(body)))
        self.assertIn("EXC_BREAKPOINT, SIGTRAP", text)
        self.assertIn("Fatal error: Index out of range", text)
        self.assertIn("VoxHarmony  Mixer.render + 12 (Mixer.swift:7)", text)
        self.assertIn("libswiftCore.dylib  0xff", text)
        self.assertNotIn("main", text)

    def test_reads_a_report_with_little_in_it(self):
        self.assertEqual(describe("{}\n{}")[0], "None at None")


if __name__ == "__main__":
    unittest.main()
