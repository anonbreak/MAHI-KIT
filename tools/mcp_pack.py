"""Manage Mahi's five opt-in MCP integrations without changing global settings.

Python 3.11+. Commands: list, bundle, verify, doctor, prepare, config, run, probe.
Preparation installs wrapper dependencies only; external engines stay separate.
"""
import argparse
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import time

import mcp_sources
from extract_original_skills import ensure_plain_path

ROOT = Path(__file__).resolve().parents[1]
PACK = ROOT / "mcp"


def catalog():
    return json.loads((PACK / "catalog.json").read_text(encoding="utf-8"))


def server_root(server):
    return mcp_sources.contained(PACK, server["root"])


def venv_interpreter():
    return PACK / ".venv" / ("Scripts/python.exe" if os.name == "nt" else "bin/python")


def python_runtime():
    override = os.environ.get("MAHI_MCP_PYTHON")
    if override:
        resolved = shutil.which(override)
        if not resolved:
            raise ValueError("MAHI_MCP_PYTHON does not resolve to an executable")
        return resolved
    venv = venv_interpreter()
    return str(venv) if venv.is_file() else sys.executable


def child_environment(server):
    env = os.environ.copy()
    env.update(PYTHONUNBUFFERED="1", PYTHONDONTWRITEBYTECODE="1", PYTHONNOUSERSITE="1",
               PYTHONIOENCODING="utf-8")
    if server["runtime"] == "python":
        env["PYTHONPATH"] = str(server_root(server) / "src")
    return env


def node_runtime():
    """Absolute path to node. PATH first, then the known install roots - the
    shell that runs right after an auto-install may not have the refreshed PATH."""
    found = shutil.which("node")
    if found:
        return found
    home = Path(os.path.expanduser("~"))
    if os.name == "nt":
        candidates = [
            Path(r"C:\Program Files\nodejs\node.exe"),
            Path(r"C:\Program Files (x86)\nodejs\node.exe"),
            home / "AppData" / "Local" / "Programs" / "nodejs" / "node.exe",
            home / "scoop" / "apps" / "nodejs-lts" / "current" / "node.exe",
        ]
    else:
        candidates = [Path("/usr/local/bin/node"), Path("/usr/bin/node"), Path("/opt/homebrew/bin/node")]
    for candidate in candidates:
        if candidate.is_file():
            return str(candidate)
    return None


def npm_runtime():
    """Absolute path to npm. PATH first, then the directory holding node - after an
    auto-install the shell can have node on disk and npm beside it while neither is
    on the PATH this process inherited."""
    names = ("npm.cmd", "npm") if os.name == "nt" else ("npm",)
    for name in names:
        found = shutil.which(name)
        if found:
            return found
    node = node_runtime()
    if node:
        directory = Path(node).parent
        for name in names:
            candidate = directory / name
            if candidate.is_file():
                return str(candidate)
    return None


def launch_spec(name):
    server = catalog()["servers"][name]
    cwd = server_root(server)
    if server["runtime"] == "python":
        argv = [python_runtime(), "-m", server["module"], *server.get("args", [])]
    else:
        node = node_runtime()
        if not node:
            raise ValueError("Node.js not found on PATH or in the known install roots")
        entry = cwd / server["entry"]
        if not entry.is_file():
            raise ValueError(f"Missing built entrypoint; run prepare --server {name}")
        argv = [node, str(entry)]
        if server.get("binary"):
            argv.append(os.environ.get(server["binary_env"], server["binary"]))
    return argv, cwd, child_environment(server)


def make_config():
    servers = {}
    for name in catalog()["servers"]:
        servers[f"mahi-{name}"] = {
            "type": "local",
            "command": [sys.executable, "-B", str(Path(__file__).resolve()), "run", "--server", name],
            "cwd": str(ROOT),
            "disabled": True,
        }
    return {"$schema": "https://opencode.ai/config.json", "mcp": {"servers": servers},
            "skills": [str(ROOT / "forge" / "mcp-skills")]}


def write_config(target):
    target = target.absolute()
    ensure_plain_path(target)
    target.parent.mkdir(parents=True, exist_ok=True)
    # Explicit output is new-only: never replace a user's live configuration.
    with target.open("x", encoding="utf-8") as stream:
        json.dump(make_config(), stream, indent=2)
        stream.write("\n")


def selected(name):
    servers = catalog()["servers"]
    return servers if name == "all" else {name: servers[name]}


def interpreter_info(server):
    """Say which interpreter a dependency check actually ran against."""
    if server["runtime"] != "node":
        source = ("MAHI_MCP_PYTHON override" if os.environ.get("MAHI_MCP_PYTHON")
                  else "kit venv" if venv_interpreter().is_file() else "ambient interpreter")
        return {"kind": "python", "path": python_runtime(), "source": source,
                "isolated": venv_interpreter().is_file()}
    return {"kind": "node", "path": shutil.which("node") or "", "source": "PATH",
            "isolated": False}


