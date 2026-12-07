"""Read-only MCP stdio handshake probe: initialize and tools/list, never a tool call.

Starts a bundled wrapper against its own configured backend only. Reports whether the
wrapper speaks clean JSON-RPC on stdout and what tools it advertises. No tool is invoked
and no remote target is contacted by this module.
"""
import json
import queue
import subprocess
import threading
import time
from collections import deque

PROTOCOL_VERSION = "2024-11-05"
CLIENT_INFO = {"name": "mahi-mcp-probe", "version": "1"}
MAX_LINES = 5000
MAX_REPORTED = 25
MAX_OUTPUT = 2 * 1024 * 1024  # Character budget for one handshake.
_EOF = object()
_LIMIT = object()


def _drain(stream, sink):
    """Pump a pipe so a chatty child cannot block on a full buffer."""
    try:
        while True:
            line = stream.readline(4096)
            if not line:
                break
            if sink is not None:
                sink.append(line[:400])
    except (OSError, ValueError):
        pass


def _reader(stream, out):
    try:
        remaining = MAX_OUTPUT
        for _ in range(MAX_LINES):
            line = stream.readline(remaining + 1)
            if not line:
                return
            remaining -= len(line)
            if remaining < 0:
                out.put(_LIMIT)
                return
            out.put(line)
        out.put(_LIMIT)
    except (OSError, ValueError):
        pass
    finally:
        out.put(_EOF)


class _Stream:
    """Line source that lenient-frames JSON-RPC and records anything unparsable."""

    def __init__(self, out):
        self.out = out
        self.closed = False
        self.contamination = []

    def next(self, deadline):
        """Return (message | None | 'timeout' | 'eof')."""
        while True:
            remaining = deadline - time.monotonic()
            if remaining <= 0:
                return "timeout"
            try:
                item = self.out.get(timeout=remaining)
            except queue.Empty:
                return "timeout"
            if item is _LIMIT:
                raise ValueError("stdout output limit exceeded")
            if item is _EOF:
                self.closed = True
                return "eof"
            text = str(item).strip()
            if not text:
                continue
            try:
                return json.loads(text)
            except ValueError:
                if len(self.contamination) < MAX_REPORTED:
                    self.contamination.append(text[:400])


def _request(child, payload):
    child.stdin.write(json.dumps(payload) + "\n")
    child.stdin.flush()


def _await_response(stream, want_id, state):
    """Read until the response for want_id arrives, deadline bound."""
    while time.monotonic() < state["deadline"]:
        message = stream.next(state["deadline"])
        if message == "timeout":
            state["timed_out"] = True
            return None
        if message == "eof":
            return None
        if not isinstance(message, dict):
            continue
        if message.get("id") != want_id:
            continue
        if "error" in message:
            error = message["error"]
            state["errors"].append("server error: " + json.dumps(error)[:400])
            return None
        result = message.get("result")
        if not isinstance(result, dict):
            raise ValueError("JSON-RPC result must be an object")
        return result
    state["timed_out"] = True
    return None


