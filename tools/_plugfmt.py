"""Extract the plugin-definition validation code from the opencode binary.

Prints a wide window around every occurrence of the LoadError text and around
co-located 'effect'/'setup' property reads, so the required export shape can be
reconstructed from the minified source embedded in the executable.
"""
import re

EXE = r"C:\Users\Rayyan\AppData\Roaming\npm\node_modules\@opencode\cli\bin\opencode.exe"

with open(EXE, "rb") as fh:
    data = fh.read()

def dump(needle: bytes, radius: int = 6000, limit: int = 3) -> None:
    hits = [m.start() for m in re.finditer(re.escape(needle), data)]
    print(f"\n===== {needle!r} hits={len(hits)} =====")
    for off in hits[:limit]:
        lo, hi = max(0, off - radius), min(len(data), off + radius)
        text = re.sub(rb"[^\x20-\x7e\n]", b".", data[lo:hi]).decode("ascii", "replace")
        # keep only lines with alphabetic content, they carry the JS
        keep = [ln for ln in text.split("\n") if re.search(r"[A-Za-z]{4}", ln)]
        print(f"\n--- offset {off} ---")
        print("\n".join(keep)[:9000])

dump(b"Plugin must export a default definition", 6000, 4)
