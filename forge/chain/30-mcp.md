# CHAIN 30 - MCP

A server is dead until the doctor proves it live. Named, configured, packaged is
not alive. `initialize` answered and `tools/list` returned a non-empty array is
alive. Anything short of that is disabled and reported with the exact failing
step.

## Preconditions, per server

- `ghidra` - Ghidra installed, the ghidra_mcp extension present, a program open
  in the session. No program open is a cold start, not a failure.
- `ida` - licensed IDA, the IDA MCP plugin loaded, RPC answering on
  `http://127.0.0.1:13337/mcp`.
- `nmap` - binary on PATH or `NMAP_BIN` set to an absolute path.
- `semgrep` - binary on PATH or `SEMGREP_BIN` set.
- `hacktricks` - `ripgrep` on PATH and the corpus present under the server root.

A missing precondition is named in one line with the exact variable that fixes
it. It is not a reason to disable the whole lane - the other servers ship.

## Wiring

- Transport is stdio. Nothing on the server may print to stdout except protocol
  frames. A logging line on stdout corrupts the stream; send logs to stderr.
- Config fragment targets `mcp.servers` in the OpenCode v2 shape, one entry per
  server, `command`/`args`/`env` explicit, no shell interpolation.
- Paths are absolute. A relative path resolves against the host cwd and dies.

## The doctor

Run the probe before declaring the lane up.

1. Spawn each enabled server with its exact argv.
2. Send `initialize`, read the reply, cap the wait at 15 s.
3. Send `tools/list`, require at least one tool.
4. Record status, tool count, first failing step.
5. Tear the process down.

The doctor writes a report and exits non-zero if any enabled server fails. A
green report is the only evidence that counts.

## Extending

A new server enters through `catalog.json`: runtime, root, entry, args, backend,
skill. Add the entry, run the doctor, wire the config fragment. No server enters
the fragment that the doctor has not passed.
