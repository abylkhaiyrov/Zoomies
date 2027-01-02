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

class NetworkAndProcessCheckTest(TemporaryFolderTest):
    def check(self, path, source):
        for folder in ("Zoomies", "Packages/ZoomiesCore/Sources"):
            (self.folder / folder).mkdir(parents=True, exist_ok=True)
        file = self.folder / path
        file.parent.mkdir(parents=True, exist_ok=True)
        file.write_text(source)
        return run([SCRIPTS / "check-network-and-processes.sh", self.folder])

    def test_the_repository_passes(self):
        result = run([SCRIPTS / "check-network-and-processes.sh"])
        self.assertEqual(result.returncode, 0, result.stderr)

    def test_listed_files_may_use_the_network_and_processes(self):
        network = "Packages/ZoomiesCore/Sources/ZoomiesCore/ExternalIPService.swift"
        self.assertEqual(self.check(network, "let session: URLSession\n").returncode, 0)
        self.assertEqual(self.check("Zoomies/App/Relauncher.swift", "let process = Process()\n").returncode, 0)

    def test_network_access_elsewhere_fails(self):
        result = self.check("Zoomies/Panel/Extra.swift", "let data = URLSession.shared\n")
        self.assertEqual(result.returncode, 1)
        self.assertIn("Zoomies/Panel/Extra.swift", result.stderr)

    def test_a_child_process_elsewhere_fails(self):
        for source in ("let p = Process()\n", "Process.run(url, arguments: [])\n", "let p = Process.init()\n"):
            result = self.check("Zoomies/Services/Extra.swift", source)
            self.assertEqual(result.returncode, 1, source)

    def test_similar_names_are_not_flagged(self):
        source = "let tool = ToolProcess(executable: url)\nlet now = ProcessInfo.processInfo.systemUptime\n"
        self.assertEqual(self.check("Zoomies/Services/Extra.swift", source).returncode, 0)


SIGNING_SECRETS = {
    "DEVELOPER_ID_CERTIFICATE_P12": "Y2VydA==",
    "DEVELOPER_ID_CERTIFICATE_PASSWORD": "password",
    "NOTARY_KEY_P8": "a2V5",
    "NOTARY_KEY_ID": "KEYID",
    "NOTARY_ISSUER_ID": "ISSUER",
}


class SignAndPackageTest(TemporaryFolderTest):
    def package(self, secrets, status="Accepted", identity="Developer ID Application: Test (TEAM)"):
        log = self.folder / "calls.log"
        stubs = {
            "codesign": "",
            "ditto": "",
            "security": f"""case "$1" in
list-keychains) echo '    "/tmp/login keychain.keychain-db"' ;;
find-identity) echo '  1) ABC "{identity}"' ;;
esac""",
            "xcrun": f"""if [ "$1 $2" = "notarytool submit" ]; then echo '{{"id":"1","status":"{status}"}}'; fi""",
        }
        for name, body in stubs.items():
            stub = self.folder / name
            stub.write_text(f'#!/bin/bash\necho "{name} $*" >> "{log}"\n{body}\n')
            stub.chmod(0o755)
        environment = {key: value for key, value in os.environ.items() if key not in SIGNING_SECRETS}
        environment.pop("GITHUB_OUTPUT", None)
        environment.update(secrets)
        environment["PATH"] = f"{self.folder}{os.pathsep}{environment['PATH']}"
        environment["GITHUB_OUTPUT"] = str(self.folder / "output")
        result = run([SCRIPTS / "sign-and-package.sh", "Zoomies.app", self.folder / "Zoomies.zip"], env=environment)
        calls = log.read_text().splitlines() if log.exists() else []
        return result, calls

    def position(self, calls, prefix):
        return [index for index, call in enumerate(calls) if call.startswith(prefix)]

    def test_without_secrets_the_app_is_signed_ad_hoc(self):
        result, calls = self.package({})
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual((self.folder / "output").read_text(), "signature=adhoc\n")
        self.assertIn("codesign --force --deep --options runtime -s - Zoomies.app", calls)
        self.assertEqual(self.position(calls, "xcrun"), [])
        self.assertEqual(len(self.position(calls, "ditto")), 1)

    def test_with_secrets_the_app_is_notarized_stapled_and_zipped_afterwards(self):
        result, calls = self.package(SIGNING_SECRETS)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual((self.folder / "output").read_text(), "signature=notarized\n")
        signed = self.position(calls, "codesign --force --options runtime --timestamp")[0]
        submitted = self.position(calls, "xcrun notarytool submit")[0]
        stapled = self.position(calls, "xcrun stapler staple")[0]
        archives = self.position(calls, "ditto")
        self.assertIn("Developer ID Application: Test (TEAM)", calls[signed])
        self.assertIn("--wait", calls[submitted])
        self.assertTrue(signed < archives[0] < submitted < stapled < archives[-1])
        self.assertIn("security list-keychains -d user -s /tmp/login keychain.keychain-db", calls)

    def test_a_rejected_submission_is_not_stapled(self):
        result, calls = self.package(SIGNING_SECRETS, status="Invalid")
        self.assertEqual(result.returncode, 1)
        self.assertIn("Invalid", result.stderr)
        self.assertEqual(self.position(calls, "xcrun stapler"), [])
        self.assertFalse((self.folder / "output").exists())

    def test_half_configured_signing_fails_before_signing(self):
        secrets = dict(SIGNING_SECRETS)
        del secrets["NOTARY_KEY_ID"]
        result, calls = self.package(secrets)
        self.assertEqual(result.returncode, 1)
        self.assertIn("NOTARY_KEY_ID", result.stderr)
        self.assertEqual(calls, [])

    def test_a_certificate_without_a_developer_id_fails(self):
        result, calls = self.package(SIGNING_SECRETS, identity="Apple Development: Test (TEAM)")
        self.assertEqual(result.returncode, 1)
        self.assertEqual(self.position(calls, "codesign"), [])


class ReleaseNotesTest(TemporaryFolderTest):
    def notes(self, signature):
        checksum = self.folder / "zip.sha256"
        checksum.write_text("abc123  Zoomies-v1.3.1.zip\n")
        return run([SCRIPTS / "release-notes.sh", "v1.3.1", signature, checksum])

    def test_ad_hoc_notes_explain_how_to_open_the_app(self):
        result = self.notes("adhoc")
        self.assertEqual(result.returncode, 0, result.stderr)
        for expected in ("abc123", "gh attestation verify Zoomies-v1.3.1.zip", "Open Anyway", "macOS 14: right-click"):
            self.assertIn(expected, result.stdout)

    def test_notarized_notes_do_not_ask_to_bypass_gatekeeper(self):
        result = self.notes("notarized")
        self.assertIn("notarized by Apple", result.stdout)
        self.assertNotIn("Open Anyway", result.stdout)
        self.assertNotIn("xattr", result.stdout)

    def test_an_unknown_signature_is_rejected(self):
        self.assertEqual(self.notes("").returncode, 1)
        self.assertEqual(self.notes("other").returncode, 2)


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
