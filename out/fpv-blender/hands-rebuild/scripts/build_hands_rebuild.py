"""HANDS REBUILD — Stream A (Blender), 100x fpv-feel-20261208-0105.
Builds an arms-only FPV viewmodel from scratch geometry (our own):
  - procedural gloved hands (separated fingers, knuckle ridges, camo glove)
    + sleeved forearms, on a dedicated arms-only rig (VM_Arms)
  - Mega AK (3dassets.dev, CC0) on its own rig (VM_Gun: gun_root + mag + charge)
    with gun Child Of right hand (tsitski) and mag Child Of left wrist
    (Haydn Cooper) — influence keyed per action.
  - 6 per-state poses, paired action naming:
      ak arms <pose>  (VM_Gun)  /  arms ak <pose>  (VM_Arms)
      poses: hip, tacsprint, slide, ads, inspect, reloadstage
  - FPV camera: 14.3mm (80 deg VFOV, matches Godot) at the eye.
    HAND_SCALE 1.9x: Warzone's own hands measure 1.6-2.1x real scale at
    80deg FOV (see report); real-scale hands cannot hit 0.12W while the
    near-vertical gun still fits the frame. A real-scale / 35mm variant
    is rendered separately for comparison (BUILD_VARIANT).
Run: blender-5.3 -b -P build_hands_rebuild.py -- [hip|all] [variant]
Outputs: ak-viewmodel-hands-rebuild.blend (+ -variant.blend) + measurements.
Blender 5.3 required: prior .blend files are zstd-compressed 5.x format,
Blender 4.2 cannot open them.
"""
import bpy, math, sys, os
from mathutils import Vector, Matrix, Quaternion

BL = os.path.dirname(os.path.dirname(os.path.abspath(__file__))) if "__file__" in dir() else "/home/hatch/workspace/try-hards-fpv-feel/out/fpv-blender/hands-rebuild"
BASE = "/home/hatch/workspace/try-hards-fpv-feel/out/fpv-blender/hands-rebuild"
GLB = "/home/hatch/workspace/try-hards-godot/references/gun-assets/3dassets-mega-wood-stock-rifle/model.glb"

argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
MODE = argv[0] if len(argv) > 0 else "hip"          # hip | all
VARIANT = argv[1] if len(argv) > 1 else "primary"   # primary | closecam

# ---------------- tunables ----------------
HAND_SCALE = 1.9 if VARIANT == "primary" else 1.0
LENS = 14.3 if VARIANT == "primary" else 35.0
EYE = Vector((0.10, 0.10, 1.58))
RES = (1280, 720)
L_UPPER, L_FORE = 0.27, 0.26
HAND_LEN = 0.10 * HAND_SCALE            # wrist -> knuckle line
PALM_W, PALM_T = 0.085 * HAND_SCALE, 0.030 * HAND_SCALE
FING_RAD = 0.011 * HAND_SCALE
# finger: (name, spread_index, length scale, radius scale)
FINGERS = [("Index", 0.95, 1.0), ("Middle", 1.0, 1.05), ("Ring", 0.95, 0.95), ("Pinky", 0.80, 0.85)]
SEG_LEN = [0.045, 0.032, 0.026]         # x HAND_SCALE
THUMB_LEN = [0.035, 0.028, 0.024]
# gun-local key points (from GLB probe: barrel -Y, top +Z, muzzle Y=-0.385)
MUZZLE_L = Vector((0, -0.385, 0.16))
RECEIVER_L = Vector((0, 0.0, 0.13))
GRIP_L = Vector((0, 0.12, 0.03))
GRIP_AXIS_L = Vector((0, 0.60, -0.80)).normalized()
FOREGRIP_L = Vector((0, -0.20, 0.13))
REARSIGHT_L = Vector((0, 0.12, 0.22))
GRIP_R, FORE_R, MAG_R = 0.022, 0.028, 0.030   # wrap radii

