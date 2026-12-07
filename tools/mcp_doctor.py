#!/usr/bin/env python3
"""MCP doctor for the bench kit.

Checks every server in mcp/catalog.json the way the chain says it must be
checked: precondition, then spawn, then `initialize`, then `tools/list`.
A server is alive only when tools come back.

  python tools/mcp_doctor.py                 # status report, exit 1 on a dead server
  python tools/mcp_doctor.py --emit-config   # write the OpenCode v2 config fragment
  python tools/mcp_doctor.py --out <path>    # fragment destination
  python tools/mcp_doctor.py --json          # machine-readable report
"""

from __future__ import annotations

import argparse
import json
import os
import queue
import shutil
import socket
import subprocess
import sys
import sysconfig
import threading
import time

import mcp_pack

KIT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
CATALOG = os.path.join(KIT, "mcp", "catalog.json")
TIMEOUT = 15.0


def load_catalog() -> dict:
    with open(CATALOG, "r", encoding="utf-8") as fh:
        return json.load(fh)


def which(cmd: str) -> str | None:
    return shutil.which(cmd)


_STREAM_DEAD = object()


def node_path() -> str | None:
    """Absolute path to node, or None. PATH first, then the known install roots -
    a -NoProfile child shell right after an auto-install has neither the refreshed
    machine PATH nor node on PATH, but the binary is on disk."""
    found = which("node")
    if found:
        return found
    if os.name == "nt":
        for candidate in (
            r"C:\Program Files\nodejs\node.exe",
            r"C:\Program Files (x86)\nodejs\node.exe",
            os.path.join(os.path.expanduser("~"), "AppData", "Local", "Programs", "nodejs", "node.exe"),
            os.path.join(os.path.expanduser("~"), "scoop", "apps", "nodejs-lts", "current", "node.exe"),
        ):
            if os.path.isfile(candidate):
                return candidate
    else:
        for candidate in ("/usr/local/bin/node", "/usr/bin/node", "/opt/homebrew/bin/node"):
            if os.path.isfile(candidate):
                return candidate
    return None


def _suffixes() -> list[str]:
    if os.name != "nt":
        return [""]
    return ["", ".exe", ".cmd", ".bat"]


def _extra_dirs() -> list[str]:
    """Install roots searched without trusting PATH.

    A -NoProfile child shell, a scheduled task, and the opencode host each
    inherit a different PATH than an interactive terminal. The doctor resolves
    a helper binary the same way in all of them by looking at where the tools
    actually get installed, then falling back to PATH.
    """
    home = os.path.expanduser("~")
    out: list[str] = []
    if os.name == "nt":
        programs = os.path.join(home, "AppData", "Local", "Programs")
        out += [
            os.path.join(home, ".local", "bin"),
            os.path.join(home, "AppData", "Roaming", "npm"),
            os.path.join(home, ".cargo", "bin"),
            os.path.join(home, "scoop", "shims"),
            programs,
            os.path.join(programs, "nodejs"),
            os.path.join(programs, "Python313", "Scripts"),
            os.path.join(programs, "Python312", "Scripts"),
            os.path.join(programs, "Python311", "Scripts"),
            r"C:\Program Files\nodejs",
            r"C:\Program Files (x86)\nodejs",
            os.path.join(home, "scoop", "apps", "nodejs-lts", "current"),
            os.path.join(programs, "nmap"),
            r"C:\Program Files\Nmap",
            r"C:\Program Files (x86)\Nmap",
            r"C:\Windows\System32",
        ]
    else:
        out += [
            os.path.join(home, ".local", "bin"),
            "/usr/local/bin",
            "/usr/bin",
            "/bin",
            "/sbin",
            "/usr/sbin",
        ]
    for key in ("PYTHONUSERBASE", "PIP_ENV"):
        val = os.environ.get(key, "")
        if val:
            out.append(os.path.join(val, "bin"))
            out.append(os.path.join(val, "Scripts"))
    for scheme in ("scripts",):
        for vars_ in ({}, {"base": os.path.join(home, ".local")}):
            try:
                out.append(sysconfig.get_path(scheme, vars=vars_ or None))
            except Exception:
                pass
    return [d for d in out if d]


