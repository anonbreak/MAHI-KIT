"""Dump the call sites of each session hook so handler signatures are known.

Usage: python _sig.py
Prints the byte window around every `.hook("<name>", ...)` dispatch found in the
embedded JS for the hook names the forge plugin needs: context, prompt, generate,
compaction, title, evaluate, model.request, http.request, execute.before/after.
"""

import re

EXE = r"C:\Users\Rayyan\AppData\Roaming\npm\node_modules\@opencode\cli\bin\opencode.exe"

NAMES = [
    "context", "prompt", "generate", "compaction", "title", "evaluate",
    "model.request", "http.request", "http.response", "fork", "retry",
    "language", "sdk", "execute.before", "execute.after", "tool.use",
]

data = open(EXE, "rb").read()

for name in NAMES:
    pat = re.compile(rb"\.hook\(\s*\"" + re.escape(name.encode()) + rb"\"")
    hits = [m.start() for m in pat.finditer(data)]
    print(f"\n########## {name}  sites={len(hits)} ##########")
    for off in hits:
        lo, hi = max(0, off - 260), min(len(data), off + 700)
        text = re.sub(rb"[^\x20-\x7e]", b".", data[lo:hi]).decode("ascii", "replace")
        print(f"\n--- offset {off} ---")
        print(text)
