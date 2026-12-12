#!/usr/bin/env python3
"""Phase 4 FPV calibration dashboard.

Merges inspector + honest IK/mesh validation JSON into
out/fpv-repair/DASHBOARD.md. Separates automated PASS/FAIL from
UNVERIFIED/manual visual approval. Pure stdlib.
Usage: python3 tools/fpv_dashboard.py
"""
import json, os

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
D = os.path.join(ROOT, "out/fpv-repair")


def load(name):
    p = os.path.join(D, name)
    return json.load(open(p)) if os.path.exists(p) else None


def fmt_weights(w):
    return ("support=%.2f mag=%.2f Ltransit=%.2f grip=%.2f "
            "charge=%.2f Rtransit=%.2f" % (
                w["left_support"], w["left_magazine"], w["left_transit"],
                w["right_grip"], w["right_charge"], w["right_transit"]))


def fmt_mesh(m, keys):
    parts = []
    for key in keys:
        d = m.get("mesh", {}).get(key, {})
        if d.get("available"):
            parts.append("%s min=%.4f patch3=%d patch5=%d pen95=%.4f parity=%d/%d" % (
                key, d["min_m"], d["patch_3mm"], d["patch_5mm"],
                d.get("pen_p95_m", 0.0), d.get("parity_inside", 0),
                d.get("parity_checked", 0)))
        else:
            parts.append(key + " UNAVAILABLE")
    return "; ".join(parts)


def main():
    insp = load("inspector-report.json")
    val = load("ik-validation.json")
    lines = ["# FPV calibration dashboard — Phase 4", ""]
    if insp:
        w = insp["weapon"]
        lines += ["## Weapon asset (CAR-15, measured)",
                  "- Overall size m: %s" % [round(x, 3) for x in w["overall"]["size"]],
                  "- Grip centre: %s" % [round(x, 3) for x in w["regions"]["pistol_grip"]["centre"]],
                  "- Handguard centre: %s" % [round(x, 3) for x in w["regions"]["handguard"]["centre"]],
                  "- Mag removal dir: %s" % [round(x, 3) for x in w["magazine_removal_direction"]],
                  "- Hardpoints: %s" % json.dumps(w["derived_hardpoints_rig_space"]),
                  "",
                  "## Arms skeleton",
                  "- Bones: %d, L hand bones: %d, R hand bones: %d" % (
                      insp["arms"]["bone_count"],
                      len(insp["arms"]["hand_bones"]["L"]),
                      len(insp["arms"]["hand_bones"]["R"])), ""]
    if val:
        summary = val.get("summary", {})
        lines += ["## Root cause of old false positives", "",
                  val.get("root_cause", ""), "",
                  "## Automated summary", "",
                  "- PASS: %s" % summary.get("pass", "?"),
                  "- FAIL: %s" % summary.get("fail", "?"),
                  "- UNVERIFIED: %s" % summary.get("unverified", "?"), "",
                  "## Automated checks", ""]
        for c in val["checks"]:
            lines.append("- **%s** %s — %s" % (c["status"], c["name"], c["detail"]))
        lines += ["", "## Reload timeline measurements", ""]
        for m in val.get("timeline", []):
            lines.append(
                "- %s frac=%.3f weights[%s] palm_err Lmag=%.4f Rcharge=%.4f "
                "mag_off=%.4f charge_off_z=%.4f" % (
                    m["kind"], m["fraction"], fmt_weights(m["weights"]),
                    m["palm_error_left_magazine_m"],
                    m["palm_error_right_charge_m"], m["mag_offset_m"],
                    m["charge_offset"][2]))
        lines += ["", "## State mesh-contact measurements", ""]
        for name in ["idle", "walking", "running", "ads", "firing", "sprint"]:
            m = val["states"].get(name)
            if not m:
                continue
            lines.append("- %s weights[%s]" % (name, fmt_weights(m["weights"])))
            lines.append("  - %s" % fmt_mesh(m, [
                "L_palm->handguard", "L_point->handguard",
                "L_middle->handguard", "L_ring->handguard",
                "L_thumb->handguard", "R_palm->grip",
                "R_middle->grip", "R_ring->grip", "R_pink->grip",
                "R_thumb->grip", "R_point->trigger"]))
    lines += ["", "## Phase 4 evidence",
              "- Walk/run mesh contact sampled at 8 bob phases each (see checks).",
              "- Signed penetration: closest-triangle normal vs measured interior reference + ray-parity cross-check (see mesh_penetration_signed check).",
              "- Anatomy: wrist bend, finger-wrap coverage, right-thumb opposition measured; left-thumb opposition UNVERIFIED (no mesh patch).",
              "- Gun screen size before/after and barrel-line tradeoff: out/fpv-phase4/PHASE4-REPORT.md.",
              "- Hand poses authored in Blender: blender/fpv/car15-arms-hands.blend + author_hands.py -> resources/fpv_hand_poses.json + assets/viewmodel/fpv-arms-poses.glb.",
              "", "## Manual / visually unverified (Patrick's eye is the gate)",
              "- Silhouette naturalness / forearm entry angle in renders/video",
              "- Left sleeve cuff open tube at bottom edge",
              "- Left thumb opposition (no mesh patch within 5 mm)",
              "- ADS thumb naturalness",
              "- Warzone framing taste (gun bigger; barrel line 65 px off crosshair)",
              "", "## Diagnostic renders",
              "- out/fpv-phase4/before/ (Phase 3 after frames)",
              "- out/fpv-phase4/after/01..08 (hip, close-up, ADS, walk, "
              "sprint, firing, tactical reload, empty reload)",
              "- Preview video out/fpv-phase4-preview.mp4; "
              "no APK before Patrick approves it."]
    out = os.path.join(D, "DASHBOARD.md")
    open(out, "w").write("\n".join(lines) + "\n")
    print("wrote", out)


if __name__ == "__main__":
    main()
