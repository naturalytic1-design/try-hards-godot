import bpy, math, os, sys
from mathutils import Vector, Matrix, Quaternion

SRC='/home/hatch/workspace/try-hards-slide-scrub-dec26/assets/characters/character-ual-standard.glb'
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=SRC)
arm=[o for o in bpy.data.objects if o.type=='ARMATURE'][0]
bpy.context.view_layer.objects.active=arm
bpy.ops.object.mode_set(mode='POSE')
for a in list(bpy.data.actions): bpy.data.actions.remove(a)
scene=bpy.context.scene; scene.render.fps=30

def upd(): bpy.context.view_layer.update()
def pb(n): return arm.pose.bones[n]
def reset():
    for b in arm.pose.bones:
        b.rotation_mode='QUATERNION'; b.rotation_quaternion=(1,0,0,0); b.location=(0,0,0); b.scale=(1,1,1)
    upd()
def aim(name,target):
    b=pb(name); upd()
    head=b.matrix.translation.copy(); tail=(b.matrix @ Vector((0,b.bone.length,0)))
    cur=(tail-head).normalized(); des=(Vector(target)-head).normalized()
    q=cur.rotation_difference(des)
    m=Matrix.Translation(head) @ q.to_matrix().to_4x4() @ Matrix.Translation(-head) @ b.matrix
    b.matrix=m; upd()
def rot_world(name,axis,deg,pivot=None):
    b=pb(name); upd(); p=pivot or b.matrix.translation.copy()
    q=Quaternion(Vector(axis),math.radians(deg))
    b.matrix=Matrix.Translation(p) @ q.to_matrix().to_4x4() @ Matrix.Translation(-p) @ b.matrix; upd()
def set_pelvis(pos,recline_deg,yaw_deg=0,roll_deg=0):
    b=pb('pelvis'); upd()
    rest=b.bone.matrix_local.copy()
    q=Quaternion((0,0,1),math.radians(yaw_deg)) @ Quaternion((1,0,0),math.radians(-recline_deg)) @ Quaternion((0,1,0),math.radians(roll_deg))
    # rest orientation with recline applied in world
    rot=q.to_matrix().to_4x4() @ rest.to_3x3().to_4x4()
    b.matrix=Matrix.Translation(Vector(pos)) @ rot; upd()
def spine(recline_extra,head_counter):
    for n,w in [('spine_01',0.4),('spine_02',0.35),('spine_03',0.25)]:
        rot_world(n,(1,0,0),-recline_extra*w)
    rot_world('neck_01',(1,0,0),head_counter*0.5)
    rot_world('Head',(1,0,0),head_counter*0.5)
def leg(side,knee,ankle,toe):
    aim('thigh_'+side,knee); aim('calf_'+side,ankle); aim('foot_'+side,toe)
    aim('ball_'+side,Vector(toe)+(Vector(toe)-Vector(ankle))*0.5)
def armchain(side,elbow,wrist,hand_dir):
    aim('upperarm_'+side,elbow); aim('lowerarm_'+side,wrist)
    aim('hand_'+side,Vector(wrist)+Vector(hand_dir))
def fingers(side,curl_deg):
    for f in ['index','middle','ring','pinky']:
        for i in [1,2,3]:
            n=f'{f}_0{i}_{side}'
            if n in arm.pose.bones: rot_world(n,(0,0,1) if side=='l' else (0,0,-1),0)  # placeholder no-op
    # curl around local X of each finger bone via matrix_basis
    for f in ['index','middle','ring','pinky','thumb']:
        for i in [1,2,3]:
            n=f'{f}_0{i}_{side}'
            if n in arm.pose.bones:
                b=pb(n); b.rotation_quaternion=Quaternion((1,0,0),math.radians(curl_deg)) @ b.rotation_quaternion
    upd()

