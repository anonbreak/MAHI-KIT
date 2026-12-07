#!/usr/bin/env python3
"""Start the MCP backends this machine can start, and say exactly what it cannot.

The doctor only reports. This tool acts: it resolves the runtimes, runs the
dependency/build step for each server, launches the external host application
when one is installed and its listener is cold, waits for the port, and then
re-runs the doctor for the servers it touched.

  python tools/mcp_start.py                   # everything in the catalog
  python tools/mcp_start.py --server ghidra   # one server
  python tools/mcp_start.py --prepare-only    # deps + builds, never launch a GUI
  python tools/mcp_start.py --json            # machine-readable plan + result

Exit codes: 0 every server is live or was already live, 2 a server needs a human
action (host application not installed, licence not accepted), 1 this tool failed.
"""

from __future__ import annotations

import argparse
import json
import os
import subprocess
import sys
import time

import mcp_doctor
import mcp_pack

# Host applications that own a listener the MCP server connects *into*. Keyed by
# server name; the tuples are the executable names tried in order, windows first.
HOST_BINARIES = {
    "ghidra": ("ghidraRun.bat", "ghidraRun", "ghidra.bat", "ghidra"),
    "ida": ("ida64.exe", "ida.exe", "ida64", "ida", "idat64.exe", "idat.exe"),
}

# Install roots searched without trusting PATH, same reason mcp_doctor._extra_dirs
# exists: the shell that ran the installer snapshotted PATH before the install.
HOST_DIRS = (
    r"C:\Program Files\Ghidra",
    r"C:\Program Files (x86)\Ghidra",
    r"C:\tools\ghidra",
    r"C:\Program Files\IDA Professional 9.0",
    r"C:\Program Files\IDA 7.7",
    r"C:\Program Files (x86)\IDA 7.7",
    "/opt/ghidra",
    "/Applications/IDA Professional 9.0.app/Contents/MacOS",
)


def find_host(name: str) -> str | None:
    """Absolute path to the host application binary, or None."""
    override = os.environ.get(name.upper() + "_HOME", "").strip()
    if override and os.path.isdir(override):
        for binary in HOST_BINARIES.get(name, ()):
            candidate = os.path.join(override, binary)
            if os.path.isfile(candidate):
                return os.path.normpath(candidate)
            found = mcp_doctor.resolve_binary(binary)
            if found:
                return found
    for binary in HOST_BINARIES.get(name, ()):
        found = mcp_doctor.resolve_binary(binary)
        if found:
            return found
    for directory in HOST_DIRS:
        if not os.path.isdir(directory):
            continue
        for binary in HOST_BINARIES.get(name, ()):
            candidate = os.path.join(directory, binary)
            if os.path.isfile(candidate):
                return os.path.normpath(candidate)
        # Ghidra unpacks into a versioned subdirectory; one level is enough.
        try:
            children = sorted(os.listdir(directory), reverse=True)
        except OSError:
            continue
        for child in children:
            for binary in HOST_BINARIES.get(name, ()):
                candidate = os.path.join(directory, child, binary)
                if os.path.isfile(candidate):
                    return os.path.normpath(candidate)
    return None


def launch_host(name: str, binary: str) -> subprocess.Popen:
    """Start the host application detached from this console's stdio."""
    flags = 0
    if os.name == "nt":
        flags = getattr(subprocess, "DETACHED_PROCESS", 0) | getattr(subprocess, "CREATE_NEW_PROCESS_GROUP", 0)
    return subprocess.Popen(
        [binary],
        cwd=os.path.dirname(binary) or None,
        stdin=subprocess.DEVNULL,
        stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL,
        creationflags=flags,
        close_fds=True,
    )


def wait_for_port(port: int, deadline: float) -> bool:
    while time.time() < deadline:
        if mcp_doctor.port_open(int(port)):
            return True
        time.sleep(1.0)
    return mcp_doctor.port_open(int(port))


def needs_backend(spec: dict) -> bool:
    return bool(spec.get("requires_port"))


