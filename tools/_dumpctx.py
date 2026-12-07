"""Dump readable context windows around byte offsets in the opencode binary.

Used to read the plugin/command directory-resolution code that the offsets
from _dirscan.py point at.
"""
import re
import sys

EXE = r"C:\Users\Rayyan\AppData\Roaming\npm\node_modules\@opencode\cli\bin\opencode.exe"

OFFSETS = [int(a) for a in sys.argv[1:]] or [
    261505308, 130914499, 105722513, 177521360, 175127781, 130863141,
]
WINDOW = 1200

with open(EXE, "rb") as fh:
    for off in OFFSETS:
        fh.seek(max(0, off - WINDOW // 2))
        raw = fh.read(WINDOW)
        text = re.sub(rb"[^\x20-\x7e\n]", b".", raw).decode("ascii", "replace")
        print(f"\n===== offset {off} =====")
        print(text)
