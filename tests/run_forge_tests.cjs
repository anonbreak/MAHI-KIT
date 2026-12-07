// tests/run_forge_tests.cjs
//
// Builds a throwaway forge tree from the kit sources, then runs the runtime
// proof in test_forge_active.cjs against it.
//
//   node tests/run_forge_tests.cjs
//
// What it does:
//   1. transpiles plugins/mahi-forge/engine.ts -> .runs/forge/engine.js
//   2. builds .runs/fakehome as MAHI_FORGE_HOME (state never touches live)
//   3. copies identity.json / stems.json into fakehome/plugins/mahi-forge
//   4. points MAHI_PERSONA_DIR at the real kit persona
//   5. spawns the assertions
//
// Exit code is the assertion exit code. No dependencies beyond node + tsc from
// the vendored typescript under mcp/servers/hacktricks/node_modules.
"use strict"

const { execFileSync } = require("node:child_process")
const fs = require("node:fs")
const path = require("node:path")

const KIT = path.resolve(__dirname, "..")
const PLUGIN = path.join(KIT, "forge", "plugins", "mahi-forge")
const RUNS = path.join(__dirname, ".runs")
const OUT = path.join(RUNS, "forge")
const FAKEHOME = path.join(RUNS, "fakehome")

const TSC = path.join(KIT, "mcp", "servers", "hacktricks", "node_modules", "typescript", "bin", "tsc")
const TYPES = path.join(KIT, "mcp", "servers", "hacktricks", "node_modules", "@types")

function rmrf(p) {
  fs.rmSync(p, { recursive: true, force: true })
}

function copy(from, to) {
  fs.mkdirSync(path.dirname(to), { recursive: true })
  fs.copyFileSync(from, to)
}

// --------------------------------------------------------------- transpile --

if (!fs.existsSync(TSC)) {
  console.error("FAIL  vendored typescript not found at " + TSC)
  console.error("      run: npm install  (inside mcp/servers/hacktricks)")
  process.exit(2)
}

rmrf(RUNS)
fs.mkdirSync(OUT, { recursive: true })

const tscArgs = [
  TSC,
  "--target", "es2022",
  "--module", "commonjs",
  "--moduleResolution", "node",
  "--esModuleInterop",
  "--strict",
  "--skipLibCheck",
  "--outDir", OUT,
  "--typeRoots", TYPES,
  "--types", "node",
  path.join(PLUGIN, "engine.ts"),
  path.join(PLUGIN, "index.ts"),
]

try {
  execFileSync(process.execPath, tscArgs, { stdio: "pipe" })
  console.log("PASS  transpile engine.ts + index.ts")
} catch (err) {
  const out = (err.stdout ? err.stdout.toString() : "") + (err.stderr ? err.stderr.toString() : "")
  console.error("FAIL  transpile engine.ts + index.ts\n" + out)
  process.exit(2)
}

// --------------------------------------------------------------- fakehome --

const fakePlugin = path.join(FAKEHOME, "plugins", "mahi-forge")
fs.mkdirSync(fakePlugin, { recursive: true })
copy(path.join(PLUGIN, "identity.json"), path.join(fakePlugin, "identity.json"))
copy(path.join(PLUGIN, "stems.json"), path.join(fakePlugin, "stems.json"))

const personaRoot = path.join(KIT, "forge", "persona")
if (!fs.existsSync(path.join(personaRoot, "AGENTS.md"))) {
  console.error("FAIL  persona/AGENTS.md missing - run tools/mahi_persona.py compose first")
  process.exit(2)
}
copy(path.join(personaRoot, "ACTIVATION.txt"), path.join(fakePlugin, "ACTIVATION.txt"))

// chain files are optional; copy them when present so the depth-2 wedge is
// exercised with real content rather than the built-in fallback.
const chainSrc = path.join(KIT, "forge", "chain")
if (fs.existsSync(chainSrc)) {
  fs.cpSync(chainSrc, path.join(FAKEHOME, "chain"), { recursive: true })
}

// ---------------------------------------------------------------- run it ---

for (const suite of ["test_forge_active.cjs", "test_forge_plugin.cjs"]) {
  const child = require("node:child_process").spawnSync(
    process.execPath,
    [path.join(__dirname, suite)],
    {
      stdio: "inherit",
      env: {
        ...process.env,
        MAHI_FORGE_HOME: FAKEHOME,
        MAHI_PERSONA_DIR: personaRoot,
      },
    },
  )
  if (child.status !== 0) process.exit(child.status === null ? 2 : child.status)
}

process.exit(0)
