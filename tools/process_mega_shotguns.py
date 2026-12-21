#!/usr/bin/env python3
"""Process Mega Weapon Pack shotgun low5k GLBs for Try Hards.

Source: lowpoly-fpv-test/shotguns/<gun>/<gun>_low<tris>.glb (bake-first,
<5k tris, single merged mesh, walnut/polymer colours, 2048 bake atlas).
Output: assets/weapons/mega-<gun>.glb

What it does (Patrick 2026-12-21: black guns, under 5k, bake-first):
- Splits the one moving part out of the merged mesh by triangle-centroid
  region, as its own named node so the FPV rig's part clips can move it:
  pump forend ("pump", walnut ribbed grip forward of the receiver),
  box magazine ("magazine", low cluster forward of the trigger),
  bolt charging handle ("charge", right-side steel tab).
- Blackens the albedo atlas (desaturate + darken; saturated ember sight
  accents kept) so walnut reads black polymer like the rest of the pack.
- Downscales bake textures 2048 -> 1024 (2019-phone floor); albedo/rough
  re-encoded JPEG, normal stays PNG. ~8 MB source -> ~1 MB shipped.
- Adds the GunData marker-contract nodes (Muzzle/EjectPort/MagBone/
  Grip/Foregrip/Sight) at measured local positions.

Local space (measured): muzzle +Z, stock -Z, +Y up, metres after the
root node scale. Rig profile transform (fpv_bs_rig) yaws PI to muzzle -Z.
Usage: process_mega_shotguns.py [source_root] [out_dir]
"""
import io
import json
import os
import struct
import sys

import numpy as np
from PIL import Image

# gun id -> (source subdir, part name, markers in local metres)
GUNS = {
    "mega-pump-shotgun": ("pump-shotgun", "pump", {
        "Muzzle": (0.008, 0.155, 0.460), "EjectPort": (-0.030, 0.145, -0.100),
        "MagBone": (0.008, 0.100, -0.060), "Grip": (0.008, 0.050, -0.160),
        "Foregrip": (0.008, 0.095, 0.120), "Sight": (0.008, 0.186, -0.100)}),
    "mega-mag-shotgun": ("mag-shotgun", "magazine", {
        "Muzzle": (0.0, 0.164, 0.416), "EjectPort": (-0.028, 0.170, -0.080),
        "MagBone": (0.0, 0.060, -0.060), "Grip": (0.0, 0.050, -0.170),
        "Foregrip": (0.0, 0.132, 0.120), "Sight": (0.0, 0.203, -0.100)}),
    "mega-semi-shotgun": ("semi-shotgun", "charge", {
        "Muzzle": (0.0, 0.148, 0.480), "EjectPort": (-0.026, 0.150, -0.080),
        "MagBone": (0.0, 0.105, -0.060), "Grip": (0.0, 0.050, -0.175),
        "Foregrip": (0.0, 0.105, 0.180), "Sight": (0.0, 0.186, -0.100)}),
}


def part_of(gun_id, mat_name, centroid):
    """Moving-part name for a triangle, or None for the body."""
    x, y, z = centroid
    if gun_id == "mega-pump-shotgun":
        # Ribbed walnut forend only (stock/grip walnut stays on body).
        return "pump" if mat_name.startswith("walnut") and z > 0.0 else None
    if gun_id == "mega-mag-shotgun":
        if mat_name.startswith("steel") and x > 0.012 and 0.16 < y < 0.20 \
                and -0.10 < z < -0.04:
            return "charge"  # bolt charging handle tab
        # Box magazine: low cluster forward of the trigger guard.
        return "magazine" if y < 0.125 and z > -0.105 else None
    # semi: bolt charging handle tab (model's left side, as authored).
    return "charge" if x > 0.012 and 0.14 < y < 0.18 \
        and -0.11 < z < -0.05 else None


