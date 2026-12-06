#!/usr/bin/env python3
"""Simulate the reel driver's _yaw / _char.position / _cam_yaw state machine
at 20 fps using the exact SEGS table and the driver's own rules, to quantify
the yaw leak: _yaw_target is set by walk_box (face the ledge) and never
reset to BASE_YAW afterwards; later 'loco' segments without a yaw param
leave it there, so the character keeps the box-facing yaw until an OMNI
segment sets a new target -- and then slews 90-180 deg at 4.5 rad/s while
the camera chases at 2.5 rad/s.
Rules mirrored from b11_blended_reel.gd _seg_start/_drive/_process:
 - yaw slews toward target at <=4.5 rad/s (angle_difference, clamped)
 - cam_yaw slews toward (yaw-BASE_YAW) [or _cam_target under override]
   at <=2.5 rad/s
 - moves: slide +3.0 fwd over dur-0.3 (smoothstep, position only matters
   for walk_box dir); jump +fwd over dur-0.3; walk_box to BOX-0.9m;
   mantle +1.1 fwd over 1.0s.
 - _move_active=false at every _seg_start kills an unfinished move.
"""
import json, math, ast
from pathlib import Path

OUT = Path("/home/hatch/workspace/try-hards-godot/out/b11-blend-diagnosis")
segs = json.load(open(OUT / "schedule_sim.json"))
for s in segs:
    ps = s["params"].replace("false", "False").replace("true", "True").replace("PI", "3.141592653589793")
    s["params"] = eval(ps, {"__builtins__": {}}, {})
BASE_YAW = math.pi - 0.22
BOX = (2.5, 0.5, -2.5)
STEP = 0.05

def ang_diff(a, b):
    d = (b - a + math.pi) % (2 * math.pi) - math.pi
    return d

def fwd(yaw):
    return (-math.sin(yaw), -math.cos(yaw))  # x,z

yaw = BASE_YAW
yaw_target = BASE_YAW
yaw_active = False
cam_yaw = 0.0
cam_override = False
cam_target = 0.0
pos = [0.0, 0.0, 0.0]  # x,y,z
move = None  # (from_xyz, to_xyz, t, dur)

print(f"BASE_YAW = {BASE_YAW:.3f} rad ({math.degrees(BASE_YAW):.1f} deg)")
print("\nseg  label                            yaw@start  yaw@seg-end  yaw_target  cam_yaw@end  pos@end")
for s in segs:
    L = s["first_frame_sim"]
    mode, p = s["mode"], s["params"]
    # _seg_start
    move = None
    keep_side = mode == "jump" and float(p.get("dy", 0.0)) < 0.0 if isinstance(p, dict) else False
    if not keep_side:
        cam_override = False
    if mode in ("walk_box", "mantle"):
        dx, dz = BOX[0] - pos[0], BOX[2] - pos[2]
        az = math.atan2(dx, dz)
        cam_target = az - math.pi / 2 - math.atan2(1.9, 3.0)
        cam_override = True
    yaw_start = yaw
    if mode == "walk_box":
        dx, dz = BOX[0] - pos[0], BOX[2] - pos[2]
        dist = math.hypot(dx, dz)
        ux, uz = (dx / dist, dz / dist) if dist > 0.01 else (0.0, 1.0)
        tx, tz = BOX[0] - ux * 0.9, BOX[2] - uz * 0.9
        yaw_target = math.atan2(-ux, -uz)
        yaw_active = True
        move = ([pos[0], pos[1], pos[2]], [tx, 0.0, tz], 0.0, float(s["dur"]))
    elif mode == "mantle":
        fx, fz = fwd(yaw)
        move = ([pos[0], pos[1], pos[2]], [pos[0] + fx * 1.1, 1.0, pos[2] + fz * 1.1], 0.0, 1.0)
    elif mode == "jump":
        fx, fz = fwd(yaw)
        f = float(p.get("fwd", 0.0))
        move = ([pos[0], pos[1], pos[2]],
                [pos[0] + fx * f, pos[1] + float(p.get("dy", 0.0)), pos[2] + fz * f],
                0.0, float(s["dur"]) - 0.3)
    elif mode == "slide":
        fx, fz = fwd(yaw)
        move = ([pos[0], pos[1], pos[2]], [pos[0] + fx * 3.0, pos[1], pos[2] + fz * 3.0],
                0.0, float(s["dur"]) - 0.3)
    # per-frame loop
    n = s["frames_sim"]
    for j in range(n):
        # _drive yaw targets
        if mode == "loco" and "yaw" in p:
            yaw_target = BASE_YAW + float(p["yaw"]); yaw_active = True
        elif mode == "turn":
            yaw_target = BASE_YAW + float(p["yaw"]); yaw_active = True
        if yaw_active:
            d = ang_diff(yaw, yaw_target)
            yaw += max(-4.5 * STEP, min(4.5 * STEP, d))
        if cam_override:
            d = ang_diff(cam_yaw, cam_target)
            cam_yaw += max(-2.5 * STEP, min(2.5 * STEP, d))
        else:
            d = ang_diff(cam_yaw, yaw - BASE_YAW)
            cam_yaw += max(-2.5 * STEP, min(2.5 * STEP, d))
        if move is not None:
            fr, to, mt, dur = move
            mt += STEP
            ss = min(mt / max(dur, 0.05), 1.0)
            e = ss * ss * (3 - 2 * ss)
            pos = [fr[k] + (to[k] - fr[k]) * e for k in range(3)]
            move = (fr, to, mt, dur)
            if ss >= 1.0:
                move = None
    print(f"{s['idx']:3d}  {s['label'][:30]:30s} {math.degrees(yaw_start):7.1f}  "
          f"{math.degrees(yaw):7.1f}  {math.degrees(yaw_target):7.1f}  {math.degrees(cam_yaw):7.1f}  "
          f"({pos[0]:5.1f},{pos[2]:5.1f})")
print("\nNOTE: yaw_active stays True once set (walk_box seg19) and yaw_target is")
print("never reset to BASE_YAW by plain 'loco' segments -- the box-facing yaw")
print("persists until an OMNI segment supplies a yaw param.")
