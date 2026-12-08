#!/usr/bin/env python3
"""Stream D: convert Zombie Quarantine Streets GLBs for Godot 4.7.

Root cause: every file lists "KHR_mesh_quantization" in
extensionsRequired. Godot 4.7's GLTFDocument READS quantized
(normalized integer) accessors correctly, but it REJECTS any file
whose extensionsRequired names an extension it does not claim —
err 43 (ERR_PARSE_ERROR) on all 52 files (verified: stripping the
key alone makes the sandbag wall load with the correct AABB).

The data itself is plain normalized ints (positions in [-1,1] with
the real size carried by the node scale, e.g. sandbag wall 1.49x),
so no re-encoding is needed: drop ONLY extensionsRequired from the
JSON chunk (keep extensionsUsed as documentation) and re-pad the
chunk to 4-byte alignment. Source files in references/ are untouched;
the converted copies live in assets/props/zombie-quarantine-streets/.
"""
import json
import struct
import sys
from pathlib import Path

SRC = Path.home() / "workspace/try-hards-godot/references/free-buildings/zombie-quarantine-streets/models"
DST = Path.home() / "workspace/try-hards-godot/assets/props/zombie-quarantine-streets"
DST.mkdir(parents=True, exist_ok=True)

GLB_MAGIC = 0x46546C67
JSON_CHUNK = 0x4E4F534A


def convert(src: Path, dst: Path) -> bool:
    data = src.read_bytes()
    magic, ver, _length = struct.unpack("<III", data[:12])
    assert magic == GLB_MAGIC, f"{src}: not a GLB"
    clen, ctype = struct.unpack("<II", data[12:20])
    assert ctype == JSON_CHUNK, f"{src}: first chunk is not JSON"
    obj = json.loads(data[20:20 + clen])
    changed = "extensionsRequired" in obj
    obj.pop("extensionsRequired", None)
    jb = json.dumps(obj, separators=(",", ":")).encode()
    pad = (4 - len(jb) % 4) % 4
    jb += b" " * pad
    binchunk = data[20 + clen:]
    total = 12 + 8 + len(jb) + len(binchunk)
    out = struct.pack("<III", GLB_MAGIC, ver, total)
    out += struct.pack("<II", len(jb), JSON_CHUNK) + jb + binchunk
    dst.write_bytes(out)
    return changed


def main() -> int:
    n = changed_n = 0
    for src in sorted(SRC.glob("*.glb")):
        if "starter-scene" in src.name:
            continue  # whole placed scene, not a prop; not converted
        convert(src, DST / src.name)
        n += 1
    # sanity: every converted file still parses as GLB + has no Required
    for dst in sorted(DST.glob("*.glb")):
        d = dst.read_bytes()
        clen, = struct.unpack("<I", d[12:16])
        obj = json.loads(d[20:20 + clen])
        assert "extensionsRequired" not in obj, dst
        changed_n += 1
    print(f"converted {n} files -> {DST} (verified {changed_n})")
    return 0


if __name__ == "__main__":
    sys.exit(main())
