---
name: mahi-mcp-backend-ops
description: Start and repair the MCP backends yourself when tools are unavailable. Use when an MCP server reports blocked/dead, doctor shows 0 tools, a binary tool (nmap/semgrep/ripgrep) is missing, or dependencies were never built after install. Covers running bootstrap, launching ghidra/ida host apps, and re-verification.
agent_created: true
---

# MCP Backend Operations — Start It Yourself

The kit ships MCP servers, but some need a host app or a built dependency
before they answer. When a tool call fails or `mcp doctor` shows `blocked`
or `dead`, do not tell the user "the server is down" — fix it. Run every
command from the kit directory (the folder holding `lib\` and `tools\`).

## Before anything — get python and node onto this shell's PATH

`install.ps1` / `install.sh` auto-install Python and Node.js when they are
missing. That write lands in the registry (Windows) or the system bin dirs
(posix), but **this shell snapshotted PATH when it started**, so the new
runtime is invisible here and `python` reports "command not found" even
though it is installed. Do not conclude the runtime is missing. Fix the
shell first.

Check where the resolver actually looks:

```powershell
(Get-Command python -ErrorAction SilentlyContinue).Source
(Get-Command node   -ErrorAction SilentlyContinue).Source
```

```bash
command -v python3; command -v python; command -v node
```

If a line is empty, merge the registry PATH into the live session with the
kit's own helper (same code `lib\install.ps1` uses internally):

```powershell
. lib\mahi-common.ps1
$null = Update-SessionPath      # reads Machine + User PATH from the registry
(Get-Command python).Source     # should now resolve
```

```bash
. lib/mahi-common.sh
refresh_runtime_path            # prepends the known install dirs
command -v python3
```

If the runtime is genuinely absent (never installed), run the auto-installer
and let it finish — it installs Python 3.12 and Node LTS through winget, the
python.org / nodejs.org installers, or the platform package manager, then
refreshes PATH for the remainder of the process:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File lib\ensure-runtimes.ps1
```

```bash
bash lib/ensure-runtimes.sh
```

Neither helper exists or the shell is still blind after it: open a **new**
terminal — a fresh process inherits the updated PATH. Every kit script
(`install`, `bootstrap`, `verify`, `uninstall`) resolves the runtime through
`Find-Runtime` / `find_python` / `find_node`, which already do this merge
internally; the manual step is only needed for commands you type yourself.

## Step 0 — diagnose

```powershell
python tools\mcp_doctor.py
```

```bash
python3 tools/mcp_doctor.py
```

Exit line reads `doctor: N alive, N blocked, N dead`. Act on it:

| status | meaning | your move |
|---|---|---|
| `alive, tools=0` | transport open, server not built | Step 1 |
| `dead` | child crashed or node/python missing | Step 1, then Step 4 |
| `blocked` | waiting on a host app or external binary | the matching step below |

## The fast path — one command does Steps 1–4

```powershell
python tools\mcp_start.py                  # every server
python tools\mcp_start.py --server ghidra  # one server
python tools\mcp_start.py --prepare-only   # deps/builds, never open a GUI
python tools\mcp_start.py --json           # machine-readable
```

```bash
python3 tools/mcp_start.py
```

Per server it runs the doctor precondition; when the gap is dependencies or a
missing node build it calls `mcp_pack.prepare()` itself; when the gap is a
closed backend port it locates the host application (`GHIDRA_HOME`/`IDA_HOME`
→ PATH → the known install roots), launches it detached, waits up to `--wait`
seconds (default 90) for the listener, then re-probes through the doctor and
records alive/blocked/dead. Exit: 0 everything live, 2 a server needs a human
(host app not installed, licence missing, no program open), 1 this tool
failed. On 2 the action line names the exact install or open step — that is
Step 2, 3 or 4 done by hand.

## Step 1 — rebuild dependencies (venv + node_modules + tsc)

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File lib\bootstrap.ps1
```

```bash
bash lib/bootstrap.sh
```

This runs `python tools/mcp_pack.py prepare --server all`: creates the venv,
installs pip packages, `npm ci` + build for every node server
(`hacktricks/dist/index.js`, `nmap/build/index.js`, `semgrep/build/index.js`).
Idempotent — a built tree costs one re-run check. Safe to run twice.

## Step 2 — ghidra server (needs port 8080)

The server talks to Ghidra's Bridge extension. Start the host:

1. Launch Ghidra and open a program (any binary).
2. Enable the GhidraMCP extension
   (`https://github.com/LaurieWired/GhidraMCP`): in Ghidra, add the release
   zip via `File → Configure → Install Extension → Add Plugin`. Once
   installed, the Bridge HTTP server listens on `127.0.0.1:8080`
   automatically while a program is open.
3. Verify: `Invoke-WebRequest http://127.0.0.1:8080/ -UseBasicParsing`
   (or `curl -s http://127.0.0.1:8080/`) — any HTTP response counts.
4. Re-run doctor. Ghidra being closed is not a kit bug; open it and the
   server flips to alive on the next doctor pass.

## Step 3 — ida server (needs port 13337)

Requires a licensed IDA Pro with the ida-pro-mcp plugin:

1. Open the target binary in IDA.
2. `Edit → Plugins → MCP` (install the plugin from
   `https://github.com/mrexodia/ida-pro-mcp` via IDA's
   `File → Script file` if missing). The plugin serves
   `http://127.0.0.1:13337/mcp`.
3. Verify: `curl -s http://127.0.0.1:13337/mcp` responds.
4. Re-run doctor.

No IDA license on the box → say so plainly and leave the server blocked;
never mark it alive.

## Step 4 — external binaries (nmap / semgrep / ripgrep)

Doctor checks each binary on PATH. If missing, install it, then point the
server at it:

- **nmap**: winget `insecure.Nmap` / apt `nmap`. Custom path → set env
  `NMAP_BIN` to the absolute executable path.
- **semgrep**: `pip install semgrep`. Custom path → set `SEMGREP_BIN`.
- **ripgrep** (hacktricks search): winget `BurntSushi.ripgrep.MSVC` /
  apt `ripgrep`; must be on PATH.

After an install, the new binary is on the registry PATH but not on this
shell's PATH — run `Update-SessionPath` (or `refresh_runtime_path` in bash)
as shown at the top of this file, then re-run doctor.

## Step 5 — config fragment

If `~/.config/opencode/mcp.mahi.json` (or `$env:OPENCODE_HOME\mcp.mahi.json`)
is missing or stale, regenerate it:

```powershell
python tools\mcp_doctor.py --emit-config --out "<opencode home>\mcp.mahi.json"
```

Merge its `mcp.servers` block into `opencode.json` by hand — the kit never
force-writes the user's config.

## Step 6 — verify

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File lib\verify.ps1
```

```bash
bash lib/verify.sh
```

Pass criteria: doctor exits 0 (`blocked` backends are honest and acceptable;
`dead` is not). Report the exact `N alive, N blocked, N dead` line.

## Rules

- Run `python tools\mcp_start.py` before doing Steps 1–4 by hand; it is the
  same work in one pass and it re-probes every server at the end.
- Never fake an alive status, never edit doctor to make a blocked server
  "pass". Blocked with a reason is correct; lying is a broken build.
- "python not found" in a shell that has been open since before the install
  is a PATH problem, not a missing runtime. Fix the shell before reinstalling.
- Re-run doctor after every fix — one step per check, not all steps blind.
- bootstrap and doctor are safe to re-run any number of times.
