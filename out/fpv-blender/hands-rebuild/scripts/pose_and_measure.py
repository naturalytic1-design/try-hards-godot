"""Pose + measure + render for the hands rebuild (test harness).
Opens ak-viewmodel-hands-rebuild-REST.blend, poses ONE pose (or all),
measures hand/gun screen fractions by projecting 3D points through the
FPV camera, renders verification frames.
Usage: blender-5.3 -b -P pose_and_measure.py -- <pose|all> [primary|closecam]
Poses are defined by GRIP POINT + gun tilt (theta from vertical, yaw):
the gun reads near-vertical ON SCREEN while tilted forward in 3D, so the
grip (hands) sits close to the camera and the muzzle far, just above centre
— the Warzone hip geometry. Muzzle x = eye x keeps the projected barrel
line through the crosshair.
"""
import bpy, math, sys, os, json
from mathutils import Vector, Matrix, Quaternion
from bpy_extras.object_utils import world_to_camera_view

BASE = "/home/hatch/workspace/try-hards-fpv-feel/out/fpv-blender/hands-rebuild"
argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
POSE_ARG = argv[0] if len(argv) > 0 else "hip"
VARIANT = argv[1] if len(argv) > 1 else "primary"
HAND_SCALE = 1.9 if VARIANT == "primary" else 1.0
HAND_LEN = 0.10 * HAND_SCALE
PALM_T = 0.030 * HAND_SCALE
L_UPPER, L_FORE = 0.34, 0.33
EYE = Vector((0.10, 0.10, 1.58))
FINGERS = [("Index", 0.95), ("Middle", 1.0), ("Ring", 0.95), ("Pinky", 0.80)]
SEG_LEN = [0.045, 0.032, 0.026]
THUMB_LEN = [0.035, 0.028, 0.024]
GRIP_L = Vector((0, 0.12, 0.03))
GRIP_AXIS_L = Vector((0, 0.60, -0.80)).normalized()
FOREGRIP_L = Vector((0, -0.20, 0.13))
REARSIGHT_L = Vector((0, 0.12, 0.22))
MUZZLE_L = Vector((0, -0.385, 0.16))
RECEIVER_L = Vector((0, 0.0, 0.13))

bpy.ops.wm.open_mainfile(filepath=os.path.join(BASE, "ak-viewmodel-hands-rebuild-REST.blend"))
sc = bpy.context.scene
arm = bpy.data.objects["VM_Arms"]
gun_arm = bpy.data.objects["VM_Gun"]
cam = bpy.data.objects["FPV_Cam"]
SH = {"R": Vector((-0.20, 0.10, 1.30)), "L": Vector((0.20, 0.10, 1.30))}
POSE_MAT = {}

# ---------- posing helpers ----------
def mat3(x, y, z):
    m = Matrix.Identity(3)
    m.col[0] = x; m.col[1] = y; m.col[2] = z
    return m

def basis_y_z(y, z_hint):
    y = y.normalized()
    zh = z_hint.normalized()
    x = y.cross(zh)
    if x.length < 0.01:
        x = Vector((1, 0, 0))
    x.normalize()
    z = x.cross(y).normalized()
    x = y.cross(z).normalized()
    return mat3(x, y, z)

def set_bone(armobj, name, R3):
    pb = armobj.pose.bones[name]
    bone = pb.bone
    if bone.parent:
        parent_pose = POSE_MAT[bone.parent.name]
        rest_rel = bone.parent.matrix_local.inverted() @ bone.matrix_local
    else:
        parent_pose = Matrix.Identity(4)
        rest_rel = bone.matrix_local
    O_cur = parent_pose @ rest_rel
    O_des = O_cur.copy()
    for i in range(3):
        O_des.col[i][:3] = R3.col[i][:3]
    basis = O_cur.inverted() @ O_des
    pb.rotation_quaternion = basis.to_quaternion()
    POSE_MAT[name] = O_des