# Pose dicts: pelvis(pos,recline,yaw,roll), spine(extra,head), legs L/R (knee,ankle,toe), arms L/R (elbow,wrist,handdir)
POSES={
'anticipation': dict(pelvis=((0,0.02,0.86),-10,6,0), spine=(-4,8),
  legL=((0.14,-0.38,0.52),(0.16,-0.62,0.10),(0.16,-0.78,0.03)),
  legR=((-0.12,0.34,0.55),(-0.14,0.62,0.28),(-0.14,0.72,0.10)),
  armL=((0.36,-0.12,1.00),(0.14,-0.44,1.02),(0,-0.12,0.0)),
  armR=((-0.36,0.10,1.02),(-0.16,-0.24,1.04),(0,-0.12,0.02))),
'drop': dict(pelvis=((0,0.05,0.060),8,-10,0), spine=(1,9),
  legL=((0.15,-0.47,0.15),(0.16,-0.84,0.08),(0.16,-0.95,0.19)),
  legR=((-0.27,-0.25,0.36),(-0.08,-0.45,0.10),(-0.04,-0.58,0.04)),
  armL=((0.29,-0.08,0.46),(0.05,-0.52,0.78),(0,-0.12,0.0)),
  armR=((-0.29,0.04,0.45),(-0.12,-0.28,0.80),(0,-0.12,0.02))),
'core': dict(pelvis=((0,0.06,0.058),10,-12,0), spine=(1,9),
  legL=((0.16,-0.48,0.13),(0.17,-0.88,0.07),(0.17,-0.99,0.19)),
  legR=((-0.29,-0.29,0.43),(-0.01,-0.63,0.08),(0.03,-0.75,0.05)),
  armL=((0.28,-0.03,0.46),(0.04,-0.50,0.78),(0,-0.12,0.0)),
  armR=((-0.28,0.07,0.45),(-0.11,-0.26,0.80),(0,-0.12,0.02))),
'sustain2': dict(pelvis=((0,0.07,0.055),11,-13,0), spine=(1,10),
  legL=((0.17,-0.49,0.12),(0.18,-0.89,0.06),(0.18,-1.00,0.18)),
  legR=((-0.30,-0.30,0.42),(0.00,-0.64,0.07),(0.04,-0.76,0.04)),
  armL=((0.29,-0.04,0.44),(0.05,-0.51,0.76),(0,-0.12,0.0)),
  armR=((-0.29,0.06,0.43),(-0.12,-0.27,0.78),(0,-0.12,0.02))),
'recover1': dict(pelvis=((0,-0.06,0.56),-8,-6,0), spine=(-3,8),
  legL=((0.16,-0.42,0.40),(0.17,-0.44,0.07),(0.17,-0.60,0.02)),
  legR=((-0.20,-0.18,0.34),(-0.16,0.14,0.14),(-0.16,0.27,0.03)),
  armL=((0.29,-0.14,0.74),(0.05,-0.54,1.00),(0,-0.12,0.0)),
  armR=((-0.29,-0.04,0.73),(-0.12,-0.30,1.02),(0,-0.12,0.02))),
'recover2': dict(pelvis=((0,0.02,0.68),-6,4,0), spine=(-2,7),
  legL=((0.15,-0.34,0.44),(0.16,-0.44,0.07),(0.16,-0.60,0.02)),
  legR=((-0.14,0.26,0.42),(-0.16,0.52,0.20),(-0.16,0.64,0.06)),
  armL=((0.36,-0.12,0.90),(0.14,-0.44,0.94),(0,-0.12,0.0)),
  armR=((-0.36,-0.02,0.94),(-0.16,-0.28,0.98),(0,-0.12,0.02))),
}
def apply_pose(p):
    reset()
    set_pelvis(*p['pelvis']); spine(*p['spine'])
    leg('l',*p['legL']); leg('r',*p['legR'])
    armchain('l',*p['armL']); armchain('r',*p['armR'])
    fingers('r',55); fingers('l',50)
    upd()
def measure_butt(label):
    upd(); dg=bpy.context.evaluated_depsgraph_get(); best=9; bp=None
    for o in bpy.data.objects:
        if o.type!='MESH': continue
        eo=o.evaluated_get(dg); me=eo.to_mesh()
        for v in me.vertices:
            w=eo.matrix_world @ v.co
            if 0.35>w.y>-0.02 and abs(w.x)<0.28 and 0.45>w.z>-0.2 and w.z<best:
                best=w.z; bp=tuple(round(c,3) for c in w)
        eo.to_mesh_clear()
    print('BUTT_MIN',label,round(best,4),bp)
def key_all(frame):
    for b in arm.pose.bones:
        b.keyframe_insert('rotation_quaternion',frame=frame)
    pb('pelvis').keyframe_insert('location',frame=frame)
    pb('root').keyframe_insert('location',frame=frame)
    pb('root').keyframe_insert('rotation_quaternion',frame=frame)

