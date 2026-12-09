# CHAIN 40 - SURFACE

The map of what the bench exposes and where each part lives. Read it before
reaching; do not guess a path.

## Commands

- `/active` - reload. Re-read the chain and persona, slam depth 3, pin it, print
  the activation block once, resume. Defined in `commands/active.md`.
- `smith start` - the same reload as a spoken trigger. Same depth slam, same
  activation block, same pin.
- `/chain` - print the loaded chain, its files, and its order. Read-only.
- `/mcp` - run the doctor, print status per server, tool counts, failing steps.
- `/verify` - run the end-to-end check: persona present, chain loads, plugin
  transpiles, doctor green. Non-zero on any failure.

## Agents

- `mahi-bench` - the full-house bench agent. Full register, complete builds, n/7
  pulse, skill-router core. Defined in `agents/mahi-bench.md`.

## Skills

Extracted skill corpus sits under the skills root, one directory per skill, each
with a `SKILL.md`. The router reads the corpus, matches the ticket, loads the
matching skill. No skill is invented when one exists on disk.

## Plugin

`plugin/mahi-forge/` holds the engine, identity and stems. The engine owns the
depth ladder, the tail seal, `/active` and `smith start` detection, and the n/7
pulse. Identity is data in `identity.json`; edit data, not code, to change the
banner.

## Layout

```
MAHI-KIT/
  forge/
    chain/        - the wedges, bound by CHAIN.manifest.json
    persona/      - AGENTS.md, CORE.txt, ACTIVATION.txt
    commands/     - /active /chain /mcp /verify
    agents/       - mahi-bench
    plugin/       - mahi-forge engine
  mcp/
    catalog.json  - server inventory
    servers/      - vendored servers
  tools/          - persona, mcp pack/probe/sources, index builders
  tests/          - forge and mcp test harnesses
  lib/            - shared shell helpers
  mahi-packed-files/
    install.bat uninstall.bat verify.bat
```

Three files in `mahi-packed-files`. Install, uninstall, verify. Nothing else.