def resolve_binary(name: str, env_name: str = "") -> str | None:
    """Absolute path to a helper binary, or None. Env override wins, then the
    known install roots, then PATH. Never returns a bare name - the emitted
    config has to work in a shell that was never interactive."""
    override = os.environ.get(env_name or (name.upper() + "_BIN"), "").strip()
    if override:
        if os.path.isfile(override):
            return os.path.normpath(override)
        found = which(override)
        if found:
            return os.path.normpath(found)
    for directory in _extra_dirs():
        for suffix in _suffixes():
            candidate = os.path.join(directory, name + suffix)
            if os.path.isfile(candidate):
                return os.path.normpath(candidate)
    found = which(name)
    return os.path.normpath(found) if found else None


def server_paths(name: str, spec: dict) -> tuple[str, str]:
    root = os.path.join(KIT, "mcp", spec.get("root", ""))
    return name, os.path.normpath(root)


def port_open(port: int, host: str = "127.0.0.1", timeout: float = 0.4) -> bool:
    try:
        with socket.create_connection((host, port), timeout=timeout):
            return True
    except OSError:
        return False


def precheck(spec: dict, root: str) -> tuple[bool, str]:
    """Return (passed, note). A failed precondition is `blocked`, not `dead`."""
    runtime = spec.get("runtime", "")

    port = spec.get("requires_port")
    if port and not port_open(int(port)):
        return False, "backend not listening on 127.0.0.1:%s; start the host application first" % port

    if runtime == "node":
        entry = os.path.join(root, spec.get("entry", ""))
        if not os.path.isfile(entry):
            return False, "entry missing: " + os.path.relpath(entry, KIT) + "; run lib/bootstrap.ps1 (or .sh) to rebuild it"
        if not node_path():
            return False, "node not found; run the installer again or install Node.js LTS"
        binary = spec.get("binary")
        if binary:
            env_name = spec.get("binary_env", "")
            resolved = resolve_binary(binary, env_name)
            if resolved:
                return True, resolved
            return False, "%s missing; set %s to its absolute path" % (binary, env_name or binary.upper() + "_BIN")
        return True, "node"
    if runtime == "python":
        module = spec.get("module", "")
        src = os.path.join(root, "src")
        if not os.path.isdir(src) and not os.path.isdir(os.path.join(root, module)):
            return False, "package root missing under " + os.path.relpath(root, KIT)
        try:
            interpreter = mcp_pack.python_runtime()
        except ValueError as exc:
            return False, str(exc)
        wanted = [module] + [i for i in spec.get("imports", []) if i]
        probe_code = (
            "import importlib.util,sys;"
            "mods=%r;"
            "missing=[m for m in mods if importlib.util.find_spec(m) is None];"
            "print(','.join(missing));"
            "sys.exit(1 if missing else 0)" % (wanted,)
        )
        try:
            probe = subprocess.run(
                [interpreter, "-c", probe_code],
                cwd=root,
                env=child_env(spec, root),
                capture_output=True,
                text=True,
                encoding="utf-8",
                timeout=TIMEOUT,
            )
        except (OSError, ValueError, subprocess.TimeoutExpired) as exc:
            return False, "Python dependency check failed: " + str(exc)
        if probe.returncode != 0:
            missing = (probe.stdout or "").strip() or module
            return False, "dependencies not importable (%s); install them for this server" % missing
        return True, "python -m " + module
    return False, "unknown runtime: " + (runtime or "(none)")


def child_env(spec: dict, root: str) -> dict:
    env = os.environ.copy()
    src = os.path.join(root, "src")
    if os.path.isdir(src):
        env["PYTHONPATH"] = src + (os.pathsep + env["PYTHONPATH"] if env.get("PYTHONPATH") else "")
    env["PYTHONUNBUFFERED"] = "1"
    env["PYTHONIOENCODING"] = "utf-8"
    return env