def ik2(S, W, L1, L2, pole):
    d = (W - S).length
    d = max(min(d, L1 + L2 - 1e-4), abs(L1 - L2) + 1e-4)
    n = (W - S).normalized()
    cos_a = (L1 * L1 + d * d - L2 * L2) / (2 * L1 * d)
    a = math.acos(max(-1.0, min(1.0, cos_a)))
    perp = pole - n * pole.dot(n)
    perp.normalize()
    e_dir = n * math.cos(a) + perp * math.sin(a)
    return S + e_dir * L1

def wrap_hand(side, C, A, S, r, F, up, wrap_sign=1.0):
    """Grip wrap. C=grip point, A=axis top->bottom, S=palm side, r=radius.
    Returns (wrist_target, hand_R3, {finger: [dirs]}, [thumb dirs])."""
    A = A.normalized()
    S_perp = (S - A * S.dot(A)).normalized()
    T_side = (A.cross(S_perp)).normalized() * wrap_sign
    D0 = -S_perp
    palm_dist = r + PALM_T / 2 + 0.002
    P = C + S_perp * palm_dist
    wrist_back = HAND_LEN - palm_dist - r - 0.005
    W = P - D0 * wrist_back
    hand_R3 = basis_y_z(D0, -S_perp)
    fing = {}
    for fname, lscale in FINGERS:
        dirs = []
        for phi in (180, 130, 80):
            ph = math.radians(phi)
            # phi decreases 180->90 as the finger wraps toward the palm,
            # so the travel tangent is +sin*S - cos*T (was sign-flipped:
            # fingers curled up away from the gun into a fist).
            d = math.sin(ph) * S_perp - math.cos(ph) * T_side
            dirs.append(d.normalized())
        fing[fname] = dirs
    # thumb: along the grip side, pointing forward-up
    tside = Vector((1, 0, 0)) * (1 if side == "R" else -1)
    T0 = (F * 0.65 + up * 0.35 + tside * 0.25).normalized()
    axis = (T0.cross(-S_perp)).normalized()
    T1 = Quaternion(axis, math.radians(30)) @ T0
    T2 = Quaternion(axis, math.radians(60)) @ T0
    return W, hand_R3, fing, [T0, T1, T2]

def pose_arm(side, wrist_target, hand_R3, fing, thumb_dirs, pole):
    S = SH[side]
    E = ik2(S, wrist_target, L_UPPER, L_FORE, pole)
    set_bone(arm, f"upper_arm.{side}", basis_y_z(E - S, pole))
    set_bone(arm, f"forearm.{side}", basis_y_z(wrist_target - E, pole))
    set_bone(arm, f"hand.{side}", hand_R3)
    for fname, dirs in fing.items():
        for j, d in enumerate(dirs):
            set_bone(arm, f"hand.{side}.{fname}{j+1}", basis_y_z(d, Vector((0, 0, 1))))
    for j, d in enumerate(thumb_dirs):
        set_bone(arm, f"hand.{side}.Thumb{j+1}", basis_y_z(d, Vector((0, 0, 1))))

def gun_matrix(muzzle_dir, top_hint, origin, roll_deg=0.0):
    m = muzzle_dir.normalized()
    t = top_hint - m * top_hint.dot(m)
    t.normalize()
    if roll_deg:
        t = (Quaternion(m, math.radians(roll_deg)) @ t).normalized()
    x = (-m).cross(t)
    y = -m
    m4 = Matrix.Identity(4)
    m4.col[0][:3] = x; m4.col[1][:3] = y; m4.col[2][:3] = t; m4.col[3][:3] = origin
    return m4

def dir_from_theta_yaw(theta_deg, yaw_deg):
    th, yw = math.radians(theta_deg), math.radians(yaw_deg)
    return Vector((math.sin(yw) * math.sin(th), -math.cos(yw) * math.sin(th), math.cos(th)))

