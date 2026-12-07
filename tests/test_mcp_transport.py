"""Local subprocess regressions; no engines, network, or installers."""
import json
import os
from pathlib import Path
import subprocess
import sys
import threading
import time
import unittest
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "tools"))
import mcp_doctor
import mcp_probe
import mcp_pack

SERVER = r'''
import json, sys
sys.stdout.reconfigure(encoding="utf-8")
sys.stderr.reconfigure(encoding="utf-8")
for line in sys.stdin:
    msg = json.loads(line)
    if "id" not in msg:
        continue
    result = {"protocolVersion":"2024-11-05", "serverInfo":{"name":"fixture","version":"1"}, "capabilities":{"tools":{}}}
    if msg["method"] == "tools/list":
        result = {"tools":[{"name":"local", "description":"\u26a0\ufe0f Unicode", "inputSchema":{"type":"object"}}]}
    print(json.dumps({"jsonrpc":"2.0", "id":msg["id"], "result":result}, ensure_ascii=False), flush=True)
sys.stderr.write("shutdown complete\n")
'''


class TransportTests(unittest.TestCase):
    def argv(self, source=SERVER):
        return [sys.executable, "-B", "-u", "-c", source]

    def test_doctor_utf8_inventory_under_forced_cp1252(self):
        # Removing explicit UTF-8 must reproduce the reported byte 0x8f failure.
        raw = "\u26a0\ufe0f".encode("utf-8")
        with self.assertRaises(UnicodeDecodeError):
            raw.decode("cp1252")
        real_popen = subprocess.Popen
        thread_errors = []

        def legacy_default(*args, **kwargs):
            if kwargs.get("text"):
                kwargs.setdefault("encoding", "cp1252")
            return real_popen(*args, **kwargs)

        with patch.object(subprocess, "Popen", side_effect=legacy_default), patch.object(
                threading, "excepthook", side_effect=lambda args: thread_errors.append(args.exc_value)):
            client = mcp_doctor.Stdio(self.argv(), str(Path.cwd()), dict(os.environ))
            try:
                # Existing doctor uses wall clock; corrected transport uses monotonic.
                clock = time.monotonic if getattr(client, "monotonic_deadlines", False) else time.time
                reply = client.call("tools/list", {}, clock() + 1)
            finally:
                client.close()
        self.assertTrue(reply, f"Reader lost the UTF-8 reply: {thread_errors}")
        self.assertEqual(reply["result"]["tools"][0]["description"], "\u26a0\ufe0f Unicode")
        self.assertFalse(thread_errors)

    def test_garbage_byte_line_does_not_kill_transport(self):
        # A child that emits non-UTF-8 junk before its real reply must not
        # lose the handshake (the byte 0x8f install failure class).
        source = (
            "import sys, json\n"
            "sys.stdout.buffer.write(b'\\x8f\\xfe\\xff garbage line\\n')\n"
            "sys.stdout.buffer.flush()\n"
            "for line in sys.stdin:\n"
            "    msg = json.loads(line)\n"
            "    if 'id' in msg:\n"
            "        r = {'jsonrpc': '2.0', 'id': msg['id'], 'result': {'tools': [{'name': 'ok'}]}}\n"
            "        sys.stdout.buffer.write((json.dumps(r) + '\\n').encode())\n"
            "        sys.stdout.buffer.flush()\n"
        )
        client = mcp_doctor.Stdio(self.argv(source), str(Path.cwd()), dict(os.environ))
        try:
            reply = client.call("tools/list", {}, time.time() + 5)
        finally:
            client.close()
        self.assertTrue(reply.get("result", {}).get("tools"),
                        "garbage line killed the transport before the reply")

    def test_shutdown_stderr_is_drained_before_report(self):
        result = mcp_probe.probe(self.argv(), Path.cwd(), dict(os.environ), timeout=2)
        self.assertTrue(result["ok"], result)
        self.assertIn("shutdown complete", result["stderr_tail"])
        self.assertFalse(result["child_alive"])

    def test_empty_inventory_is_not_usable(self):
        source = SERVER.replace('result = {"tools":[{"name":"local", "description":"\\u26a0\\ufe0f Unicode", "inputSchema":{"type":"object"}}]}', 'result = {"tools":[]}')
        result = mcp_probe.probe(self.argv(source), Path.cwd(), dict(os.environ), timeout=2)
        self.assertFalse(result["ok"])
        self.assertEqual(result["tool_count"], 0)

    def test_malformed_result_is_reported_and_child_reaped(self):
        source = SERVER.replace('result = {"tools":[{"name":"local", "description":"\\u26a0\\ufe0f Unicode", "inputSchema":{"type":"object"}}]}', 'result = []')
        try:
            result = mcp_probe.probe(self.argv(source), Path.cwd(), dict(os.environ), timeout=2)
        except AttributeError as error:
            self.fail(f"Malformed result escaped probe: {error}")
        self.assertFalse(result["ok"])
        self.assertFalse(result["child_alive"])
        self.assertTrue(result["errors"])

    def test_silent_child_cleanup_has_small_fixed_budget(self):
        start = time.monotonic()
        result = mcp_probe.probe(self.argv("import time; time.sleep(30)"), Path.cwd(), dict(os.environ), timeout=.2)
        self.assertLess(time.monotonic() - start, 3)
        self.assertTrue(result["timed_out"])
        self.assertFalse(result["child_alive"])

    def test_large_unterminated_output_is_bounded_and_reported(self):
        result = mcp_probe.probe(self.argv("import sys; sys.stdout.write('x'*2200000); sys.stdout.flush()"), Path.cwd(), dict(os.environ), timeout=2)
        self.assertFalse(result["ok"])
        self.assertTrue(any("limit" in error.lower() for error in result["errors"]), result)
        self.assertFalse(result["child_alive"])