CLIPS={
 'Slide_Fresh':[(1,'anticipation'),(3,'drop'),(6,'core'),(12,'sustain2'),(19,'core')],
 'Slide_Sustain_Fresh':[(13,'core'),(19,'sustain2'),(25,'core')],
 'Slide_Recover_Fresh':[(15,'core'),(20,'recover1'),(25,'recover2'),(29,'anticipation')],
}
actions={}
for name,keys in CLIPS.items():
    act=bpy.data.actions.new(name); act.use_fake_user=True; actions[name]=act
    arm.animation_data_create(); arm.animation_data.action=act
    for fr,pn in keys:
        apply_pose(POSES[pn]); measure_butt(name+'/'+pn); key_all(fr)
    # bezier auto clamped
    for fc in act.fcurves if hasattr(act,'fcurves') else []:
        for kp in fc.keyframe_points: kp.interpolation='BEZIER'; kp.handle_left_type='AUTO_CLAMPED'; kp.handle_right_type='AUTO_CLAMPED'


# export one glb per clip (drop-in, same names)
EXPORTS={'Slide_Fresh':'fresh-slide.glb','Slide_Sustain_Fresh':'fresh-slide-sustain.glb','Slide_Recover_Fresh':'fresh-slide-recover.glb'}
only=sys.argv[sys.argv.index('--')+1] if '--' in sys.argv else None
for name,fn in EXPORTS.items():
    if only and name!=only: continue
    if only=='render': break
    for other in list(bpy.data.actions):
        if other.name!=name: bpy.data.actions.remove(other)
    arm.animation_data.action=bpy.data.actions[name]
    fr=[k for k,_ in CLIPS[name]]; scene.frame_start=min(fr); scene.frame_end=max(fr)
    bpy.ops.export_scene.gltf(filepath='/home/hatch/workspace/try-hards-slide-scrub-dec26/assets/characters/'+fn, export_format='GLB', export_animations=True, export_animation_mode='ACTIONS', export_apply=False)
    print('EXPORTED',fn)

# render contact sheet: side + 3/4 for core timeline frames
scene.render.engine='CYCLES'; scene.cycles.samples=6; scene.cycles.device='CPU'; scene.cycles.use_denoising=False
scene.render.resolution_x=480; scene.render.resolution_y=480; scene.render.resolution_percentage=100
world=bpy.data.worlds.new('W'); scene.world=world; world.use_nodes=True
world.node_tree.nodes['Background'].inputs[0].default_value=(0.55,0.58,0.62,1)
world.node_tree.nodes['Background'].inputs[1].default_value=1.0
# ground
bpy.ops.mesh.primitive_plane_add(size=8,location=(0,0,0))
g=bpy.context.object; m=bpy.data.materials.new('g'); m.diffuse_color=(0.25,0.26,0.28,1); g.data.materials.append(m)
sun=bpy.data.lights.new('s','SUN'); sun.energy=3
so=bpy.data.objects.new('s',sun); scene.collection.objects.link(so); so.rotation_euler=(math.radians(50),0,math.radians(30))
cam=bpy.data.cameras.new('c'); co=bpy.data.objects.new('c',cam); scene.collection.objects.link(co); scene.camera=co
def look(co,loc,target):
    co.location=loc; d=Vector(target)-Vector(loc); co.rotation_euler=d.to_track_quat('-Z','Y').to_euler()
os.makedirs('/tmp/slide-scrub/renders',exist_ok=True)
if only and only!='render': print('DONE'); sys.exit(0)
arm.animation_data.action=actions['Slide_Fresh']
for fr in [1,3,6,12,19]:
    scene.frame_set(fr)
    for view,loc in [('side',(3.2,0,0.7)),('tq',(2.4,-2.4,1.2)),('front',(0,-3.4,0.8))]:
        look(co,loc,(0,0,0.55)); scene.render.filepath=f'/tmp/slide-scrub/renders/f{fr}_{view}.png'
        bpy.ops.render.render(write_still=True)
# recover frames
arm.animation_data.action=actions['Slide_Recover_Fresh']
for fr in [15,20,25,29]:
    scene.frame_set(fr); look(co,(3.2,0,0.7),(0,0,0.5)); scene.render.filepath=f'/tmp/slide-scrub/renders/rec{fr}_side.png'
    bpy.ops.render.render(write_still=True)
bpy.ops.wm.save_as_mainfile(filepath='/tmp/slide-scrub/slide.blend')
print('DONE')

