import shutil
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

from release_notes import INSTALLATION, render_notes


class ReleaseNotesTests(unittest.TestCase):
    def test_fragments_are_grouped_sorted_and_formatted(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            release = root / "v1.2.3"
            release.mkdir()
            (release / "fixed-z.md").write_text("Fix the image.\n", encoding="utf-8")
            (release / "added-b.md").write_text("Second change.\n", encoding="utf-8")
            (release / "added-a.md").write_text("First change.\nMore detail.\n", encoding="utf-8")
            (root / "unreleased").mkdir()
            (root / "unreleased" / "added-not-yet.md").write_text("Not released.", encoding="utf-8")
            self.assertEqual(
                render_notes("v1.2.3", root),
                f"{INSTALLATION}\n\n## Added\n\n- First change.\n  More detail.\n"
                "- Second change.\n\n## Fixed\n\n- Fix the image.\n",
            )

    def test_missing_empty_and_invalid_fragments_fail(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            with self.assertRaisesRegex(ValueError, "Release tag"):
                render_notes("../unreleased", root)
            with self.assertRaisesRegex(ValueError, "No change fragments"):
                render_notes("v1.2.3", root)
            release = root / "v1.2.3"
            release.mkdir()
            with self.assertRaisesRegex(ValueError, "No change fragments"):
                render_notes("v1.2.3", root)
            fragment = release / "added-example.md"
            fragment.write_text(" \n", encoding="utf-8")
            with self.assertRaisesRegex(ValueError, "Empty change fragment"):
                render_notes("v1.2.3", root)
            fragment.rename(release / "unknown-example.md")
            with self.assertRaisesRegex(ValueError, "Invalid change fragment name"):
                render_notes("v1.2.3", root)

    def test_command_reads_tagged_directory_and_reports_errors(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            script = root / "app" / "Tools" / "release_notes.py"
            script.parent.mkdir(parents=True)
            shutil.copyfile(Path(__file__).with_name("release_notes.py"), script)
            release = root / "changes" / "v1.2.3"
            release.mkdir(parents=True)
            (release / "fixed-example.md").write_text("Fix the image.\n", encoding="utf-8")
            result = subprocess.run(
                [sys.executable, "-I", str(script), "v1.2.3"], capture_output=True, text=True
            )
            self.assertEqual(result.returncode, 0, result.stderr)
            self.assertIn("## Fixed\n\n- Fix the image.", result.stdout)
            missing = subprocess.run(
                [sys.executable, "-I", str(script), "v1.2.4"], capture_output=True, text=True
            )
            self.assertNotEqual(missing.returncode, 0)
            self.assertIn("No change fragments", missing.stderr)


if __name__ == "__main__":
    unittest.main()
