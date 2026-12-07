"""Probe tests run against fake local stdio servers only; no analysis backend starts."""
import importlib.util
import json
from pathlib import Path
import sys
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "tools"))

CONFORMING = '''
import json, sys
log = Path = None
sink = sys.argv[1]
seen = []
for line in sys.stdin:
    line = line.strip()
    if not line:
        continue
    msg = json.loads(line)
    if msg.get("method"):
        seen.append(msg["method"])
        open(sink, "w", encoding="utf-8").write(json.dumps(seen))
    if msg.get("method") == "initialize":
        print(json.dumps({"jsonrpc": "2.0", "id": msg["id"], "result": {
            "protocolVersion": "2024-11-05",
            "serverInfo": {"name": "fake-server", "version": "9"},
            "capabilities": {"tools": {}}}}), flush=True)
    elif msg.get("method") == "tools/list":
        print(json.dumps({"jsonrpc": "2.0", "id": msg["id"], "result": {
            "tools": [{"name": "alpha"}, {"name": "beta"}]}}), flush=True)
'''

CONTAMINATED = CONFORMING.replace(
    "seen = []", 'seen = []\nprint("Loading plugin, please wait", flush=True)')

SILENT = 'import time,sys\n[1 for _ in sys.stdin]\ntime.sleep(60)\n'
CRASHING = 'import sys\nsys.stderr.write("backend not running\\n")\nsys.exit(3)\n'


def load_module(name):
    file = ROOT / "tools" / (name + ".py")
    if not file.exists():
        raise AssertionError(f"Implementation missing: {file.name}")
    spec = importlib.util.spec_from_file_location(name, file)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


class McpProbeTests(unittest.TestCase):
    def server(self, source):
        work = Path(tempfile.mkdtemp(dir=ROOT / "tests" / ".runs"))
        script = work / "fake_server.py"
        script.write_text(source, encoding="utf-8")
        sink = work / "methods.json"
        return [sys.executable, "-B", str(script), str(sink)], work, sink

    def report(self, source):
        probe = load_module("mcp_probe")
        argv, work, _ = self.server(source)
        return probe.probe(argv, work, dict(__import__("os").environ), timeout=8)

    def test_conforming_server_yields_tool_inventory(self):
        result = self.report(CONFORMING)
        self.assertTrue(result["ok"], result["errors"])
        self.assertEqual(result["tools"], ["alpha", "beta"])
        self.assertEqual(result["server_info"]["name"], "fake-server")
        self.assertEqual(result["protocol_version"], "2024-11-05")

    def test_probe_is_read_only_and_announces_itself(self):
        probe = load_module("mcp_probe")
        argv, work, sink = self.server(CONFORMING)
        result = probe.probe(argv, work, dict(__import__("os").environ), timeout=8)
        self.assertTrue(result["ok"])
        self.assertEqual(json.loads(sink.read_text(encoding="utf-8")),
                         ["initialize", "notifications/initialized", "tools/list"])

    def test_stdout_contamination_is_reported_not_swallowed(self):
        result = self.report(CONTAMINATED)
        self.assertIn("Loading plugin, please wait", " ".join(result["stdout_contamination"]))
        self.assertFalse(result["stdout_is_clean"])
        self.assertTrue(result["ok"], "lenient parse should still recover the response")

    def test_unresponsive_server_times_out_without_hanging(self):
        import time
        probe = load_module("mcp_probe")
        argv, work, _ = self.server(SILENT)
        started = time.monotonic()
        result = probe.probe(argv, work, dict(__import__("os").environ), timeout=3)
        self.assertLess(time.monotonic() - started, 15)
        self.assertFalse(result["ok"])
        self.assertTrue(result["timed_out"])

    def test_child_exit_is_reported_as_failure(self):
        result = self.report(CRASHING)
        self.assertFalse(result["ok"])
        self.assertTrue(result["errors"])
        self.assertIsNone(result["tools"])

    def test_child_process_is_not_left_running(self):
        probe = load_module("mcp_probe")
        argv, work, _ = self.server(SILENT)
        result = probe.probe(argv, work, dict(__import__("os").environ), timeout=2)
        self.assertFalse(result["child_alive"], "probe must not orphan a child process")


if __name__ == "__main__":
    unittest.main()
