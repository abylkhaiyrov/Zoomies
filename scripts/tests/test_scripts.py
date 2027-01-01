import os
import shutil
import stat
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

SCRIPTS = Path(__file__).resolve().parent.parent
SOAK_HEADER = "timestamp,elapsed_s,cpu_percent,wakeups_per_s,pkg_idle_wakeups_per_s,footprint_mb\n"


def run(command, **options):
    return subprocess.run(command, capture_output=True, text=True, timeout=300, **options)


class TemporaryFolderTest(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.folder = Path(folder.name)


class NoDemoCheckTest(TemporaryFolderTest):
    def app(self, words):
        binary = self.folder / "Zoomies.app" / "Contents" / "MacOS" / "Zoomies"
        binary.parent.mkdir(parents=True)
        lines = ["#include <stdio.h>", "int main(void) {"]
        lines += [f'puts("{word}");' for word in words]
        lines += [f'puts("padding {index:06d} {"x" * 40}");' for index in range(20000)]
        lines += ["return 0; }"]
        source = self.folder / "main.c"
        source.write_text("\n".join(lines))
        subprocess.run(["clang", "-arch", "arm64", "-arch", "x86_64", "-O0", source, "-o", binary], check=True)
        return self.folder / "Zoomies.app"

    def test_a_demo_string_early_in_a_large_binary_fails(self):
        result = run([SCRIPTS / "check-no-demo.sh", self.app(["ZoomiesDemo"])])
        self.assertEqual(result.returncode, 1, result.stdout + result.stderr)
        self.assertIn("'ZoomiesDemo' found", result.stderr)

    def test_a_binary_without_demo_strings_passes(self):
        result = run([SCRIPTS / "check-no-demo.sh", self.app(["release"])])
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)


class NoCommentsCheckTest(TemporaryFolderTest):
    def check(self, swift):
        for name in ("scripts", "Packages", "Zoomies"):
            (self.folder / name).mkdir()
        shutil.copy(SCRIPTS / "check-no-comments.sh", self.folder / "scripts")
        (self.folder / "Zoomies" / "File.swift").write_text(swift)
        return run([self.folder / "scripts" / "check-no-comments.sh"])

    def test_a_comment_line_fails(self):
        self.assertEqual(self.check("let a = 1\n    // note\n").returncode, 1)

    def test_code_without_comments_passes(self):
        self.assertEqual(self.check('let url = "https://example.com"\n').returncode, 0)


class CaptureScriptsTest(TemporaryFolderTest):
    def check_build_failure(self, script, argument):
        stub = self.folder / "xcodebuild"
        stub.write_text("#!/bin/sh\necho 'error: broken build' >&2\nexit 65\n")
        stub.chmod(stub.stat().st_mode | stat.S_IXUSR)
        environment = dict(os.environ)
        environment["PATH"] = f"{self.folder}{os.pathsep}{environment['PATH']}"
        environment["BUILD_DIR"] = str(self.folder / "build")
        environment["OUT_DIR"] = str(self.folder / "out")
        result = run([SCRIPTS / script, argument], env=environment)
        self.assertEqual(result.returncode, 65, result.stdout + result.stderr)

    def test_demo_images_stops_when_the_build_fails(self):
        self.check_build_failure("demo-images.sh", str(self.folder / "out"))

    def test_capture_menubar_stops_when_the_build_fails(self):
        self.check_build_failure("capture-menubar.sh", "dark")


class SoakSummaryTest(TemporaryFolderTest):
    def summarize(self, rows):
        csv = self.folder / "soak.csv"
        csv.write_text(SOAK_HEADER + "".join(f"{row}\n" for row in rows))
        return run([sys.executable, SCRIPTS / "soak-summary.py", csv])

    def test_a_run_within_the_limits_passes(self):
        result = self.summarize(["t,0,,,,12.0", "t,900,0.10,2.0,1.0,12.0", "t,1800,0.10,2.0,1.0,12.1"])
        self.assertEqual(result.returncode, 0, result.stdout)

    def test_a_broken_limit_fails(self):
        result = self.summarize(["t,0,,,,40.0", "t,900,0.10,2.0,1.0,40.0", "t,1800,0.10,2.0,1.0,40.0"])
        self.assertEqual(result.returncode, 1, result.stdout)
        self.assertIn("[FAIL] footprint", result.stdout)

    def test_a_process_that_exited_fails(self):
        result = self.summarize(["t,0,,,,12.0", "t,900,0.10,2.0,1.0,12.0", "t,1800,,,,process exited"])
        self.assertEqual(result.returncode, 1, result.stdout)


class CatBackLineTest(unittest.TestCase):
    CAT = SCRIPTS.parent / "art" / "runners" / "cat"

    def back_line_heights(self, pattern):
        heights = []
        for path in sorted(self.CAT.glob(pattern)):
            rows = [line for line in path.read_text().splitlines() if line]
            width = len(rows[0])
            tops = []
            for column in range(int(width * 0.4), int(width * 0.6)):
                filled = [index for index, row in enumerate(rows) if row[column] == "#"]
                tops.append(min(filled))
            heights.append(sum(tops) / len(tops))
        return heights

    def test_the_cycle_has_eight_frames_at_both_scales(self):
        self.assertEqual(len(self.back_line_heights("frame_?.txt")), 8)
        self.assertEqual(len(self.back_line_heights("frame_?@1x.txt")), 8)

    def test_the_back_line_moves_at_most_3_px_at_2x(self):
        heights = self.back_line_heights("frame_?.txt")
        self.assertLessEqual(max(heights) - min(heights), 3.0)

    def test_the_back_line_moves_at_most_1_5_px_at_1x(self):
        heights = self.back_line_heights("frame_?@1x.txt")
        self.assertLessEqual(max(heights) - min(heights), 1.5)


if __name__ == "__main__":
    unittest.main()