# ---------------- helpers ----------------
def mat_from_basis(x, y, z, loc):
    m = Matrix.Identity(4)
    m.col[0][:3] = x; m.col[1][:3] = y; m.col[2][:3] = z; m.col[3][:3] = loc
    return m

def basis_from_y_z(y, z_hint):
    y = y.normalized()
    x = y.cross(z_hint).normalized() if abs(y.dot(z_hint.normalized())) < 0.999 else Vector((1, 0, 0))
    # want X = Y x Z ; recompute cleanly:
    z = x.cross(y).normalized()
    x = y.cross(z).normalized()
    return x, y, z

def gun_matrix(muzzle_dir, top_hint, origin):
    m = muzzle_dir.normalized()
    t = top_hint - m * top_hint.dot(m)
    t.normalize()
    x = (-m).cross(t)          # local +X = (-m) x t  (Y=-m, Z=t, X=YxZ)
    y = -m
    return mat_from_basis(x, y, t, origin)

def capsule_between(p1, p2, r, name, mat=None):
    """Capsule = cylinder + 2 hemisphere spheres, joined into one object."""
    d = p2 - p1
    length = d.length
    q = d.to_track_quat('Z', 'Y')
    bpy.ops.mesh.primitive_cylinder_add(radius=r, depth=length, location=(p1 + p2) / 2,
        rotation=q.to_euler(), vertices=14)
    cyl = bpy.context.active_object
    bpy.ops.mesh.primitive_uv_sphere_add(radius=r, location=p1, segments=14, ring_count=10)
    s1 = bpy.context.active_object
    bpy.ops.mesh.primitive_uv_sphere_add(radius=r, location=p2, segments=14, ring_count=10)
    s2 = bpy.context.active_object
    bpy.ops.object.select_all(action='DESELECT')
    for o in (cyl, s1, s2):
        o.select_set(True)
    bpy.context.view_layer.objects.active = cyl
    bpy.ops.object.join()
    cyl.name = name
    return cyl

def sphere_at(p, r, name):
    bpy.ops.mesh.primitive_uv_sphere_add(radius=r, location=p, segments=16, ring_count=12)
    o = bpy.context.active_object
    o.name = name
    return o

def cone_between(p1, p2, r1, r2, name):
    d = p2 - p1
    bpy.ops.mesh.primitive_cone_add(radius1=r1, radius2=r2, depth=d.length,
        location=(p1 + p2) / 2, rotation=d.to_track_quat('Z', 'Y').to_euler(), vertices=20)
    o = bpy.context.active_object
    o.name = name
    return o

# ---------------- materials ----------------
def make_materials():
    mats = {}
    g = bpy.data.materials.new("GloveCamo"); g.use_nodes = True
    bsdf = g.node_tree.nodes["Principled BSDF"]
    bsdf.inputs["Base Color"].default_value = (0.10, 0.11, 0.06, 1.0)
    bsdf.inputs["Roughness"].default_value = 0.9
    nt = g.node_tree.nodes.new("ShaderNodeTexNoise"); nt.inputs["Scale"].default_value = 6.0
    nt.inputs["Detail"].default_value = 3.0; nt.inputs["Roughness"].default_value = 0.8
    ramp = g.node_tree.nodes.new("ShaderNodeValToRGB")
    ramp.color_ramp.elements[0].position = 0.25; ramp.color_ramp.elements[0].color = (0.08, 0.08, 0.06, 1)
    ramp.color_ramp.elements[1].position = 0.75; ramp.color_ramp.elements[1].color = (0.38, 0.33, 0.20, 1)
    mid = ramp.color_ramp.elements.new(0.5); mid.color = (0.20, 0.18, 0.11, 1)
    g.node_tree.links.new(nt.outputs["Fac"], ramp.inputs["Fac"])
    g.node_tree.links.new(ramp.outputs["Color"], bsdf.inputs["Base Color"])
    bump = g.node_tree.nodes.new("ShaderNodeBump"); bump.inputs["Strength"].default_value = 0.25
    bump.inputs["Distance"].default_value = 0.01
    g.node_tree.links.new(nt.outputs["Fac"], bump.inputs["Height"])
    g.node_tree.links.new(bump.outputs["Normal"], bsdf.inputs["Normal"])
    mats["glove"] = g
    s = bpy.data.materials.new("GloveSeam"); s.use_nodes = True
    b2 = s.node_tree.nodes["Principled BSDF"]
    b2.inputs["Base Color"].default_value = (0.16, 0.15, 0.10, 1.0)
    b2.inputs["Roughness"].default_value = 0.85
    mats["seam"] = s
    sl = bpy.data.materials.new("SleeveDark"); sl.use_nodes = True
    b3 = sl.node_tree.nodes["Principled BSDF"]
    b3.inputs["Base Color"].default_value = (0.045, 0.045, 0.05, 1.0)
    b3.inputs["Roughness"].default_value = 1.0
    mats["sleeve"] = sl
    return mats

