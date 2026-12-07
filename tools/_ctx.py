"""Dump context windows around quoted literal needles in the opencode binary.

Usage: python _ctx.py NEEDLE [NEEDLE ...]
Prints the 900 bytes before and after each quoted occurrence so the session
hook registry (names + handler shapes) can be read out of the minified bundle.
"""

import re
import sys

EXE = r"C:\Users\Rayyan\AppData\Roaming\npm\node_modules\@opencode\cli\bin\opencode.exe"

data = open(EXE, "rb").read()

for name in sys.argv[1:]:
    needle = ('"' + name + '"').encode()
    hits = [m.start() for m in re.finditer(re.escape(needle), data)]
    print(f"\n########## {name}  quoted hits={len(hits)} ##########")
    for off in hits[:6]:
        lo, hi = max(0, off - 900), min(len(data), off + 900)
        text = re.sub(rb"[^\x20-\x7e]", b".", data[lo:hi]).decode("ascii", "replace")
        print(f"\n--- offset {off} ---")
        print(text)