# ---------- poses: grip point + tilt ----------
POSES = {
    # grip, theta(from vertical, toward forward), yaw, left_mode, note
    # grip z ~1.44: hand at ~18deg below view axis = ~0.72H (study target);
    # yaw puts the muzzle up-left / butt down-right so the near-vertical
    # gun still spans screen width; the barrel line converges on the
    # crosshair because the muzzle sits above the view ray.
    "hip":        dict(grip=Vector((0.10, -0.33, 1.46)), theta=76, yaw=5, roll=8, left="foregrip"),
    "tacsprint":  dict(grip=Vector((0.10, -0.34, 1.46)), theta=55, yaw=55, left="foregrip"),
    "slide":      dict(grip=Vector((0.10, -0.30, 1.38)), theta=72, yaw=6, left="foregrip"),
    "ads":        dict(sight=Vector((0.10, -0.55, 1.52)), theta=88, yaw=0, left="foregrip"),
    "inspect":    dict(grip=Vector((0.06, -0.26, 1.47)), theta=65, yaw=-6, left="foregrip"),
    "reloadstage":dict(grip=Vector((0.12, -0.30, 1.44)), theta=65, yaw=0,  left="mag",
                      mag_pos=Vector((0.30, -0.38, 1.50))),
}

def pose_gun_and_arms(pose_name):
    global POSE_MAT
    POSE_MAT = {}
    # seed: root + shoulders stay at rest pose
    for nm in ("root", "shoulder.R", "shoulder.L"):
        POSE_MAT[nm] = arm.pose.bones[nm].bone.matrix_local.copy()
    p = POSES[pose_name]
    m = dir_from_theta_yaw(p["theta"], p["yaw"])
    if "sight" in p:
        # ADS: place rear sight at the sight point
        R = gun_matrix(m, Vector((0, 0, 1)), Vector((0, 0, 0)), p.get("roll", 0))
        O = p["sight"] - (R.to_3x3() @ REARSIGHT_L)
        G = gun_matrix(m, Vector((0, 0, 1)), O, p.get("roll", 0))
    else:
        R0 = gun_matrix(m, Vector((0, 0, 1)), Vector((0, 0, 0)), p.get("roll", 0))
        O = p["grip"] - (R0.to_3x3() @ GRIP_L)
        G = gun_matrix(m, Vector((0, 0, 1)), O, p.get("roll", 0))
    R3 = G.to_3x3()
    # gun_root bone: direct placement (test harness; Child Of added in final build)
    gb = gun_arm.pose.bones["gun_root"]
    gb.location = G.translation
    gb.rotation_quaternion = R3.to_quaternion()
    bpy.context.view_layer.update()
    # world-space grip points
    grip_w = G.to_3x3() @ GRIP_L + G.translation
    grip_axis_w = R3 @ GRIP_AXIS_L
    fore_w = G.to_3x3() @ FOREGRIP_L + G.translation
    F = m  # muzzle dir ~ gun forward
    up = Vector((0, 0, 1))
    # right hand on pistol grip: palm behind grip + gun's right side
    Sw = R3 @ Vector((1, 0, 0))
    S_r = (-m * 0.8 + Sw * 0.45).normalized()
    W_r, H_r, fing_r, th_r = wrap_hand("R", grip_w, grip_axis_w, S_r, 0.022, F, up, wrap_sign=1.0)
    pose_arm("R", W_r, H_r, fing_r, th_r, Vector((-0.45, 0.55, -0.75)))
    # left hand
    if p["left"] == "foregrip":
        S_l = (Vector((0, 0, -1)) * 0.6 + (-Sw) * 0.6).normalized()
        W_l, H_l, fing_l, th_l = wrap_hand("L", fore_w, m, S_l, 0.028, F, up, wrap_sign=1.0)
        pose_arm("L", W_l, H_l, fing_l, th_l, Vector((0.45, 0.55, -0.75)))
    else:
        # mag hold: wrap around the staged mag (axis mostly vertical, tilted)
        A_mag = Vector((0.20, 0.15, -0.95)).normalized()
        S_m = Vector((0, 1, 0))  # palm toward camera (+Y)
        W_l, H_l, fing_l, th_l = wrap_hand("L", p["mag_pos"], A_mag, S_m, 0.030, F, up, wrap_sign=-1.0)
        pose_arm("L", W_l, H_l, fing_l, th_l, Vector((0.45, 0.55, -0.75)))
        # stage the mag bone at the mag position (direct, test harness)
        mb = gun_arm.pose.bones["magazine"]
        mb.location = Vector((0, 0.004, 0.117))
        # orient mag: mag local -Z (down the mag) along A_mag; local +Y along camera
        mb.rotation_quaternion = Quaternion(Vector((0, 1, 0)), math.radians(0))
    bpy.context.view_layer.update()
    return G

