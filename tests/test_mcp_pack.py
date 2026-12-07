"""Tests use isolated local files and never start an analysis backend."""
import importlib.util
import json
from pathlib import Path
import sys
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "tools"))


def load_module(name):
    file = ROOT / "tools" / (name + ".py")
    if not file.exists():
        raise AssertionError(f"Implementation missing: {file.name}")
    spec = importlib.util.spec_from_file_location(name, file)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


class McpPackTests(unittest.TestCase):
    def work(self):
        runs = ROOT / "tests" / ".runs"
        runs.mkdir(exist_ok=True)
        return Path(tempfile.mkdtemp(dir=runs))

    def test_catalog_has_exactly_five_distinct_roles(self):
        pack = load_module("mcp_pack")
        self.assertEqual(set(pack.catalog()["servers"]), {"ghidra", "ida", "nmap", "semgrep", "hacktricks"})

    def test_config_is_v2_disabled_and_additive_only(self):
        pack = load_module("mcp_pack")
        config = pack.make_config()
        self.assertEqual(set(config), {"$schema", "mcp", "skills"})
        self.assertEqual(len(config["mcp"]["servers"]), 5)
        for server in config["mcp"]["servers"].values():
            self.assertTrue(server["disabled"])
            self.assertEqual(server["type"], "local")
            self.assertIsInstance(server["command"], list)
            self.assertIn("run", server["command"])
        self.assertEqual(config["skills"], [str(ROOT / "forge" / "mcp-skills")])

    def test_config_output_does_not_overwrite_existing_files(self):
        pack = load_module("mcp_pack")
        target = self.work() / "config.json"
        target.write_text("original", encoding="utf-8")
        with self.assertRaises(FileExistsError):
            pack.write_config(target)
        self.assertEqual(target.read_text(encoding="utf-8"), "original")

    def test_config_output_is_valid_json(self):
        pack = load_module("mcp_pack")
        target = self.work() / "config.json"
        pack.write_config(target)
        self.assertEqual(json.loads(target.read_text(encoding="utf-8")), pack.make_config())

    def test_imported_source_is_byte_identical_and_idempotent(self):
        sources = load_module("mcp_sources")
        work = self.work()
        source, dest = work / "source.py", work / "dest.py"
        source.write_bytes(b"print('fixture')\r\n")
        self.assertTrue(sources.copy_verified(source, dest))
        before = dest.stat().st_mtime_ns
        self.assertFalse(sources.copy_verified(source, dest))
        self.assertEqual(dest.stat().st_mtime_ns, before)
        self.assertEqual(source.read_bytes(), dest.read_bytes())

    def test_import_conflict_preserves_local_changes(self):
        sources = load_module("mcp_sources")
        work = self.work()
        source, dest = work / "source.py", work / "dest.py"
        source.write_bytes(b"source")
        dest.write_bytes(b"local")
        with self.assertRaises(ValueError):
            sources.copy_verified(source, dest)
        self.assertEqual(dest.read_bytes(), b"local")

    def test_source_filter_excludes_secrets_dependencies_and_binaries(self):
        sources = load_module("mcp_sources")
        for name in (".env", "src/.env.local", "node_modules/file.js", "test/malware.exe", "private.key", "src/__pycache__/x.pyc", ".git/config", "tests/test_x.py"):
            self.assertFalse(sources.include_file(Path(name)), name)
        for name in ("src/server.py", "src/ida_mcp/zeromcp/jsonrpc.py", "LICENSE", "extension/Module.manifest"):
            self.assertTrue(sources.include_file(Path(name)), name)

    def test_path_escape_is_rejected(self):
        sources = load_module("mcp_sources")
        for name in ("../other", "/outside", "C:/outside", "src/../../other"):
            with self.assertRaises(ValueError, msg=name):
                sources.contained(ROOT, name)

    def test_doctor_names_the_interpreter_it_actually_tested(self):
        pack = load_module("mcp_pack")
        records = pack.doctor("ghidra")
        self.assertEqual(len(records), 1)
        interpreter = records[0]["interpreter"]
        # A dependency check against the ambient interpreter must not read as "isolated".
        self.assertEqual(interpreter["isolated"], pack.venv_interpreter().is_file())
        self.assertIsInstance(interpreter["path"], str)

    def test_missing_source_verification_is_not_success(self):
        sources = load_module("mcp_sources")
        report = sources.verify(self.work())
        self.assertFalse(report["ok"])
        self.assertTrue(report["errors"])


if __name__ == "__main__":
    unittest.main()
