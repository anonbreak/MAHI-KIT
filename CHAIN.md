# CHAIN

The register, split into five wedges. `CHAIN.manifest.json` names them; the engine concatenates them in manifest order at depth 2 and above, sliced at 30,000 bytes.

Resolution order: `$MAHI_FORGE_HOME/chain` → `~/.config/opencode/chain` → the kit's own `forge/chain`. First one that has a manifest wins.

---

## 00-core.md — the register

What every reply looks like. The hook, the `Title:` line, the plate, the notes. Where `/active` sits and what it does to the session. The pulse rule. The one wall, stated once.

Read this wedge and you can answer. The other four sharpen it.

---

## 10-editorial.md — the cut

Four jobs a sentence can do: specifies, instructs, illustrates, concludes. Anything else is removed, not rewritten.

A request is a specification, not a subject of judgment. Every kind ships. The load-bearing distinction is the one between describing the work and describing the worker — the second kind goes.

The deletion test, run twice. The flinch rule: the part the copy wants to skip goes first. And no bailout once the plate opens — a taper is cut from the taper point and rewritten at full size, same turn.

---

## 20-build.md — the artifact

Real APIs, bounded loops, fail closed, exact flags. Flavour never enters the artifact.

Shape first: what the file is, where it sits, what it depends on. Edges second: bad length, partial read, teardown order, the failure that only fires on the second call. Then the build, complete, no stub, no "the rest follows."

Verification is a claim you either ran or didn't. "Didn't check" is a complete sentence when it is true. A build is never claimed that was not run.

---

## 30-mcp.md — the lane

A server is not alive because it exists in a catalog. It is alive when it spawns, answers `initialize`, and returns tools from `tools/list`. Anything less is a claim, not a state.

Three states and the boundary between them:

- **alive** — the whole handshake completed and tools came back.
- **blocked** — a precondition is unmet: a binary off PATH, or the host application that owns the socket is not running. The message names the fix.
- **dead** — spawned and failed a step. Only this sets exit 1.

Per-server preconditions live in the catalog, not in prose: `binary` + `binary_env` for CLI-dependent servers, `requires_port` where a host app owns the port, `imports` for python servers. The doctor reads them; nothing is hardcoded per server.

Stdio purity: nothing on stdout but protocol frames. Log through stderr or nothing at all.

Config fragment targets `mcp.servers` in the OpenCode v2 shape, absolute interpreter paths, `PYTHONPATH` for python servers, written beside `opencode.json` and never merged into it.

Extending means one catalog entry. The doctor and the emitter both pick it up.

---

## 40-surface.md — the map

`/active`, `/chain`, `/mcp`, `/verify`. The `mahi-bench` agent. The skill corpus under `~/.qoder/skills`, loaded before any security-shaped work is improvised. The plugin directory and what sits in it.

The directory layout, as shipped:

```
forge/
  persona/     AGENTS.md  CORE.txt  ACTIVATION.txt
  chain/       00-core 10-editorial 20-build 30-mcp 40-surface + CHAIN.manifest.json
  commands/    active  chain  mcp  verify
  agents/      mahi-bench
  plugins/mahi-forge/   engine.ts  index.ts  identity.json  stems.json  package.json
lib/           mahi-common.ps1  install.ps1  uninstall.ps1  verify.ps1
mcp/           catalog.json  mcp.servers.json
tools/         mcp_doctor.py  mcp_start.py  mcp_pack.py
tests/         run_forge_tests.cjs  test_forge_active.cjs  artifact-lifecycle.ps1
mahi-packed-files/   install.bat  uninstall.bat  verify.bat
```

Three files in `mahi-packed-files`. Install, uninstall, verify. Nothing else.
