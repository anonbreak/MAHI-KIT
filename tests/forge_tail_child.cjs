// tests/forge_tail_child.cjs
//
// Child probe for the tail-push channel. The engine reads MAHI_FORGE_TAIL at
// module load, so the only way to prove the alternate path is a fresh process.
// Spawned by test_forge_active.cjs; prints one JSON object on stdout.
"use strict"

const path = require("node:path")
const E = require(path.join(__dirname, ".runs", "forge", "engine.js"))

const system = [{ type: "text", text: "provider default system prompt" }]
const messages = [{ role: "user", content: "/active" }]

E.forgeHook("chat.message", {
  sessionID: "tail-child-" + Date.now().toString(36),
  system: system,
  messages: messages,
})

const tail = messages[messages.length - 1]
const text =
  typeof tail.content === "string"
    ? tail.content
    : tail.content.map((p) => (p && typeof p.text === "string" ? p.text : "")).join("\n")

process.stdout.write(
  JSON.stringify({
    tailPush: E.TAIL_PUSH,
    count: messages.length,
    role: tail.role,
    text: text,
  }),
)
