"""Source-only MCP import and integrity checks; never executes imported files."""
import hashlib
import json
from pathlib import Path, PurePosixPath

from extract_original_skills import ensure_plain_path

EXCLUDED = {"node_modules", ".git", ".venv", "venv", "__pycache__", ".gradle",
            "test", "tests", "test_data", "fixtures", "samples", "build", "dist"}
EXTENSIONS = {".py", ".pyi", ".ts", ".js", ".mjs", ".cjs", ".json", ".toml",
              ".lock", ".md", ".txt", ".xml", ".gradle", ".properties", ".manifest",
              ".java", ".yml", ".yaml", ".typed"}
MAX_FILES = 3000
MAX_BYTES = 64 * 1024 * 1024


def contained(root, relative):
    text = str(relative).replace("\\", "/")
    path = PurePosixPath(text)
    if path.is_absolute() or ":" in text or any(p in ("..", "") for p in text.split("/")):
        raise ValueError(f"Unsafe relative path: {relative}")
    target = root.absolute().joinpath(*path.parts)
    ensure_plain_path(target)
    if not target.resolve().is_relative_to(root.resolve()):
        raise ValueError(f"Path outside root: {relative}")
    return target


def include_file(relative):
    if any(p.lower() in EXCLUDED or p.startswith(".") for p in relative.parts):
        return False
    if relative.name.lower().startswith(("license", "notice", "copying")):
        return True
    return relative.suffix.lower() in EXTENSIONS


def sha256(path):
    with path.open("rb") as stream:
        return hashlib.file_digest(stream, "sha256").hexdigest()


def copy_verified(source, destination):
    ensure_plain_path(source)
    ensure_plain_path(destination)
    expected = sha256(source)
    if destination.exists():
        if not destination.is_file() or sha256(destination) != expected:
            raise ValueError(f"Source conflict: {destination}")
        return False
    destination.parent.mkdir(parents=True, exist_ok=True)
    with source.open("rb") as src, destination.open("xb") as dst:
        while chunk := src.read(1024 * 1024):
            dst.write(chunk)
    if sha256(destination) != expected:
        raise ValueError(f"Copy integrity failure: {destination}")
    return True


def bundle(source_root, pack_root, catalog):
    planned = {}
    for name, server in catalog["servers"].items():
        origin = contained(source_root, server["source"])
        for include in server["include"]:
            item = contained(origin, include)
            if not item.exists():
                raise ValueError(f"Missing required source: {item}")
            files = item.rglob("*") if item.is_dir() else [item]
            for file in files:
                relative = file.relative_to(origin)
                if not include_file(relative):
                    continue
                ensure_plain_path(file)
                if file.is_file():
                    dest_rel = (PurePosixPath(server["root"]) / relative.as_posix()).as_posix()
                    planned[dest_rel] = (file, name)
    for shared in catalog.get("shared_sources", []):
        planned[shared["destination"]] = (contained(source_root, shared["source"]), "shared")
    if not planned or len(planned) > MAX_FILES:
        raise ValueError("Source file count outside supported bounds")
    total = sum(file.stat().st_size for file, _ in planned.values())
    if total > MAX_BYTES:
        raise ValueError("Source bundle exceeds size limit")
    records = []
    # A conflicting file must stop the whole import before the first write.
    for relative, (source, owner) in sorted(planned.items()):
        target = contained(pack_root, relative)
        expected = sha256(source)
        if target.exists() and (not target.is_file() or sha256(target) != expected):
            raise ValueError(f"Source conflict: {target}")
        records.append({"path": relative, "source": source.relative_to(source_root).as_posix(),
                        "server": owner, "sha256": expected, "bytes": source.stat().st_size})
    written = sum(copy_verified(planned[r["path"]][0], contained(pack_root, r["path"])) for r in records)
    manifest = {"version": 1, "files": records, "source_bytes": total,
                "servers": list(catalog["servers"]),
                "note": "Original selected source files only; dependencies, build outputs and credentials are excluded"}
    pack_root.mkdir(parents=True, exist_ok=True)
    manifest_path = pack_root / "source-manifest.json"
    ensure_plain_path(manifest_path)
    manifest_path.write_text(json.dumps(manifest, indent=2) + "\n", encoding="utf-8")
    return {"servers": len(catalog["servers"]), "files": len(records), "written": written,
            "bytes": total, "manifest": str(manifest_path)}


def verify(pack_root):
    errors = []
    try:
        manifest = json.loads((pack_root / "source-manifest.json").read_text(encoding="utf-8"))
        entries = manifest["files"]
        if not isinstance(entries, list) or not entries or len(entries) > MAX_FILES:
            raise ValueError("Invalid manifest file list")
        for entry in entries:
            file = contained(pack_root, entry["path"])
            if not file.is_file() or sha256(file) != entry["sha256"]:
                errors.append(entry["path"])
    except (OSError, ValueError, KeyError, TypeError) as error:
        return {"ok": False, "errors": [str(error)], "verified": 0}
    return {"ok": not errors, "errors": errors, "verified": len(entries) - len(errors)}
