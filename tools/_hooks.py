"""Count hook-name literals inside the opencode binary.

Usage: python _hooks.py
Reports how often each candidate plugin-hook identifier appears in the compiled
CLI, so the supported session.hook() names can be pinned before rewriting the
forge plugin against the v2.4.2 Effect-based plugin API.
"""

EXE = r"C:\Users\Rayyan\AppData\Roaming\npm\node_modules\@opencode\cli\bin\opencode.exe"

NEEDLES = [
    "chat.message", "chat.params", "chat.headers",
    "system.transform", "messages.transform", "experimental.chat",
    "session.compact", "session.idle", "session.error", "session.diff",
    "message.part", "message.updated", "tool.execute.before",
    "tool.execute.after", "permission.ask", "permission.updated",
    "shell.env", "file.edited", "file.watcher.update",
    "instructions.entry.put", "aisdk.hook", "defineEffect",
]

data = open(EXE, "rb").read()
for n in NEEDLES:
    print(f"{n:34s} {data.count(b'\"' + n.encode() + b'\"'):4d}  {data.count(n.encode()):4d}")
