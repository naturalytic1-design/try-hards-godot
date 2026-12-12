#!/usr/bin/env python3
"""FPV calibration dashboard: merges inspector + IK validation JSON
into out/fpv-repair/DASHBOARD.md with PASS / FAIL / MANUAL sections.
Correction loop: run inspector -> validator -> capture -> dashboard,
compare check results vs previous run (stored in dashboard-prev.json),
adjust calibration constants in scripts/fpv_bs_rig.gd, rerun.
Pure stdlib. Usage: python3 tools/fpv_dashboard.py
"""
import json, os, shutil

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
D = os.path.join(ROOT, "out/fpv-repair")


def load(name):
    p = os.path.join(D, name)
    return json.load(open(p)) if os.path.exists(p) else None


def main():
    insp = load("inspector-report.json")
    val = load("ik-validation.json")
    prev = load("dashboard-prev.json")
    lines = ["# FPV calibration dashboard", ""]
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
        lines += ["## IK validation checks", ""]
        for c in val["checks"]:
            lines.append("- %s **%s** — %s" % (
                "PASS" if c["pass"] else "FAIL", c["name"], c["detail"]))
        lines += ["", "## Per-state measurements", ""]
        for name, m in val["states"].items():
            lines.append("- %s: palm R=%.4f L=%.4f m, blend=%.2f, charge=%.2f, "
                         "mag_off=%.3f, index->trigger=%.3f m, reach margin "
                         "L=%.3f R=%.3f m, elbow bend L=%.0f R=%.0f deg" % (
                             name, m["palm_error_r_m"], m["palm_error_l_m"],
                             m["left_blend"], m["left_charge_blend"],
                             m["mag_offset_m"], m["index_tip_to_trigger_m"],
                             m["reach_margin_l_m"], m["reach_margin_r_m"],
                             m["elbow_bend_deg_l"], m["elbow_bend_deg_r"]))
        if prev:
            old = {c["name"]: c["pass"] for c in prev.get("checks", [])}
            changed = [c["name"] for c in val["checks"]
                       if old.get(c["name"]) not in (None, c["pass"])]
            lines += ["", "## Correction-loop comparison vs previous run",
                      "- Checks changed state: %s" % (changed or "none")]
        shutil.copy(os.path.join(D, "ik-validation.json"),
                    os.path.join(D, "dashboard-prev.json"))
    lines += ["", "## Manual / visually unverified (Patrick's eye is the gate)",
              "- Naturalness of grip/finger wrap/wrist anatomy in renders",
              "- Left sleeve cuff flare at bottom edge (asset geometry)",
              "- ADS thumb beside optic",
              "- Framing taste (Warzone-style presentation)",
              "", "## Diagnostic renders",
              "- out/fpv-repair/after/01..08 (hip, close-up, ADS, walk, "
              "sprint, firing, tactical reload, empty reload)",
              "- out/fpv-repair/before/ (0809913 frames for comparison)"]
    out = os.path.join(D, "DASHBOARD.md")
    open(out, "w").write("\n".join(lines) + "\n")
    print("wrote", out)


if __name__ == "__main__":
    main()