def blacken(img):
    a = np.asarray(img.convert("RGB")).astype(np.float32) / 255.0
    lum = (0.299 * a[..., 0] + 0.587 * a[..., 1] + 0.114 * a[..., 2])[..., None]
    sat = a.max(-1, keepdims=True) - a.min(-1, keepdims=True)
    # Black polymer/metal: luminance detail kept, colour mostly gone.
    dark = np.clip(lum * 0.62, 0, 1) * np.array([0.96, 0.98, 1.05])
    # Saturated ember accents (sight dots) survive; walnut brown does not.
    keep = np.clip((sat - 0.35) / 0.3, 0, 1)
    out = dark * (1 - keep) + a * 0.9 * keep
    return Image.fromarray((np.clip(out, 0, 1) * 255).astype(np.uint8))


def process_image(name, data):
    img = Image.open(io.BytesIO(data))
    if max(img.size) > 1024:
        img = img.resize((1024, 1024), Image.LANCZOS)
    buf = io.BytesIO()
    if name == "bake_albedo":
        blacken(img).save(buf, "JPEG", quality=88)
        return buf.getvalue(), "image/jpeg"
    if name == "bake_normal":
        img.convert("RGB").save(buf, "PNG", optimize=True)
        return buf.getvalue(), "image/png"
    img.convert("RGB").save(buf, "JPEG", quality=85)  # roughness atlas
    return buf.getvalue(), "image/jpeg"


def read_glb(path):
    d = open(path, "rb").read()
    ln = struct.unpack("<I", d[12:16])[0]
    g = json.loads(d[20:20 + ln])
    off = 20 + ln
    bln = struct.unpack("<I", d[off:off + 4])[0]
    return g, d[off + 8:off + 8 + bln]


def accessor(g, buf, i):
    a = g["accessors"][i]
    bv = g["bufferViews"][a["bufferView"]]
    dt = {5126: "f4", 5123: "u2", 5125: "u4", 5121: "u1"}[a["componentType"]]
    n = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4}[a["type"]]
    start = bv.get("byteOffset", 0) + a.get("byteOffset", 0)
    return np.frombuffer(buf, dtype=dt, count=a["count"] * n,
                         offset=start).reshape(-1, n)


