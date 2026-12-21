#!/usr/bin/env python3
"""Mega low5k black retrofit asset prep (Patrick 2026-12-21: under-5k
bake-first, guns black like CoD, only accents change).

Takes a baked low5k GLB (single merged mesh, albedo/normal/rough
atlas) and writes the shipped variant:
  - albedo atlas desaturated + tone-mapped into CoD black range
    (detail/AO survive as luminance, walnut/polymer hue dies);
    saturated green sight-dot pixels keep their colour (accent).
  - atlases downscaled 2048 -> 1024 (mobile FPV budget); albedo and
    roughness re-encoded JPEG, normal stays PNG.
Geometry, UVs, materials and node transform are untouched, so the
measured FPV hardpoints in fpv_bs_rig.weapon_profile stay valid.

Usage: mega_low5k_black.py <src.glb> <dst.glb>
"""
import io
import json
import struct
import sys

from PIL import Image

MAX_PX = 1024


def blacken_albedo(img: Image.Image) -> Image.Image:
    img = img.convert("RGB")
    px = img.load()
    w, h = img.size
    for y in range(h):
        for x in range(w):
            r, g, b = px[x, y]
            # Accent: saturated green sight dot stays green.
            if g > 90 and g > r * 1.6 and g > b * 1.6:
                continue
            lum = (0.2126 * r + 0.7152 * g + 0.0722 * b) / 255.0
            # Black range with detail: floor 14, ceiling ~96.
            v = int(14 + (lum ** 0.85) * 82)
            px[x, y] = (v, v, min(255, int(v * 1.06)))  # faint cool tint
    return img


def process_image(name: str, data: bytes) -> tuple[bytes, str]:
    img = Image.open(io.BytesIO(data))
    if max(img.size) > MAX_PX:
        img = img.resize((MAX_PX, MAX_PX), Image.LANCZOS)
    buf = io.BytesIO()
    if "albedo" in name:
        blacken_albedo(img).save(buf, "JPEG", quality=88)
        return buf.getvalue(), "image/jpeg"
    if "rough" in name:
        img.convert("RGB").save(buf, "JPEG", quality=88)
        return buf.getvalue(), "image/jpeg"
    img.save(buf, "PNG", optimize=True)  # normal map: lossless
    return buf.getvalue(), "image/png"


def main() -> int:
    src, dst = sys.argv[1], sys.argv[2]
    raw = open(src, "rb").read()
    assert raw[:4] == b"glTF", "not a GLB"
    json_len = struct.unpack("<I", raw[12:16])[0]
    gltf = json.loads(raw[20:20 + json_len])
    bin_off = 20 + json_len
    bin_len = struct.unpack("<I", raw[bin_off:bin_off + 4])[0]
    bin_data = raw[bin_off + 8:bin_off + 8 + bin_len]

    # Rebuild the binary chunk: non-image bufferViews copied verbatim,
    # image bufferViews replaced with processed bytes. Views are
    # rewritten in order; accessors keep pointing at their view index.
    image_views = {}
    for img in gltf.get("images", []):
        bv = gltf["bufferViews"][img["bufferView"]]
        start = bv.get("byteOffset", 0)
        data = bin_data[start:start + bv["byteLength"]]
        new_data, mime = process_image(img.get("name", ""), data)
        image_views[img["bufferView"]] = new_data
        img["mimeType"] = mime

    out_bin = bytearray()
    for i, bv in enumerate(gltf["bufferViews"]):
        while len(out_bin) % 4:
            out_bin.append(0)
        if i in image_views:
            data = image_views[i]
        else:
            start = bv.get("byteOffset", 0)
            data = bin_data[start:start + bv["byteLength"]]
        bv["byteOffset"] = len(out_bin)
        bv["byteLength"] = len(data)
        out_bin += data
    gltf["buffers"][0]["byteLength"] = len(out_bin)

    json_bytes = json.dumps(gltf, separators=(",", ":")).encode()
    while len(json_bytes) % 4:
        json_bytes += b" "
    while len(out_bin) % 4:
        out_bin.append(0)
    total = 12 + 8 + len(json_bytes) + 8 + len(out_bin)
    with open(dst, "wb") as f:
        f.write(struct.pack("<III", 0x46546C67, 2, total))
        f.write(struct.pack("<II", len(json_bytes), 0x4E4F534A))
        f.write(json_bytes)
        f.write(struct.pack("<II", len(out_bin), 0x004E4942))
        f.write(out_bin)
    tris = 0
    for mesh in gltf["meshes"]:
        for prim in mesh["primitives"]:
            idx = prim.get("indices")
            tris += (gltf["accessors"][idx]["count"] // 3 if idx is not None
                     else gltf["accessors"][prim["attributes"]["POSITION"]]["count"] // 3)
    print(f"{dst}: {total // 1024} KB, {tris} tris")
    assert tris < 5000, "low5k budget blown"
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
