#!/usr/bin/env python3
"""
build_index.py - build the skill resolver index for the MAHI corpus.

Scans a skills root (flat layout: <root>/<skill>/SKILL.md), reads the
frontmatter of every SKILL.md, and writes a name -> path map.

Categories come from the kit payload when it is supplied, so the flat install
keeps the routing metadata the router rule and /menu read:

    python tools/build_index.py --skills "$env:USERPROFILE\\.qoder\\skills" \
        --payload "payload\\home" --out "$env:USERPROFILE\\.qoder\\skills-index.json"

Output shape (one entry per skill):

    "<md5(name)[:16]>": {
        "name": "mahi-aim-assist",
        "category": "cheats",
        "description": "...",
        "path": "mahi-aim-assist"
    }
"""

import argparse
import hashlib
import json
import re
import sys
from pathlib import Path

FRONTMATTER = re.compile(r"^---\s*\n(.*?)\n---\s*\n?", re.DOTALL)


def read_frontmatter(skill_md: Path) -> dict:
    try:
        text = skill_md.read_text(encoding="utf-8", errors="replace")
    except OSError:
        return {}
    match = FRONTMATTER.match(text)
    if not match:
        return {}
    fields = {}
    for line in match.group(1).splitlines():
        if ":" not in line:
            continue
        key, _, value = line.partition(":")
        key = key.strip().lower()
        value = value.strip().strip("'\"")
        if key and value:
            fields[key] = value
    return fields


def build_categories(payload: Path) -> dict:
    """skill name -> category, from the kit payload tree."""
    categories = {}
    if not payload.is_dir():
        return categories
    for entry in sorted(payload.iterdir()):
        if not entry.is_dir():
            continue
        if (entry / "SKILL.md").is_file():
            categories[entry.name] = "core"
            continue
        for skill in sorted(entry.iterdir()):
            if skill.is_dir() and (skill / "SKILL.md").is_file():
                categories[skill.name] = entry.name
    return categories


def build_index(skills_root: Path, categories: dict) -> dict:
    index = {}
    if not skills_root.is_dir():
        return index
    for skill_dir in sorted(skills_root.iterdir()):
        skill_md = skill_dir / "SKILL.md"
        if not skill_dir.is_dir() or not skill_md.is_file():
            continue
        fields = read_frontmatter(skill_md)
        description = fields.get("description") or ""
        category = categories.get(skill_dir.name, "core")
        key = hashlib.md5(skill_dir.name.encode("utf-8")).hexdigest()[:16]
        index[key] = {
            "name": skill_dir.name,
            "category": category,
            "description": description,
            "path": skill_dir.name,
        }
    return index


def main() -> int:
    parser = argparse.ArgumentParser(description="MAHI skill index builder")
    parser.add_argument("--skills", default=str(Path.home() / ".qoder" / "skills"))
    parser.add_argument("--payload", default="")
    parser.add_argument("--out", default=str(Path.home() / ".qoder" / "skills-index.json"))
    args = parser.parse_args()

    categories = build_categories(Path(args.payload)) if args.payload else {}
    index = build_index(Path(args.skills), categories)

    if not index:
        print("no skills found - nothing written", file=sys.stderr)
        return 1

    out = Path(args.out)
    out.parent.mkdir(parents=True, exist_ok=True)
    out.write_text(json.dumps(index, indent=2, ensure_ascii=False), encoding="utf-8")

    per_category = {}
    for entry in index.values():
        per_category[entry["category"]] = per_category.get(entry["category"], 0) + 1
    summary = ", ".join(f"{cat}={count}" for cat, count in sorted(per_category.items()))
    print(f"index -> {out} ({len(index)} skills)")
    print(f"categories: {summary}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
