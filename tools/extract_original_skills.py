"""Extract the original MAHI-QODER skill assets, without running or installing them.

Existing identical files are verified in place. Differing files stop extraction
before writes. Category folders, source bytes, scripts, and references are retained.
"""
import argparse
from collections import Counter
import hashlib
import json
from pathlib import Path, PurePosixPath
import stat
import sys
import zipfile

PREFIX = "MAHI-QODER-v2/payload/home/"
MAX_FILES = 20000
MAX_FILE_BYTES = 8 * 1024 * 1024
MAX_TOTAL_BYTES = 256 * 1024 * 1024
RESERVED = {"con", "prn", "aux", "nul"}
RESERVED.update(f"{prefix}{n}" for prefix in ("com", "lpt") for n in range(1, 10))


def digest_file(file):
    with file.open("rb") as stream:
        return hashlib.file_digest(stream, "sha256").hexdigest()


def ensure_plain_path(file):
    # A junction anywhere in the destination ancestry can escape the target.
    for part in (file, *file.parents):
        try:
            info = part.lstat()
        except FileNotFoundError:
            continue
        if stat.S_ISLNK(info.st_mode) or getattr(info, "st_file_attributes", 0) & 0x400:
            raise ValueError(f"unsafe symlink/reparse point: {part}")
        if part != file and not stat.S_ISDIR(info.st_mode):
            raise ValueError(f"conflict: parent is not a directory: {part}")


def safe_relative(name):
    parts = name.split("/")
    if not parts or any(not p or p in (".", "..") for p in parts):
        raise ValueError(f"unsafe archive path: {name}")
    for part in parts:
        if (part.endswith((".", " ")) or part.split(".")[0].lower() in RESERVED
                or any(c in '<>:"\\|?*' or ord(c) < 32 for c in part)):
            raise ValueError(f"unsafe archive path: {name}")
    return PurePosixPath(*parts)


def extract(archive_path, output, manifest_path):
    output = output.absolute()
    manifest_path = manifest_path.absolute()
    ensure_plain_path(output)
    ensure_plain_path(manifest_path)
    if manifest_path.is_relative_to(output):
        raise ValueError("manifest must be outside the original corpus")
    archive_hash = digest_file(archive_path)
    entries, skills, seen = [], [], set()
    total = 0
    with zipfile.ZipFile(archive_path) as archive:
        for member in archive.infolist():
            if not member.filename.startswith(PREFIX) or member.is_dir():
                continue
            rel = safe_relative(member.filename[len(PREFIX):])
            if stat.S_ISLNK(member.external_attr >> 16):
                raise ValueError(f"unsafe symlink member: {rel}")
            key = str(rel).casefold()
            if key in seen:
                raise ValueError(f"duplicate archive path: {rel}")
            seen.add(key)
            total += member.file_size
            if (member.file_size > MAX_FILE_BYTES or total > MAX_TOTAL_BYTES
                    or len(seen) > MAX_FILES):
                raise ValueError("archive extraction limits exceeded")
            target = output.joinpath(*rel.parts)
            ensure_plain_path(target)
            data = archive.read(member)
            sha256 = hashlib.sha256(data).hexdigest()
            if target.exists() and (not target.is_file() or digest_file(target) != sha256):
                raise ValueError(f"conflict: changed existing file: {target}")
            entries.append((member, rel, target, sha256))
            if rel.name == "SKILL.md":
                if len(rel.parts) not in (2, 3):
                    raise ValueError(f"unexpected skill directory layout: {rel}")
                skills.append({"name": rel.parent.name,
                               "category": rel.parts[0] if len(rel.parts) == 3 else "core",
                               "path": rel.as_posix(), "sha256": sha256})
        if not skills:
            raise ValueError("no skills found in the archive payload")
        # Preflight file-versus-directory collisions before creating any output.
        for _, rel, _, _ in entries:
            for parent in rel.parents:
                if str(parent).casefold() in seen:
                    raise ValueError(f"conflict: archive file shadows directory: {parent}")
        written = 0
        for member, rel, target, sha256 in entries:
            if not target.exists():
                ensure_plain_path(target)
                target.parent.mkdir(parents=True, exist_ok=True)
                with target.open("xb") as stream:
                    stream.write(archive.read(member))
                written += 1
            if digest_file(target) != sha256:
                raise ValueError(f"verification failed: {rel}")
    categories = dict(sorted(Counter(s["category"] for s in skills).items()))
    report = {
        "schema_version": 1,
        "source_archive": archive_path.name,
        "source_sha256": archive_hash,
        "source_prefix": PREFIX,
        "skills_root": (output.relative_to(manifest_path.parent).as_posix()
                        if output.is_relative_to(manifest_path.parent) else str(output)),
        "selection": "Original archive corpus only; curated-skills is not included",
        "file_count": len(entries),
        "skill_count": len(skills),
        "total_bytes": total,
        "categories": categories,
        "verification": "Every listed destination SHA-256 matches the archive member",
        "activated": False,
        "execution": "No extracted script, installer, hook, or prompt was executed",
        "skills": sorted(skills, key=lambda item: item["path"]),
        "files": [{"path": rel.as_posix(), "bytes": member.file_size, "sha256": sha256}
                  for member, rel, _, sha256 in sorted(entries, key=lambda item: str(item[1]))],
    }
    manifest_path.parent.mkdir(parents=True, exist_ok=True)
    manifest_path.write_text(json.dumps(report, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    return {"skills": len(skills), "files": len(entries), "bytes": total,
            "written": written, "verified": len(entries), "categories": categories,
            "manifest": str(manifest_path), "activated": False}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--archive", type=Path, required=True)
    parser.add_argument("--output", type=Path, required=True)
    parser.add_argument("--manifest", type=Path, required=True)
    args = parser.parse_args()
    try:
        result = extract(args.archive, args.output, args.manifest)
    except (OSError, ValueError, RuntimeError, zipfile.BadZipFile) as error:
        print(f"Extraction failed: {error}", file=sys.stderr)
        return 1
    print(json.dumps(result, ensure_ascii=False, indent=2))
    return 0


if __name__ == "__main__":
    sys.exit(main())
