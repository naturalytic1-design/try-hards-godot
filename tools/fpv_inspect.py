#!/usr/bin/env python3
"""FPV asset inspector (Patrick Phase 1+2 combined system, 2026-12-12).

Reads actual geometry/skeleton data from the CAR-15 and DJMaesen arms
GLBs and emits a structured JSON report: weapon mesh bounds, grip /
handguard / magazine / sight / muzzle geometry, arms skeleton
hierarchy, bone parents, rest transforms, lengths, hand structure.

Pure stdlib (no pip deps) so it survives VM replacement.
Usage: python3 tools/fpv_inspect.py [out.json]
"""
import json, math, struct, sys, os

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")


def load_glb(path):
    data = open(path, "rb").read()
    ln = struct.unpack("<I", data[12:16])[0]
    gltf = json.loads(data[20:20 + ln])
    off = 20 + ln
    bln = struct.unpack("<I", data[off:off + 4])[0]
    return gltf, data[off + 8:off + 8 + bln]


def accessor(gltf, binbuf, i):
    a = gltf["accessors"][i]
    bv = gltf["bufferViews"][a["bufferView"]]
    start = bv.get("byteOffset", 0) + a.get("byteOffset", 0)
    ncomp = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT4": 16}[a["type"]]
    fmt = {5126: "f", 5123: "H", 5125: "I", 5121: "B"}[a["componentType"]]
    sz = struct.calcsize(fmt)
    stride = bv.get("byteStride", sz * ncomp)
    return [struct.unpack_from("<" + fmt * ncomp, binbuf, start + k * stride)
            for k in range(a["count"])]


def bounds(pts):
    mn = [min(p[i] for p in pts) for i in range(3)]
    mx = [max(p[i] for p in pts) for i in range(3)]
    return {"min": mn, "max": mx,
            "size": [mx[i] - mn[i] for i in range(3)],
            "centre": [(mn[i] + mx[i]) / 2 for i in range(3)],
            "centroid": [sum(p[i] for p in pts) / len(pts) for i in range(3)],
            "vertices": len(pts)}


def inspect_weapon(path):
    gltf, binbuf = load_glb(path)
    verts = []  # (x,y,z,node)
    meshes = {}
    for node in gltf["nodes"]:
        if "mesh" not in node:
            continue
        name = node.get("name", "?")
        pts = []
        for prim in gltf["meshes"][node["mesh"]]["primitives"]:
            for v in accessor(gltf, binbuf, prim["attributes"]["POSITION"]):
                pts.append(v)
                verts.append((v[0], v[1], v[2], name))
        if pts:
            meshes[name] = bounds(pts)
    def region(label, pred):
        pts = [(v[0], v[1], v[2]) for v in verts if pred(v)]
        return bounds(pts) if pts else None
    mag_top = region("mag_top", lambda v: v[3].startswith("PartMag") and v[1] > 0)
    mag_bot = region("mag_bottom", lambda v: v[3].startswith("PartMag") and v[1] < -0.06)
    remove_dir = None
    if mag_top and mag_bot:
        d = [mag_bot["centroid"][i] - mag_top["centroid"][i] for i in range(3)]
        n = math.sqrt(sum(x * x for x in d))
        remove_dir = [x / n for x in d]
    return {
        "path": os.path.relpath(path, ROOT),
        "node_transforms_identity": all(
            "translation" not in n and "rotation" not in n and "scale" not in n
            for n in gltf["nodes"] if "mesh" in n),
        "overall": bounds([(v[0], v[1], v[2]) for v in verts]),
        "meshes": meshes,
        "regions": {
            "pistol_grip": region("grip", lambda v: 0.0 <= v[2] <= 0.08 and v[1] < 0.03),
            "trigger_guard": region("tg", lambda v: -0.06 <= v[2] <= 0.0 and 0.0 <= v[1] <= 0.05),
            "trigger_blade": region("tb", lambda v: v[3].startswith("PartTrigger")),
            "magazine": region("mag", lambda v: v[3].startswith("PartMag")),
            "magazine_top": mag_top,
            "magazine_bottom": mag_bot,
            "handguard": region("hg", lambda v: v[3] == "PartReceiver_Object_10"),
            "front_sight": region("fs", lambda v: -0.37 <= v[2] <= -0.31 and v[1] > 0.12),
            "optic": region("op", lambda v: v[3] in ("PartReceiver_Object_3", "PartReceiver_Object_4")),
            "muzzle": region("mz", lambda v: v[2] < -0.46),
            "charging_handle": region("ch", lambda v: v[3].startswith("PartCharge")),
            "eject_side": region("ej", lambda v: v[0] > 0.018 and -0.14 <= v[2] <= 0.0 and 0.04 <= v[1] <= 0.14),
            "stock": region("st", lambda v: v[2] > 0.10),
        },
        "magazine_removal_direction": remove_dir,
        "derived_hardpoints_rig_space": {
            "HP_gun_grip_contact": [0.0, -0.010, 0.034],
            "HP_Hand_Left_IK_support_contact": [0.0, 0.028, -0.260],
            "HP_tip_muzzle_bore": [0.0, 0.098, -0.505],
            "HP_mag_centre": [-0.006, -0.025, -0.084],
            "HP_sight_optic_axis": [0.0, 0.175, -0.076],
            "HP_sight_front_post_top": [0.0, 0.162, -0.333],
            "HP_eject": [0.028, 0.095, -0.075],
            "HP_trigger": [0.0, 0.048, -0.032],
            "HP_charge_rear": [0.0, 0.125, 0.048],
        },
    }