def argv_for(spec: dict, root: str) -> list[str]:
    runtime = spec.get("runtime", "")
    args = list(spec.get("args", []))
    if runtime == "node":
        argv = [node_path() or "node", os.path.join(root, spec.get("entry", ""))]
        binary = spec.get("binary")
        if binary:
            # These wrappers read the helper path from argv[0] and exit(1) with a
            # usage line without it. Baking the absolute path into the command is
            # what keeps the server alive when the host's PATH is not the
            # interactive one.
            argv.append(resolve_binary(binary, spec.get("binary_env", "")) or binary)
        return argv + args
    if runtime == "python":
        return [mcp_pack.python_runtime(), "-m", spec.get("module", "")] + args
    raise RuntimeError("unknown runtime: " + runtime)


class Stdio:
    """Minimal newline-delimited JSON-RPC client over a child's stdio."""

    def __init__(self, argv: list[str], cwd: str, env: dict):
        self.proc = subprocess.Popen(
            argv,
            cwd=cwd,
            env=env,
            stdin=subprocess.PIPE,
            stdout=subprocess.PIPE,
            stderr=subprocess.DEVNULL,
            text=True,
            encoding="utf-8",
            errors="replace",
            bufsize=1,
        )
        self.lines: queue.Queue[str] = queue.Queue()
        self.next_id = 1
        self.pump = threading.Thread(target=self._pump, daemon=True)
        self.pump.start()

    def _pump(self) -> None:
        assert self.proc.stdout is not None
        try:
            for line in self.proc.stdout:
                line = line.strip()
                if line:
                    self.lines.put(line)
        except Exception as exc:  # noqa: BLE001 - a dead stream must outlive the thread
            self.lines.put(_STREAM_DEAD)
            return
        self.lines.put(_STREAM_DEAD)

    def send(self, payload: dict) -> None:
        assert self.proc.stdin is not None
        self.proc.stdin.write(json.dumps(payload) + "\n")
        self.proc.stdin.flush()

    def call(self, method: str, params: dict | None, deadline: float) -> dict:
        rid = self.next_id
        self.next_id += 1
        self.send({"jsonrpc": "2.0", "id": rid, "method": method, "params": params or {}})
        while time.time() < deadline:
            remaining = max(0.05, deadline - time.time())
            try:
                line = self.lines.get(timeout=remaining)
            except queue.Empty:
                break
            if line is _STREAM_DEAD:
                break
            try:
                msg = json.loads(line)
            except json.JSONDecodeError:
                continue
            if msg.get("id") == rid:
                return msg
        return {}

    def notify(self, method: str, params: dict | None = None) -> None:
        self.send({"jsonrpc": "2.0", "method": method, "params": params or {}})

    def close(self) -> None:
        try:
            if self.proc.stdin:
                self.proc.stdin.close()
        except OSError:
            pass
        try:
            self.proc.terminate()
            self.proc.wait(timeout=3)
        except Exception:
            try:
                self.proc.kill()
                self.proc.wait(timeout=3)
            except Exception:
                pass
        self.pump.join(timeout=1)
        for handle in (self.proc.stdin, self.proc.stdout):
            if handle:
                handle.close()


