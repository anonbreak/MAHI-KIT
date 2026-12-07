"""Archive fixtures exercise byte preservation and extraction boundaries."""
import hashlib
import json
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest
import zipfile

ROOT = Path(__file__).resolve().parents[1]
TOOL = ROOT / "tools" / "extract_original_skills.py"
PREFIX = "MAHI-QODER-v2/payload/home/"
BODY = b'---\nname: demo\ndescription: "Original skill"\n---\n# Original\n'


class ExtractionTests(unittest.TestCase):
    def setUp(self):
        runs = ROOT / "tests" / ".runs"
        runs.mkdir(exist_ok=True)
        self.work = Path(tempfile.mkdtemp(dir=runs))
        self.archive = self.work / "source.zip"
        self.output = self.work / "skills"
        self.manifest = self.work / "manifest.json"

    def make_zip(self, entries):
        with zipfile.ZipFile(self.archive, "w") as archive:
            for name, content in entries.items():
                archive.writestr(name, content)

    def run_extract(self):
        return subprocess.run(
            [sys.executable, str(TOOL), "--archive", str(self.archive),
             "--output", str(self.output), "--manifest", str(self.manifest)],
            capture_output=True, text=True, timeout=30,
        )

    def test_extracts_original_bytes_and_relative_index(self):
        self.make_zip({PREFIX + "cheats/demo/SKILL.md": BODY,
                       PREFIX + "cheats/demo/scripts/demo.py": b"print('reference only')\n",
                       "MAHI-QODER-v2/install.ps1": b"not extracted"})
        result = self.run_extract()
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual((self.output / "cheats/demo/SKILL.md").read_bytes(), BODY)
        self.assertFalse((self.output / "install.ps1").exists())
        manifest = json.loads(self.manifest.read_text(encoding="utf-8"))
        self.assertEqual(manifest["file_count"], 2)
        self.assertEqual(manifest["skill_count"], 1)
        self.assertEqual(manifest["skills"][0]["path"], "cheats/demo/SKILL.md")
        self.assertEqual(manifest["files"][0]["sha256"], hashlib.sha256(BODY).hexdigest())
        self.assertFalse(manifest["activated"])

    def test_identical_rerun_writes_no_source_files(self):
        self.make_zip({PREFIX + "demo/SKILL.md": BODY})
        first = self.run_extract()
        self.assertEqual(first.returncode, 0, first.stderr)
        before = (self.output / "demo/SKILL.md").stat().st_mtime_ns
        second = self.run_extract()
        self.assertEqual(second.returncode, 0, second.stderr)
        self.assertEqual((self.output / "demo/SKILL.md").stat().st_mtime_ns, before)
        self.assertIn('"written": 0', second.stdout)

    def test_modified_file_stops_before_any_extraction(self):
        self.make_zip({PREFIX + "a/SKILL.md": BODY, PREFIX + "z/SKILL.md": BODY})
        (self.output / "z").mkdir(parents=True)
        (self.output / "z/SKILL.md").write_bytes(b"local changes")
        result = self.run_extract()
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("conflict", result.stderr.lower())
        self.assertFalse((self.output / "a/SKILL.md").exists())
        self.assertEqual((self.output / "z/SKILL.md").read_bytes(), b"local changes")

    def test_traversal_is_rejected(self):
        self.make_zip({PREFIX + "../escape.txt": b"bad", PREFIX + "demo/SKILL.md": BODY})
        result = self.run_extract()
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("unsafe", result.stderr.lower())
        self.assertFalse(self.output.exists())

    def test_case_collisions_are_rejected(self):
        self.make_zip({PREFIX + "demo/SKILL.md": BODY, PREFIX + "Demo/SKILL.md": BODY})
        result = self.run_extract()
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("duplicate", result.stderr.lower())
        self.assertFalse(self.output.exists())

    def test_empty_corpus_is_rejected(self):
        self.make_zip({"another/file.txt": b"no skills"})
        result = self.run_extract()
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("no skills", result.stderr.lower())

    def test_symlink_member_is_rejected(self):
        with zipfile.ZipFile(self.archive, "w") as archive:
            member = zipfile.ZipInfo(PREFIX + "link")
            member.create_system = 3
            member.external_attr = 0o120777 << 16
            archive.writestr(member, "../../outside")
            archive.writestr(PREFIX + "demo/SKILL.md", BODY)
        result = self.run_extract()
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("symlink", result.stderr.lower())


if __name__ == "__main__":
    unittest.main()
