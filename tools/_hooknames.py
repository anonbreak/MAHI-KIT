"""Enumerate every literal hook name the host dispatches.

Usage: python _hooknames.py
Scans the minified JS embedded in opencode.exe for `.hook("name"` call sites and
`.hook("name",` registration sites, prints the unique names with counts. These
are the only strings client.session.hook()/tool.hook()/shell.hook() will ever
fire, so the forge plugin must register against them.
"""

import re
from collections import Counter

EXE = r"C:\Users\Rayyan\AppData\Roaming\npm\node_modules\@opencode\cli\bin\opencode.exe"

data = open(EXE, "rb").read()

names = Counter()
for m in re.finditer(rb"\.hook\(\s*\"([a-z0-9_.\-]{3,48})\"", data):
    names[m.group(1).decode()] += 1

print("== .hook(\"name\") call sites ==")
for name, count in sorted(names.items()):
    print(f"{count:4d}  {name}")

# Hook definitions are often declared as an object literal of effect tags.
print("\n== identifier:\"*Hook*\" annotations ==")
for m in sorted({x.decode() for x in re.findall(rb"identifier:\"[A-Za-z]*Hook[A-Za-z]*\"", data)}):
    print(m)

print("\n== quoted names containing a dot, near the word hook (windowed) ==")
found = Counter()
for m in re.finditer(rb"\bhook\w*\s*[:(]{1,3}.{0,400}", data, re.DOTALL):
    for inner in re.finditer(rb"\"([a-z][a-z0-9]*(?:\.[a-z0-9_]+){1,3})\"", m.group(0)):
        found[inner.group(1).decode()] += 1
for name, count in found.most_common(60):
    print(f"{count:4d}  {name}")
