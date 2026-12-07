# /mcp

Run the doctor and report status. This is the only proof the MCP lane is alive.

## Steps

1. Read `mcp/catalog.json`.
2. For each server, check its precondition:
   - `ghidra` - Ghidra dir present, extension present.
   - `ida` - plugin present, RPC port answering.
   - `nmap` / `semgrep` - binary on PATH or env var set.
   - `hacktricks` - corpus present, `ripgrep` on PATH.
3. For each server whose precondition passes, spawn it, send `initialize`,
   wait up to 15 s, send `tools/list`, count tools, tear down.
4. Print one line per server: name, status, tool count, first failing step.
5. Exit non-zero if any enabled server failed a step it should have passed.

A server that fails a missing precondition is reported as `blocked`, with the
exact variable that fixes it. A server that spawns but fails `initialize` or
returns zero tools is `dead`, with the failing step named.

## Extending

Add the server to `catalog.json`, run `/mcp` until it is green, then wire the
config fragment. Nothing enters the fragment that the doctor has not passed.