# ---------------- scene setup ----------------
bpy.ops.wm.read_factory_settings(use_empty=True)
sc = bpy.context.scene
sc.render.engine = "CYCLES"; sc.cycles.samples = 8; sc.cycles.use_denoising = True
sc.cycles.max_bounces = 4; sc.cycles.diffuse_bounces = 2; sc.cycles.glossy_bounces = 2
sc.render.resolution_x, sc.render.resolution_y = RES
sc.render.fps = 24; sc.frame_start, sc.frame_end = 1, 24
sc.world = bpy.data.worlds.new("World")
sc.world.use_nodes = True
sc.world.node_tree.nodes["Background"].inputs[0].default_value = (0.02, 0.025, 0.035, 1.0)
sc.world.node_tree.nodes["Background"].inputs[1].default_value = 0.25
MATS = make_materials()

# lights: key sun from camera-left-top, fill from camera, rim from behind
sun = bpy.data.lights.new("KeySun", "SUN"); sun.energy = 2.0
so = bpy.data.objects.new("KeySun", sun); sc.collection.objects.link(so)
so.rotation_euler = (math.radians(50), 0, math.radians(-30))
area = bpy.data.lights.new("Fill", "AREA"); area.energy = 3.0; area.shape = "DISK"; area.size = 0.6
ao = bpy.data.objects.new("Fill", area); sc.collection.objects.link(ao)
ao.location = (0.10, 0.55, 1.75)
ao.rotation_euler = (Vector((0.10, -0.30, 1.35)) - ao.location).to_track_quat('-Z', 'Y').to_euler()
camkey = bpy.data.lights.new("CamKey", "AREA"); camkey.energy = 5.0; camkey.shape = "DISK"; camkey.size = 0.8
cko = bpy.data.objects.new("CamKey", camkey); sc.collection.objects.link(cko)
cko.location = (0.10, 0.45, 1.75)
cko.rotation_euler = (Vector((0.10, -0.30, 1.35)) - cko.location).to_track_quat('-Z', 'Y').to_euler()
low = bpy.data.lights.new("LowFill", "AREA"); low.energy = 4.0; low.shape = "DISK"; low.size = 0.5
lo = bpy.data.objects.new("LowFill", low); sc.collection.objects.link(lo)
lo.location = (0.10, -0.60, 1.00)
lo.rotation_euler = (Vector((0.10, -0.30, 1.35)) - lo.location).to_track_quat('-Z', 'Y').to_euler()
rim = bpy.data.lights.new("Rim", "AREA"); rim.energy = 40.0; rim.shape = "DISK"; rim.size = 0.5
ro = bpy.data.objects.new("Rim", rim); sc.collection.objects.link(ro)
ro.location = (-0.6, -0.9, 2.0)
ro.rotation_euler = (Vector((0.10, -0.30, 1.35)) - ro.location).to_track_quat('-Z', 'Y').to_euler()