# ---------- measurement ----------
def project(p):
    v = world_to_camera_view(sc, cam, p)
    return v.x, 1.0 - v.y, v.z

def bbox_frac(objs):
    pts = []
    for o in objs:
        if o.hide_render: continue
        verts = o.data.vertices
        step = max(1, len(verts) // 400)
        for vi in range(0, len(verts), step):
            v = verts[vi]
            pts.append(o.matrix_world @ v.co)
    if not pts: return None
    pr = [project(p) for p in pts]
    pr = [q for q in pr if q[2] > 0]  # drop points behind the camera
    if not pr: return None
    xs = [min(max(q[0], -0.5), 1.5) for q in pr]
    ys = [min(max(q[1], -0.5), 1.5) for q in pr]
    x0, x1 = min(xs), max(xs); y0, y1 = min(ys), max(ys)
    return dict(x0=round(x0, 3), x1=round(x1, 3), y0=round(y0, 3), y1=round(y1, 3),
                w=round(x1 - x0, 3), h=round(y1 - y0, 3),
                cx=round((x0 + x1) / 2, 3), cy=round((y0 + y1) / 2, 3))

def measure(pose_name, G):
    R3 = G.to_3x3(); O = G.translation
    muzzle = O + R3 @ MUZZLE_L
    receiver = O + R3 @ RECEIVER_L
    mx, my, _ = project(muzzle); rx, ry, _ = project(receiver)
    # barrel line offset from screen centre, in px at 1280x720
    x1, y1, x2, y2 = mx * 1280, my * 720, rx * 1280, ry * 720
    cx, cy = 640, 360
    dx, dy = x2 - x1, y2 - y1
    L = math.hypot(dx, dy)
    off = abs(dy * cx - dx * cy + x2 * y1 - y2 * x1) / L if L > 0 else 999
    angle = math.degrees(math.atan2(-(y2 - y1), x2 - x1))  # from horizontal, screen space
    hand_r = [o for o in bpy.data.objects if o.name.endswith(".R") and o.type == 'MESH'
              and not o.name.startswith("forearm")]
    hand_l = [o for o in bpy.data.objects if o.name.endswith(".L") and o.type == 'MESH'
              and not o.name.startswith("forearm")]
    gun_objs = [o for o in bpy.data.objects if o.name.startswith("wood-stock-rifle_")]
    res = dict(pose=pose_name, variant=VARIANT,
               muzzle=dict(x=round(mx, 3), y=round(my, 3)),
               receiver=dict(x=round(rx, 3), y=round(ry, 3)),
               barrel_line_px=round(off, 1),
               gun_angle_deg=round(angle, 1),
               hand_R=bbox_frac(hand_r), hand_L=bbox_frac(hand_l),
               gun=bbox_frac(gun_objs))
    return res

def render(pose_name):
    sc.render.filepath = os.path.join(BASE, "frames", f"{pose_name}-{VARIANT}.png")
    bpy.ops.render.render(write_still=True)
    print("[render] wrote", sc.render.filepath, flush=True)

results = {}
poses = list(POSES) if POSE_ARG == "all" else [POSE_ARG]
for pn in poses:
    G = pose_gun_and_arms(pn)
    res = measure(pn, G)
    results[pn] = res
    print("[measure]", json.dumps(res), flush=True)
    render(pn)
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(BASE, f"ak-viewmodel-hands-rebuild-{pn}-{VARIANT}.blend"))
with open(os.path.join(BASE, "measurements-%s.json" % VARIANT), "w") as f:
    json.dump(results, f, indent=1)
print("[done]", flush=True)