class RuntimeTests(unittest.TestCase):
    def test_doctor_uses_selected_python_without_python_on_path(self):
        with patch.object(mcp_pack, "python_runtime", return_value=sys.executable), patch.object(
                mcp_doctor, "which", return_value=None):
            argv = mcp_doctor.argv_for({"runtime": "python", "module": "json"}, str(Path.cwd()))
        self.assertEqual(argv[0], sys.executable)

    def test_python_children_use_utf8_even_with_legacy_environment(self):
        with patch.dict(os.environ, {"PYTHONIOENCODING": "cp1252"}):
            for env in (mcp_doctor.child_env({}, str(Path.cwd())),
                        mcp_pack.child_environment({"runtime": "node"})):
                self.assertEqual(env["PYTHONIOENCODING"], "utf-8")

    def test_prepare_installs_into_explicit_runtime(self):
        server = {"runtime": "python", "packages": ["example-package"]}
        with patch.dict(os.environ, {"MAHI_MCP_PYTHON": sys.executable}), patch.object(
                mcp_pack.mcp_sources, "verify", return_value={"ok": True}), patch.object(
                mcp_pack, "selected", return_value={"fixture": server}), patch.object(
                mcp_pack, "server_root", return_value=Path.cwd()), patch.object(
                mcp_pack, "run_checked") as run:
            mcp_pack.prepare("fixture")
        self.assertEqual(run.call_count, 1)
        self.assertEqual(run.call_args.args[0][:4], [sys.executable, "-m", "pip", "install"])

    def test_node_prepare_includes_compiler_under_production_environment(self):
        server = {"runtime": "node"}
        with patch.dict(os.environ, {"NODE_ENV": "production"}), patch.object(
                mcp_pack.mcp_sources, "verify", return_value={"ok": True}), patch.object(
                mcp_pack, "selected", return_value={"fixture": server}), patch.object(
                mcp_pack, "server_root", return_value=Path.cwd()), patch.object(
                mcp_pack.shutil, "which", side_effect=lambda name: name), patch.object(
                Path, "is_file", return_value=True), patch.object(mcp_pack, "run_checked") as run:
            mcp_pack.prepare("fixture")
        self.assertIn("--include=dev", run.call_args_list[0].args[0])


if __name__ == "__main__":
    unittest.main()