def probe(name: str, spec: dict, root: str) -> dict:
    result = {"name": name, "status": "dead", "tools": 0, "step": "", "note": ""}
    ok, note = precheck(spec, root)
    result["note"] = note
    if not ok:
        result["status"] = "blocked"
        return result

    argv = argv_for(spec, root)
    try:
        client = Stdio(argv, root, child_env(spec, root))
    except OSError as exc:
        result["step"] = "spawn: " + str(exc)
        return result

    try:
        deadline = time.time() + TIMEOUT
        init = client.call(
            "initialize",
            {
                "protocolVersion": "2024-11-05",
                "capabilities": {},
                "clientInfo": {"name": "mahi-doctor", "version": "1"},
            },
            deadline,
        )
        if not init:
            result["step"] = "initialize: no reply within %ds" % int(TIMEOUT)
            return result
        if "error" in init:
            result["step"] = "initialize: " + json.dumps(init["error"])[:120]
            return result
        result["step"] = "initialize"

        client.notify("notifications/initialized")
        listed = client.call("tools/list", {}, time.time() + TIMEOUT)
        if not listed:
            result["step"] = "tools/list: no reply"
            return result
        if "error" in listed:
            result["step"] = "tools/list: " + json.dumps(listed["error"])[:120]
            return result
        tools = (listed.get("result") or {}).get("tools") or []
        result["tools"] = len(tools)
        if not tools:
            result["step"] = "tools/list: empty"
            return result
        result["status"] = "alive"
        result["step"] = "tools/list"
        return result
    except Exception as exc:  # noqa: BLE001 - doctor reports, never raises
        result["step"] = "error: " + str(exc)[:120]
        return result
    finally:
        client.close()


def emit_config(catalog: dict, path: str) -> int:
    servers = {}
    for name, spec in catalog.get("servers", {}).items():
        root = os.path.normpath(os.path.join(KIT, "mcp", spec.get("root", "")))
        env = {}
        if spec.get("runtime") == "python":
            src = os.path.join(root, "src")
            if os.path.isdir(src):
                env["PYTHONPATH"] = src
        entry = {
            "type": "local",
            "command": argv_for(spec, root),
            "enabled": True,
        }
        if env:
            entry["environment"] = env
        servers[name] = entry
    fragment = {"$schema": "https://opencode.ai/config.json", "mcp": {"servers": servers}}
    os.makedirs(os.path.dirname(os.path.abspath(path)), exist_ok=True)
    with open(path, "w", encoding="utf-8") as fh:
        json.dump(fragment, fh, indent=2)
        fh.write("\n")
    print("wrote " + path + " (" + str(len(servers)) + " servers)")
    return 0


def main() -> int:
    # Server names and notes can carry non-ASCII; a cp1252 console must not
    # kill the report on the way out.
    for stream in (sys.stdout, sys.stderr):
        try:
            stream.reconfigure(encoding="utf-8", errors="replace")
        except Exception:
            pass
    ap = argparse.ArgumentParser(description="bench MCP doctor")
    ap.add_argument("--emit-config", action="store_true", help="write the OpenCode v2 config fragment")
    ap.add_argument("--out", default=os.path.join(KIT, "mcp", "mcp.servers.json"), help="fragment destination")
    ap.add_argument("--json", action="store_true", help="machine-readable report")
    ap.add_argument("--only", action="append", default=[], help="limit to these server names")
    ap.add_argument("--skip-probe", action="store_true", help="preconditions only, do not spawn")
    args = ap.parse_args()

    catalog = load_catalog()
    if args.emit_config:
        return emit_config(catalog, args.out)

    report = []
    for name, spec in catalog.get("servers", {}).items():
        if args.only and name not in args.only:
            continue
        root = os.path.normpath(os.path.join(KIT, "mcp", spec.get("root", "")))
        if args.skip_probe:
            ok, note = precheck(spec, root)
            report.append({"name": name, "status": "ready" if ok else "blocked", "tools": 0, "step": "", "note": note})
        else:
            report.append(probe(name, spec, root))

    if args.json:
        print(json.dumps(report, indent=2))
    else:
        for r in report:
            line = "%-10s %-8s tools=%-3d %s" % (r["name"], r["status"], r["tools"], r["step"])
            if r["note"]:
                line += "  [" + r["note"] + "]"
            print(line)
        alive = sum(1 for r in report if r["status"] == "alive")
        dead = sum(1 for r in report if r["status"] == "dead")
        blocked = sum(1 for r in report if r["status"] == "blocked")
        print("")
        print("doctor: %d alive, %d blocked, %d dead" % (alive, blocked, dead))

    return 1 if any(r["status"] == "dead" for r in report) else 0


if __name__ == "__main__":
    sys.exit(main())
