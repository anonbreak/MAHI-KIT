# /verify

End-to-end check of the installed kit. Every line is a real test with a real
result. Non-zero exit on any failure.

## Checks

1. **Persona** - `persona/AGENTS.md`, `persona/CORE.txt`, `persona/ACTIVATION.txt`
   all present and non-empty. Print byte counts.
2. **Chain** - `chain/CHAIN.manifest.json` parses, every listed file present,
   total bytes printed.
3. **Activation text** - `persona/ACTIVATION.txt` contains the canonical banner
   block starting `MrMaHi is Here - Tell me what to Cook -`.
4. **Plugin transpile** - transpile `plugin/mahi-forge/engine.ts` with the
   vendored `tsc`, `--esModuleInterop`, `--strict`. Non-zero TS exit is a
   failure.
5. **MCP doctor** - run `/mcp`. Any `dead` server is a failure; `blocked` is a
   warning, not a failure.
6. **Surface** - `commands/active.md`, `commands/chain.md`, `commands/mcp.md`
   present; `agents/mahi-bench.md` present.

## Output

One line per check: name, `PASS`/`FAIL`/`WARN`, the evidence (byte count, tool
count, first error). Final line: `verify: PASS` or `verify: FAIL (n)`.
