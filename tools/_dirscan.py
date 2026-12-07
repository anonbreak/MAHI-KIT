"""Scan the opencode binary for config-directory string literals.

Answers, with byte offsets, which directory names the host actually reads
(plugin vs plugins, command vs commands, agent vs agents, skill vs skills),
and what it looks for inside a plugin folder.
"""
import mmap
import re
import sys

EXE = r"C:\Users\Rayyan\AppData\Roaming\npm\node_modules\@opencode\cli\bin\opencode.exe"

PATTERNS = [
    rb'"plugin"', rb'"plugins"', rb"'plugin'", rb"'plugins'",
    rb'"command"', rb'"commands"',
    rb'"agent"', rb'"agents"',
    rb'"skill"', rb'"skills"',
    rb'\.opencode/plugin', rb'\.opencode/plugins',
    rb'plugin/index', rb'plugins/index',
    rb'\.js"\)', rb'plugin\.\{',
]

def main() -> int:
    with open(EXE, "rb") as fh:
        data = mmap.mmap(fh.fileno(), 0, access=mmap.ACCESS_READ)
        for pat in PATTERNS:
            rx = re.compile(pat)
            hits = 0
            first = None
            for m in rx.finditer(data):
                hits += 1
                if first is None:
                    first = m.start()
                if hits >= 4000:
                    break
            flag = "HIT " if hits else "---"
            print(f"{flag} {pat.decode('utf8','replace'):28s} count={hits} first={first}")
        data.close()
    return 0

if __name__ == "__main__":
    sys.exit(main())
