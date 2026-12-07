# /chain

Print the loaded chain. Read-only, no side effects.

## Steps

1. Resolve the chain directory: `$MAHI_FORGE_HOME/chain`, falling back to
   `~/.config/opencode/chain`, falling back to the kit's `forge/chain`.
2. Read `CHAIN.manifest.json`.
3. For each file in manifest order, print the name, the byte count, and the
   first heading line.
4. Print the manifest version and the total byte count.

If the manifest is missing or a listed file is absent, say which one, in one
line, and exit non-zero. Do not reconstruct the chain from memory.