# camera: fixed at eye, level, looking straight ahead (-Y)
cam_data = bpy.data.cameras.new("FPV_Cam"); cam_data.lens = LENS
cam = bpy.data.objects.new("FPV_Cam", cam_data); sc.collection.objects.link(cam)
cam.location = EYE
cam.rotation_euler = Vector((0, -1, 0)).to_track_quat('-Z', 'Y').to_euler()
sc.camera = cam

# ---------------- import Mega AK ----------------
bpy.ops.import_scene.gltf(filepath=GLB)
gun_root_empty = bpy.data.objects["wood-stock-rifle"]
gun_meshes = [o for o in bpy.data.objects if o.type == 'MESH' and o.name.startswith("wood-stock-rifle_")]
mag_meshes = [o for o in bpy.data.objects if o.type == 'MESH' and o.name.startswith("magazine/")]
charge_meshes = [o for o in bpy.data.objects if o.type == 'MESH' and o.name.startswith("charge")]
mag_empty = bpy.data.objects.get("magazine"); charge_empty = bpy.data.objects.get("charge")
print("[build] gun meshes:", len(gun_meshes), "mag:", len(mag_meshes), "charge:", len(charge_meshes), flush=True)

# ---------------- VM_Arms armature ----------------
# rest pose: arms forward (-Y), palms down, fingers forward. Right = -X.
SH_R = Vector((-0.20, 0.10, 1.30)); SH_L = Vector((0.20, 0.10, 1.30))
def rest_chain(shoulder, sgn):
    """returns dict of bone head/tail in rest pose. sgn=-1 right, +1 left."""
    sh = shoulder
    # rest bone lengths MUST match L_UPPER/L_FORE in pose_and_measure.py (IK):
    # upper 0.340, forearm 0.329 (offsets below give those lengths)
    el = sh + Vector((sgn * 0.05, -0.336, -0.02))
    wr = el + Vector((-sgn * 0.02, -0.328, -0.02))
    kn = wr + Vector((0, -HAND_LEN, 0))
    return {"shoulder": (sh, sh + Vector((sgn * 0.06, -0.02, 0))),
            "upper": (sh, el), "fore": (el, wr), "hand": (wr, kn),
            "shoulder_pt": sh, "elbow": el, "wrist": wr, "knuckle": kn}

arm_data = bpy.data.armatures.new("VM_Arms")
arm_obj = bpy.data.objects.new("VM_Arms", arm_data)
sc.collection.objects.link(arm_obj)
bpy.context.view_layer.objects.active = arm_obj
bpy.ops.object.mode_set(mode='EDIT')
R = rest_chain(SH_R, -1); L = rest_chain(SH_L, +1)
BONES = {}   # name -> (head, tail, parent)
def add_bone(nm, head, tail, parent=None):
    b = arm_data.edit_bones.new(nm)
    b.head, b.tail = head, tail
    if parent: b.parent = arm_data.edit_bones[parent]
    BONES[nm] = (head, tail, parent)
    return b