def mat4_mul(a, b):
    return [sum(a[r * 4 + k] * b[k * 4 + c] for k in range(4))
            for r in range(4) for c in range(4)]


def node_matrix(node):
    # glTF node TRS -> column-major 4x4 (as stored in accessor MAT4).
    if "matrix" in node:
        return list(node["matrix"])
    t = node.get("translation", [0, 0, 0])
    r = node.get("rotation", [0, 0, 0, 1])  # xyzw
    s = node.get("scale", [1, 1, 1])
    x, y, z, w = r
    rot = [
        1 - 2 * (y * y + z * z), 2 * (x * y + z * w), 2 * (x * z - y * w),
        2 * (x * y - z * w), 1 - 2 * (x * x + z * z), 2 * (y * z + x * w),
        2 * (x * z + y * w), 2 * (y * z - x * w), 1 - 2 * (x * x + y * y),
    ]  # row-major 3x3
    m = [0.0] * 16
    for row in range(3):
        for col in range(3):
            m[col * 4 + row] = rot[row * 3 + col] * s[col]
    m[12], m[13], m[14], m[15] = t[0], t[1], t[2], 1.0
    return m


def inspect_arms(path):
    gltf, binbuf = load_glb(path)
    nodes = gltf["nodes"]
    parent = {}
    for i, n in enumerate(nodes):
        for c in n.get("children", []):
            parent[c] = i
    # World matrices by walking parents (column-major compose).
    world = {}

    def world_mat(i):
        if i in world:
            return world[i]
        local = node_matrix(nodes[i])
        if i in parent:
            # column-major: world = parent_world * local; convert via
            # row-major multiply on transposed storage.
            pw = world_mat(parent[i])
            # transpose both, multiply row-major, transpose back
            def tr(m):
                return [m[c * 4 + r] for r in range(4) for c in range(4)]
            world[i] = tr(mat4_mul(tr(pw), tr(local)))
        else:
            world[i] = local
        return world[i]

    skins = gltf.get("skins", [])
    joints = skins[0]["joints"] if skins else []
    bones = []
    for j in joints:
        m = world_mat(j)
        pos = [m[12], m[13], m[14]]
        p = parent.get(j)
        bones.append({
            "index": j,
            "name": nodes[j].get("name", "?"),
            "parent": nodes[p].get("name", "?") if p is not None else None,
            "rest_translation_local": nodes[j].get("translation"),
            "rest_rotation_local_xyzw": nodes[j].get("rotation"),
            "rest_world_position_raw": pos,
        })
    by_name = {b["name"]: b for b in bones}
    lengths = {}
    for b in bones:
        if b["parent"] in by_name:
            a = by_name[b["parent"]]["rest_world_position_raw"]
            c = b["rest_world_position_raw"]
            lengths[b["name"]] = math.dist(a, c)
    hands = {}
    for side in ("L", "R"):
        hands[side] = [b["name"] for b in bones
                       if b["name"].startswith(side + "_")]
    return {
        "path": os.path.relpath(path, ROOT),
        "bone_count": len(bones),
        "bones": bones,
        "bone_lengths_raw_units": lengths,
        "hand_bones": hands,
        "note": "Raw GLB units are centimetres; rig scales 0.0085 to metres at 0.85x.",
    }


def main():
    out = sys.argv[1] if len(sys.argv) > 1 else os.path.join(
        ROOT, "out/fpv-repair/inspector-report.json")
    os.makedirs(os.path.dirname(out), exist_ok=True)
    report = {
        "tool": "tools/fpv_inspect.py (pure stdlib)",
        "weapon": inspect_weapon(os.path.join(ROOT, "assets/weapons/car15-fpv.glb")),
        "arms": inspect_arms(os.path.join(ROOT, "assets/viewmodel/first-person-arms.glb")),
    }
    with open(out, "w") as f:
        json.dump(report, f, indent=1)
    w = report["weapon"]
    print("weapon overall size", [round(x, 3) for x in w["overall"]["size"]],
          "meshes", len(w["meshes"]),
          "mag_remove_dir", [round(x, 3) for x in w["magazine_removal_direction"]])
    print("arms bones", report["arms"]["bone_count"],
          "L hand bones", len(report["arms"]["hand_bones"]["L"]))
    print("wrote", out)


if __name__ == "__main__":
    main()