def start_server(name: str, spec: dict, options) -> dict:
    root = os.path.normpath(os.path.join(mcp_doctor.KIT, "mcp", spec.get("root", "")))
    entry = {"server": name, "steps": [], "state": "ready", "action": ""}

    def note(text: str) -> None:
        entry["steps"].append(text)
        print("  - " + name + ": " + text)

    ok, pre = mcp_doctor.precheck(spec, root)
    if not ok:
        # A cold dependency set or a missing node build is fixable from here, in both
        # modes; a closed port is not (that is the host application's job).
        fixable = ("dependencies not importable", "entry missing", "run lib/bootstrap.ps1")
        if any(marker in pre for marker in fixable):
            note("deps/build incomplete (" + pre + ") - running prepare")
            try:
                prepared = mcp_pack.prepare(name)
                note("prepare: " + json.dumps(prepared.get(name, prepared))[:160])
            except (OSError, ValueError, subprocess.SubprocessError) as exc:
                entry["state"] = "failed"
                entry["action"] = "prepare raised: " + str(exc)
                note(entry["action"])
                return entry
            ok, pre = mcp_doctor.precheck(spec, root)
        elif not needs_backend(spec):
            entry["state"] = "failed"
            entry["action"] = pre
            note("blocked: " + pre)
            return entry

    if needs_backend(spec):
        port = int(spec["requires_port"])
        if mcp_doctor.port_open(port):
            note("backend already listening on 127.0.0.1:%d" % port)
        elif options.prepare_only:
            entry["state"] = "needs_human"
            entry["action"] = "%s must be listening on 127.0.0.1:%d" % (name, port)
            note("skipped launch (--prepare-only); " + entry["action"])
        else:
            binary = find_host(name)
            if not binary:
                entry["state"] = "needs_human"
                entry["action"] = (spec.get("backend") or "host application") + \
                    "; install it then re-run this command"
                note("host application not found on this machine")
            else:
                note("launching " + binary)
                try:
                    launch_host(name, binary)
                except OSError as exc:
                    entry["state"] = "failed"
                    entry["action"] = "launch failed: " + str(exc)
                    note(entry["action"])
                    return entry
                if wait_for_port(port, time.time() + options.wait):
                    note("backend up on 127.0.0.1:%d" % port)
                    if name == "ghidra":
                        note("the Ghidra bridge answers only with a program open in the tool")
                else:
                    entry["state"] = "needs_human"
                    entry["action"] = ("started %s but 127.0.0.1:%d never opened; open a program and "
                                       "enable the %s extension/plugin, then re-run" % (binary, port, name))
                    note(entry["action"])

    if ok or mcp_doctor.port_open(int(spec.get("requires_port", 0) or 0)):
        probe = mcp_doctor.probe(name, spec, root)
        entry["doctor"] = probe
        if probe["status"] == "alive":
            note("alive, %d tools" % probe["tools"])
        elif probe["status"] == "blocked":
            entry["state"] = "needs_human"
            entry["action"] = probe["note"]
            note("still blocked: " + probe["note"])
        else:
            entry["state"] = "failed"
            entry["action"] = probe.get("step") or probe.get("note") or "spawn failed"
            note("dead: " + entry["action"])
    else:
        entry["state"] = "needs_human"
        entry["action"] = entry["action"] or pre
        note("precondition unmet: " + pre)
    return entry


def main() -> int:
    for stream in (sys.stdout, sys.stderr):
        try:
            stream.reconfigure(encoding="utf-8", errors="replace")
        except Exception:
            pass
    ap = argparse.ArgumentParser(description="start the kit's MCP backends")
    ap.add_argument("--server", action="append", default=[], help="limit to these server names")
    ap.add_argument("--wait", type=int, default=90, help="seconds to wait for a host application's port")
    ap.add_argument("--prepare-only", action="store_true", help="deps and builds only, never launch a GUI")
    ap.add_argument("--json", action="store_true", help="machine-readable result")
    args = ap.parse_args()

    catalog = mcp_doctor.load_catalog()
    wanted = args.server or list(catalog.get("servers", {}))
    unknown = [n for n in wanted if n not in catalog.get("servers", {})]
    if unknown:
        print("unknown server: " + ", ".join(unknown), file=sys.stderr)
        print("known: " + ", ".join(catalog.get("servers", {})), file=sys.stderr)
        return 1

    try:
        runtimes = (("python", mcp_pack.python_runtime()), ("node", mcp_pack.node_runtime()),
                    ("npm", mcp_pack.npm_runtime()))
    except ValueError as exc:
        print(str(exc), file=sys.stderr)
        return 1
    absent = [label for label, path in runtimes if not path]
    if absent:
        print("note: %s not found on PATH or in the known install roots; run "
              "lib/ensure-runtimes.ps1 (or bash lib/ensure-runtimes.sh) and retry"
              % ", ".join(absent))

    results = []
    for name in wanted:
        print("== " + name)
        results.append(start_server(name, catalog["servers"][name], args))

    live = sum(1 for r in results if r["state"] == "ready")
    human = sum(1 for r in results if r["state"] == "needs_human")
    failed = sum(1 for r in results if r["state"] == "failed")

    if args.json:
        print(json.dumps(results, indent=2))
    else:
        print("")
        print("start: %d ready, %d needs-human, %d failed" % (live, human, failed))
        for r in results:
            if r["state"] != "ready":
                print("  %s [%s] %s" % (r["server"], r["state"], r["action"]))
    if failed:
        return 1
    return 2 if human else 0


if __name__ == "__main__":
    sys.exit(main())