def probe(argv, cwd, env, timeout=15):
    """Handshake with one local wrapper. Returns a report; never raises for a bad server."""
    report = {
        "ok": False, "handshake": "not started", "server_info": None,
        "protocol_version": None, "tools": None, "tool_count": 0,
        "stdout_contamination": [], "stdout_is_clean": True,
        "stderr_tail": [], "errors": [], "timed_out": False, "child_alive": False,
        "commands_sent": ["initialize", "notifications/initialized", "tools/list"],
        "tools_invoked": 0,
        "note": "Only the tool inventory was read; no tool call was made and no backend target was contacted",
    }
    lines = queue.Queue()
    state = {}
    stderr_tail = deque(maxlen=MAX_LINES)
    child = None
    stream = None
    try:
        try:
            child = subprocess.Popen(
                list(argv), cwd=str(cwd), env=env, stdin=subprocess.PIPE,
                stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True,
                encoding="utf-8", errors="replace", bufsize=1,
            )
        except OSError as error:
            report["errors"].append(f"Launch failed: {error}")
            report["handshake"] = "launch failed"
            return report

        pump = threading.Thread(target=_reader, args=(child.stdout, lines), daemon=True)
        errpump = threading.Thread(target=_drain, args=(child.stderr, stderr_tail), daemon=True)
        pump.start()
        errpump.start()
        state["threads"] = [pump, errpump]
        stream = _Stream(lines)
        state.update({"deadline": time.monotonic() + timeout, "timed_out": False,
                      "errors": report["errors"]})

        try:
            _request(child, {
                "jsonrpc": "2.0", "id": 1, "method": "initialize",
                "params": {"protocolVersion": PROTOCOL_VERSION, "capabilities": {},
                           "clientInfo": CLIENT_INFO},
            })
        except OSError as error:
            report["errors"].append(f"Child closed stdin before handshake: {error}")
            report["handshake"] = "child exited early"
            report["returncode"] = child.poll()
            return _finish(child, report, stream, stderr_tail, state)

        report["handshake"] = "awaiting initialize response"
        initialized = _await_response(stream, 1, state)
        if initialized is None:
            report["handshake"] = "timed out" if state["timed_out"] else "no response"
            if child.poll() is not None:
                report["handshake"] = "child exited early"
                report["returncode"] = child.poll()
            return _finish(child, report, stream, stderr_tail, state)

        report["server_info"] = initialized.get("serverInfo")
        report["protocol_version"] = initialized.get("protocolVersion")
        report["handshake"] = "initialized"
        _request(child, {"jsonrpc": "2.0", "method": "notifications/initialized"})
        _request(child, {"jsonrpc": "2.0", "id": 2, "method": "tools/list", "params": {}})

        listing = _await_response(stream, 2, state)
        if listing is None:
            report["handshake"] = "timed out on tools/list" if state["timed_out"] else "no tools/list response"
            if child.poll() is not None:
                report["returncode"] = child.poll()
            return _finish(child, report, stream, stderr_tail, state)

        inventory = listing.get("tools")
        if not isinstance(inventory, list):
            raise ValueError("tools/list result must contain a tools array")
        tools = [item.get("name") for item in inventory if isinstance(item, dict)]
        report["tools"] = [name for name in tools if isinstance(name, str)]
        report["tool_count"] = len(report["tools"])
        report["handshake"] = "complete"
        report["ok"] = report["tool_count"] > 0
        if report["tool_count"] == 0:
            report["errors"].append("Handshake succeeded but the server advertised zero tools")
    except (OSError, ValueError, subprocess.SubprocessError) as error:
        report["errors"].append(f"{type(error).__name__}: {error}")
    return _finish(child, report, stream, stderr_tail, state)


def _finish(child, report, stream, stderr_tail, state=None):
    # Close the input and reap the child before collecting shutdown diagnostics.
    if stream is not None:
        report["stdout_contamination"] = list(stream.contamination)
        report["stdout_is_clean"] = not report["stdout_contamination"]
    report["timed_out"] = bool(report.get("timed_out")) or bool(
        report["handshake"].startswith("timed out"))
    if child is not None and child.poll() is None:
        try:
            child.stdin.close()
        except OSError:
            pass
        try:
            child.wait(timeout=0.3)
        except subprocess.TimeoutExpired:
            child.terminate()
            try:
                child.wait(timeout=3)
            except subprocess.TimeoutExpired:
                child.kill()
                child.wait(timeout=3)
    for thread in (state or {}).get("threads", []):
        thread.join(timeout=1.0)
    report["stderr_tail"] = [line.strip()[:400] for line in list(stderr_tail)[-15:]]
    report["child_alive"] = child is not None and child.poll() is None
    if child is not None:
        # Pumps have joined, so the pipes can close without racing a reader.
        for handle in (child.stdin, child.stdout, child.stderr):
            try:
                handle.close()
            except OSError:
                pass
    if report["stderr_tail"] and not report["ok"]:
        report["errors"].append("Child wrote to stderr; see stderr_tail")
    return report