add_bone("root", Vector((0, 0.08, 1.42)), Vector((0, 0.08, 1.52)))
for side, C in (("R", R), ("L", L)):
    add_bone(f"shoulder.{side}", *C["shoulder"], "root")
    add_bone(f"upper_arm.{side}", *C["upper"], f"shoulder.{side}")
    add_bone(f"forearm.{side}", *C["fore"], f"upper_arm.{side}")
    add_bone(f"hand.{side}", *C["hand"], f"forearm.{side}")
    # finger bones: heads at knuckle line, spread along local X, tails -Y
    kn = C["knuckle"]
    for i, (fname, lscale, rscale) in enumerate(FINGERS):
        xoff = (0.030 - i * 0.020) * HAND_SCALE * (-1 if side == "R" else 1)
        # index is thumb-side: right hand thumb side = +X; left = -X
        xoff = (0.030 - i * 0.020) * HAND_SCALE * (1 if side == "R" else -1)
        base = kn + Vector((xoff, 0, 0.004))
        prev = f"hand.{side}"; pos = base
        for j, sl in enumerate(SEG_LEN):
            seglen = sl * HAND_SCALE * lscale
            nm = f"hand.{side}.{fname}{j+1}"
            add_bone(nm, pos, pos + Vector((0, -seglen, 0)), prev)
            prev = nm; pos = pos + Vector((0, -seglen, 0))
    # thumb: base toward wrist, thumb-side
    tb = C["wrist"] + Vector(((0.042 if side == "R" else -0.042) * HAND_SCALE, -0.025, -0.004))
    prev = f"hand.{side}"; pos = tb
    tdir = Vector(((0.45 if side == "R" else -0.45), -0.55, -0.25)).normalized()
    for j, tl in enumerate(THUMB_LEN):
        seglen = tl * HAND_SCALE
        nm = f"hand.{side}.Thumb{j+1}"
        add_bone(nm, pos, pos + tdir * seglen, prev)
        prev = nm; pos = pos + tdir * seglen
bpy.ops.object.mode_set(mode='OBJECT')
for pb in arm_obj.pose.bones:
    pb.rotation_mode = 'QUATERNION'

# ---------------- VM_Gun armature ----------------
gun_data = bpy.data.armatures.new("VM_Gun")
gun_arm = bpy.data.objects.new("VM_Gun", gun_data)
sc.collection.objects.link(gun_arm)
bpy.context.view_layer.objects.active = gun_arm
bpy.ops.object.mode_set(mode='EDIT')
gb = gun_data.edit_bones.new("gun_root"); gb.head = (0, 0, 0); gb.tail = (0, 0.15, 0)
mb = gun_data.edit_bones.new("magazine"); mb.head = (0, 0.004, 0.117); mb.tail = (0, 0.004, 0.267)
mb.parent = gun_data.edit_bones["gun_root"]
cb = gun_data.edit_bones.new("charge"); cb.head = (0, 0.133, 0.181); cb.tail = (0, 0.133, 0.331)
cb.parent = gun_data.edit_bones["gun_root"]
bpy.ops.object.mode_set(mode='OBJECT')
for pb in gun_arm.pose.bones:
    pb.rotation_mode = 'QUATERNION'

# parent gun meshes to gun_root bone (keep transform at rest = hip pose, set later);
# mag meshes to magazine bone; charge meshes to charge bone.
# NOTE: Python bone-parenting does NOT set matrix_parent_inverse (the UI does);
# without it every mesh gets the bone rest matrix applied. Set it explicitly.
def parent_to_bone(objs, arm, bone):
    bpy.context.view_layer.update()
    b = arm.data.bones[bone]
    # Bone-parent space origin is the bone TAIL (verified empirically):
    # parent matrix = T(tail-head) @ bone.matrix_local.
    bvec = b.tail_local - b.head_local
    parent_mat = Matrix.Translation(bvec) @ b.matrix_local
    for o in objs:
        o.parent = arm; o.parent_type = 'BONE'; o.parent_bone = bone
        # world = parent_mat @ inverse @ obj.matrix ; obj.matrix == world
        # at parenting time, so inverse = parent_mat^-1.
        o.matrix_parent_inverse = parent_mat.inverted()
parent_to_bone(gun_meshes, gun_arm, "gun_root")
parent_to_bone(mag_meshes, gun_arm, "magazine")
parent_to_bone(charge_meshes, gun_arm, "charge")
for e in (gun_root_empty, mag_empty, charge_empty):
    if e: bpy.data.objects.remove(e, do_unlink=True)