def process(gun_id, src_path, out_path):
    subdir, part_name, markers = GUNS[gun_id]
    g, buf = read_glb(src_path)
    node = g["nodes"][0]
    scale = np.array(node.get("scale", [1, 1, 1]), dtype=float)
    trans = np.array(node.get("translation", [0, 0, 0]), dtype=float)

    # --- split primitives into body / moving part (shared attributes) ---
    body_prims, new_views, new_accessors = [], [], []
    part_prims = {}  # part name -> primitives, insertion ordered
    chunks = []  # (data, target) appended to the rebuilt binary buffer

    def add_chunk(data, target=None):
        view = {"buffer": 0, "byteOffset": 0, "byteLength": len(data)}
        if target:
            view["target"] = target
        chunks.append(bytearray(data))
        new_views.append(view)
        return len(new_views) - 1

    # Copy every original bufferView except images (replaced below);
    # remember old->new so attribute accessors can be remapped.
    image_views = {img["bufferView"] for img in g["images"]}
    view_map = {}
    for i, bv in enumerate(g["bufferViews"]):
        if i in image_views:
            continue
        start = bv.get("byteOffset", 0)
        view_map[i] = add_chunk(buf[start:start + bv["byteLength"]],
                                bv.get("target"))
    acc_map = {}
    for i, a in enumerate(g["accessors"]):
        if a["bufferView"] in image_views:
            continue
        na = dict(a)
        na["bufferView"] = view_map[a["bufferView"]]
        acc_map[i] = len(new_accessors)
        new_accessors.append(na)

    def index_accessor(indices):
        data = indices.astype("<u4").tobytes()
        view = add_chunk(data, 34963)
        new_accessors.append({
            "bufferView": view, "componentType": 5125,
            "count": int(indices.size), "type": "SCALAR",
            "min": [int(indices.min())], "max": [int(indices.max())]})
        return len(new_accessors) - 1

    tris_total = tris_part = 0
    for prim in g["meshes"][0]["primitives"]:
        pos = accessor(g, buf, prim["attributes"]["POSITION"]).astype(float)
        world = pos * scale + trans
        idx = accessor(g, buf, prim["indices"]).flatten().astype(np.int64)
        tris = idx.reshape(-1, 3)
        centroids = world[tris].mean(axis=1)
        mat_name = g["materials"][prim["material"]].get("name", "")
        labels = [part_of(gun_id, mat_name, c) for c in centroids]
        tris_total += len(tris)
        tris_part += sum(1 for v in labels if v)
        attrs = {k: acc_map[v] for k, v in prim["attributes"].items()}
        for label in [None] + sorted({v for v in labels if v}):
            sel = np.array([v == label for v in labels])
            if sel.any():
                out = body_prims if label is None \
                    else part_prims.setdefault(label, [])
                out.append({"attributes": attrs, "material": prim["material"],
                            "indices": index_accessor(tris[sel].flatten())})
    assert tris_part > 20, f"{gun_id}: moving part too small ({tris_part})"

    # --- textures: blacken + downscale, appended as new image views ---
    for img in g["images"]:
        bv = g["bufferViews"][img["bufferView"]]
        start = bv.get("byteOffset", 0)
        data, mime = process_image(img.get("name", ""),
                                   buf[start:start + bv["byteLength"]])
        img["bufferView"] = add_chunk(data)
        img["mimeType"] = mime

    # --- assemble nodes: root -> body / part / markers ---
    part_names = sorted(part_prims)
    g["meshes"] = [{"name": gun_id + "_body", "primitives": body_prims}] + [
        {"name": gun_id + "_" + n, "primitives": part_prims[n]}
        for n in part_names]
    nodes = [dict(node)]
    nodes[0].pop("mesh", None)
    nodes[0]["name"] = gun_id
    nodes[0]["children"] = list(range(1, 2 + len(part_names)))
    nodes.append({"name": "body", "mesh": 0})
    for i, n in enumerate(part_names):
        nodes.append({"name": n, "mesh": 1 + i})
    for name, pos in markers.items():
        # Markers live in root-local space: undo root scale/translation.
        local = (np.array(pos) - trans) / scale
        nodes[0]["children"].append(len(nodes))
        nodes.append({"name": name, "translation": [float(v) for v in local]})
    g["nodes"] = nodes
    g["scenes"] = [{"nodes": [0]}]
    g["accessors"] = new_accessors

    # --- rebuild binary buffer with 4-byte alignment ---
    binary = bytearray()
    for view, chunk in zip(new_views, chunks):
        while len(binary) % 4:
            binary.append(0)
        view["byteOffset"] = len(binary)
        binary += chunk
    g["bufferViews"] = new_views
    g["buffers"] = [{"byteLength": len(binary)}]

    js = json.dumps(g, separators=(",", ":")).encode()
    while len(js) % 4:
        js += b" "
    while len(binary) % 4:
        binary.append(0)
    out = struct.pack("<III", 0x46546C67, 2, 12 + 8 + len(js) + 8 + len(binary))
    out += struct.pack("<II", len(js), 0x4E4F534A) + js
    out += struct.pack("<II", len(binary), 0x004E4942) + bytes(binary)
    with open(out_path, "wb") as f:
        f.write(out)
    print(f"{gun_id}: {tris_total} tris (parts {sorted(part_prims)} {tris_part}), "
          f"{os.path.getsize(src_path)//1024} KB -> {len(out)//1024} KB")


def main():
    src_root = sys.argv[1] if len(sys.argv) > 1 else os.path.expanduser(
        "~/workspace/lowpoly-fpv-test/shotguns")
    out_dir = sys.argv[2] if len(sys.argv) > 2 else os.path.join(
        os.path.dirname(os.path.abspath(__file__)), "..", "assets", "weapons")
    os.makedirs(out_dir, exist_ok=True)
    for gun_id, (subdir, _part, _m) in GUNS.items():
        cands = [f for f in os.listdir(os.path.join(src_root, subdir))
                 if f.endswith(".glb")]
        assert len(cands) == 1, (gun_id, cands)
        process(gun_id, os.path.join(src_root, subdir, cands[0]),
                os.path.join(out_dir, gun_id + ".glb"))


if __name__ == "__main__":
    main()
