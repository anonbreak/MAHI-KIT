"""Pull named minified symbols or raw needles out of the opencode binary.

Usage: python _sym.py [--raw] NAME [NAME ...]
Prints the first ~2.5 KB at each match so minified plugin-loader internals can
be read.
"""
import re
import sys

EXE = r"C:\Users\Rayyan\AppData\Roaming\npm\node_modules\@opencode\cli\bin\opencode.exe"

args = sys.argv[1:]
raw = False
if args and args[0] == "--raw":
    raw = True
    args = args[1:]

with open(EXE, "rb") as fh:
    data = fh.read()

for name in args:
    if raw:
        pat = re.compile(re.escape(name.encode()))
    else:
        pat = re.compile((r"(function\s+%s\b|\b%s\s*=)" % (re.escape(name), re.escape(name))).encode())
    hits = [m.start() for m in pat.finditer(data)]
    print(f"\n########## {name}  hits={len(hits)} ##########")
    for off in hits[:5]:
        text = re.sub(rb"[^\x20-\x7e]", b".", data[off:off + 2500]).decode("ascii", "replace")
        print(f"\n--- offset {off} ---")
        print(text)