# ---------------- hand / forearm meshes (rest pose) ----------------
HAND_OBJS = {"R": [], "L": []}
def build_hand(side, C):
    sgn = -1 if side == "R" else 1
    wr, kn = C["wrist"], C["knuckle"]
    # palm: rounded box centred between wrist and knuckle line
    mid = (wr + kn) / 2
    bpy.ops.mesh.primitive_uv_sphere_add(radius=1.0, location=mid, segments=24, ring_count=16)
    palm = bpy.context.active_object; palm.name = f"palm.{side}"
    palm.scale = (PALM_W / 2, (HAND_LEN + 0.02) / 2, PALM_T / 2)
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    palm.data.materials.append(MATS["glove"])
    parent_to_bone([palm], arm_obj, f"hand.{side}")
    HAND_OBJS[side].append(palm)
    # fingers: capsules per segment + knuckle spheres, parented to segment bones
    for i, (fname, lscale, rscale) in enumerate(FINGERS):
        xoff = (0.030 - i * 0.020) * HAND_SCALE * (1 if side == "R" else -1)
        base = kn + Vector((xoff, 0, 0.004))
        pos = base
        r = FING_RAD * rscale
        for j, sl in enumerate(SEG_LEN):
            seglen = sl * HAND_SCALE * lscale
            p2 = pos + Vector((0, -seglen, 0))
            cap = capsule_between(pos, p2, r, f"{fname}{j+1}.{side}")
            cap.data.materials.append(MATS["glove"])
            parent_to_bone([cap], arm_obj, f"hand.{side}.{fname}{j+1}")
            HAND_OBJS[side].append(cap)
            if j == 0:
                ks = sphere_at(p2, r * 1.12, f"knuckle.{fname}{j+1}.{side}")
                ks.data.materials.append(MATS["seam"])
                parent_to_bone([ks], arm_obj, f"hand.{side}.{fname}{j+1}")
                HAND_OBJS[side].append(ks)
            pos = p2
    # thumb capsules
    tb = C["wrist"] + Vector(((0.042 if side == "R" else -0.042) * HAND_SCALE, -0.025, -0.004))
    tdir = Vector(((0.45 if side == "R" else -0.45), -0.55, -0.25)).normalized()
    pos = tb
    for j, tl in enumerate(THUMB_LEN):
        seglen = tl * HAND_SCALE
        p2 = pos + tdir * seglen
        cap = capsule_between(pos, p2, FING_RAD * 1.1, f"Thumb{j+1}.{side}")
        cap.data.materials.append(MATS["glove"])
        parent_to_bone([cap], arm_obj, f"hand.{side}.Thumb{j+1}")
        HAND_OBJS[side].append(cap)
        pos = p2
    # forearm: tapered sleeve cylinder elbow->wrist (+0.08 past elbow), cuff torus at wrist
    el = C["elbow"]
    p1 = el + (C["shoulder_pt"] - el).normalized() * 0.06
    fore = cone_between(p1, wr, 0.040, 0.034, f"forearm.{side}")
    fore.data.materials.append(MATS["sleeve"])
    parent_to_bone([fore], arm_obj, f"forearm.{side}")
    HAND_OBJS[side].append(fore)
    bpy.ops.mesh.primitive_torus_add(major_radius=0.040, minor_radius=0.009,
        location=wr + Vector((0, 0.01, 0)), rotation=(math.radians(90), 0, 0))
    cuff = bpy.context.active_object; cuff.name = f"cuff.{side}"
    cuff.data.materials.append(MATS["glove"])
    parent_to_bone([cuff], arm_obj, f"forearm.{side}")
    HAND_OBJS[side].append(cuff)

build_hand("R", R); build_hand("L", L)
print("[build] hand objects R/L:", len(HAND_OBJS["R"]), len(HAND_OBJS["L"]), flush=True)
bpy.context.view_layer.update()
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(BASE, "ak-viewmodel-hands-rebuild-REST.blend"))
print("[build] REST file saved (rig+meshes, no poses yet)", flush=True)