def doctor(name="all"):
    records = []
    for key, server in selected(name).items():
        directory = server_root(server)
        issues, backend = [], []
        if not directory.is_dir():
            issues.append("Source bundle missing: run bundle first")
        if server["runtime"] == "node":
            if not shutil.which("node"):
                issues.append("Node.js is not on PATH")
            if not (directory / server["entry"]).is_file():
                issues.append("Built entrypoint missing: run prepare")
            if not (directory / "node_modules/@modelcontextprotocol/sdk").is_dir():
                issues.append("Node dependencies missing: run prepare")
        else:
            try:
                code = "import importlib.util,json,sys;print(json.dumps([m for m in sys.argv[1:] if importlib.util.find_spec(m) is None]))"
                result = subprocess.run([python_runtime(), "-c", code, *server["imports"]],
                                        env=child_environment(server), capture_output=True,
                                        text=True, encoding="utf-8", timeout=20)
                if result.returncode:
                    issues.append("Python dependency check failed")
                else:
                    missing = json.loads(result.stdout)
                    if missing:
                        issues.append("Missing Python packages: " + ", ".join(missing))
            except (OSError, ValueError, subprocess.TimeoutExpired) as error:
                issues.append(str(error))
        if server.get("binary"):
            binary = os.environ.get(server["binary_env"], server["binary"])
            backend.append({"requirement": server["binary"], "present": bool(shutil.which(binary)),
                            "configure_with": server["binary_env"]})
        if key == "hacktricks":
            docs = directory / "hacktricks"
            backend.append({"requirement": "rg", "present": bool(shutil.which("rg"))})
            backend.append({"requirement": "Local documentation corpus", "present": docs.is_dir()
                            and any(docs.rglob("*.md"))})
        records.append({"server": key, "title": server["title"], "interpreter": interpreter_info(server),
                        "wrapper_issues": issues,
                        "wrapper_prerequisites_present": not issues,
                        "backend": backend, "backend_notes": server["backend"],
                        "backend_execution_tested": False})
    return records


# Two classes of failure are safe to repeat, and an install from a fresh zip has to
# survive both. Windows hands back the lock markers while antivirus or an indexer
# still holds a node_modules tree that was just rewritten; the network markers show
# up when DNS or a registry blurs partway through a download. Neither is a defect in
# what we are installing, and both clear on their own.
TRANSIENT_MARKERS = (
    # transient file lock
    "EBUSY", "EPERM", "ENOTEMPTY", "EBADF", "resource busy or locked",
    "another process has the file locked", "-4082", "-4083", "-4005",
    # transient network
    "getaddrinfo failed", "NameResolutionError", "Failed to resolve",
    "Temporary failure in name resolution", "Could not fetch URL",
    "max retries exceeded", "Connection aborted", "ConnectionResetError",
    "Read timed out", "ReadTimeoutError", "Retry(total=0",
)


def run_checked(argv, cwd, env, attempts=4, wait=5):
    print("Running: " + subprocess.list2cmdline(argv), file=sys.stderr)
    result = None
    for attempt in range(1, attempts + 1):
        result = subprocess.run(argv, cwd=cwd, env=env, check=False, capture_output=True,
                                text=True, encoding="utf-8", errors="replace", timeout=600)
        if result.returncode == 0:
            return result
        blob = (result.stderr or "") + (result.stdout or "")
        if attempt < attempts and any(marker in blob for marker in TRANSIENT_MARKERS):
            print("Transient lock or network failure; retrying in " + str(wait * attempt)
                  + "s (attempt " + str(attempt) + "/" + str(attempts) + ")", file=sys.stderr)
            time.sleep(wait * attempt)
            continue
        break
    if result.stdout:
        sys.stderr.write(result.stdout)
    if result.stderr:
        sys.stderr.write(result.stderr)
    raise subprocess.CalledProcessError(result.returncode, argv)


def prepare(name):
    integrity = mcp_sources.verify(PACK)
    if not integrity["ok"]:
        raise ValueError("Source integrity check failed: " + "; ".join(integrity["errors"][:5]))
    env = os.environ.copy()
    env.update(PIP_CACHE_DIR=str(PACK / ".cache/pip"), PIP_DISABLE_PIP_VERSION_CHECK="1",
               PIP_NO_INPUT="1", npm_config_cache=str(PACK / ".cache/npm"),
               npm_config_ignore_scripts="true", SKIP_POSTINSTALL="1")
    for key, server in selected(name).items():
        directory = server_root(server)
        if server["runtime"] == "python":
            if os.environ.get("MAHI_MCP_PYTHON"):
                interpreter = python_runtime()
            else:
                interpreter = venv_interpreter()
                if not interpreter.is_file():
                    run_checked([sys.executable, "-m", "venv", str(PACK / ".venv")], ROOT, env)
            run_checked([str(interpreter), "-m", "pip", "install", "--no-input", *server["packages"]], ROOT, env)
        else:
            npm = npm_runtime()
            node = node_runtime()
            if not npm or not node:
                raise ValueError("Node.js and npm are required for wrapper preparation; "
                                 "run lib/ensure-runtimes.ps1 (or bash lib/ensure-runtimes.sh)")
            mode = "ci" if (directory / "package-lock.json").exists() else "install"
            run_checked([npm, mode, "--include=dev", "--ignore-scripts", "--no-audit", "--no-fund"], directory, env)
            # Invoke the compiler directly; no package lifecycle scripts run.
            compiler = directory / "node_modules/typescript/bin/tsc"
            if not compiler.is_file():
                raise ValueError(f"TypeScript compiler missing after installation: {key}")
            run_checked([node, str(compiler), "--project", str(directory / "tsconfig.json")], directory, env)
    return {"prepared": list(selected(name)), "native_engines_installed": False,
            "global_configuration_changed": False}


def validate_skills():
    import re
    errors = []
    for name, server in catalog()["servers"].items():
        file = ROOT / "forge/mcp-skills" / server["skill"] / "SKILL.md"
        try:
            text = file.read_text(encoding="utf-8")
            if not re.search(r"(?m)^name: " + re.escape(server["skill"]) + r"$", text):
                errors.append(f"{name}: skill name mismatch")
            if not re.search(r'(?m)^description: [\"\'].+[\"\']$', text):
                errors.append(f"{name}: missing quoted description")
            if len(text.splitlines()) > 500:
                errors.append(f"{name}: skill exceeds 500 lines")
        except OSError as error:
            errors.append(str(error))
    return errors


def run_server(name):
    result = mcp_sources.verify(PACK)
    if not result["ok"]:
        raise ValueError("Bundled sources changed; inspect with verify before launching")
    argv, cwd, env = launch_spec(name)
    # Inherit all three stdio streams unchanged: stdout belongs only to MCP.
    child = subprocess.Popen(argv, cwd=cwd, env=env)
    try:
        return child.wait()
    except KeyboardInterrupt:
        child.terminate()
        try:
            child.wait(timeout=5)
        except subprocess.TimeoutExpired:
            child.kill()
            child.wait()
        return 130


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    sub = parser.add_subparsers(dest="action", required=True)
    sub.add_parser("list", help="List selected integrations and requirements")
    imp = sub.add_parser("bundle", help="Copy allowlisted original sources, no execution")
    imp.add_argument("--source", type=Path, required=True)
    sub.add_parser("verify", help="Verify source hashes and integration skill metadata")
    config = sub.add_parser("config", help="Write a NEW disabled OpenCode v2 config fragment")
    config.add_argument("--output", type=Path, required=True)
    names = list(catalog()["servers"])
    for action in ("doctor", "prepare", "run", "probe"):
        command = sub.add_parser(action)
        command.add_argument("--server", choices=names + (["all"] if action in ("doctor", "prepare") else []),
                             default="all" if action in ("doctor", "prepare") else None,
                             required=action in ("run", "probe"))
        if action == "probe":
            command.add_argument("--timeout", type=int, default=15, choices=range(1, 61))
            command.add_argument("--output", type=Path)
    args = parser.parse_args()
    try:
        if args.action == "list":
            result = catalog()
        elif args.action == "bundle":
            result = mcp_sources.bundle(args.source.resolve(), PACK, catalog())
        elif args.action == "config":
            write_config(args.output)
            result = {"path": str(args.output.absolute()), "disabled_servers": 5,
                      "note": "OpenCode v2 fragment; merge mcp.servers and skills into your chosen config. Regenerate after moving the kit."}
        elif args.action == "verify":
            result = mcp_sources.verify(PACK)
            result["skill_errors"] = validate_skills()
            result["ok"] = result["ok"] and not result["skill_errors"]
        elif args.action == "doctor":
            result = doctor(args.server)
        elif args.action == "prepare":
            result = prepare(args.server)
        elif args.action == "run":
            return run_server(args.server)
        else:
            from mcp_probe import probe
            if not mcp_sources.verify(PACK)["ok"]:
                raise ValueError("Source integrity check failed")
            result = probe(*launch_spec(args.server), timeout=args.timeout)
            result["server"] = args.server
            if args.output:
                ensure_plain_path(args.output.absolute())
                args.output.parent.mkdir(parents=True, exist_ok=True)
                with args.output.open("x", encoding="utf-8") as stream:
                    json.dump(result, stream, indent=2)
                    stream.write("\n")
        print(json.dumps(result, indent=2))
        return 1 if isinstance(result, dict) and result.get("ok") is False else 0
    except (OSError, ValueError, KeyError, subprocess.SubprocessError) as error:
        print(f"Mahi MCP: {error}", file=sys.stderr)
        return 1


if __name__ == "__main__":
    sys.exit(main())
