extends Node3D
## Anim probe scene (NOT part of the game): six rigs side by side at PvP
## distance (camera 15 m away), each driven by drive_remote() at a game
## speed/state, with a Label3D tag above each one. Captures 4 frames
## 0.4 s apart (a full stride cycle) and prints numeric gait proof:
## foot swing range + hips bob for the walk rig, hips height for the
## crouch / slide / dead rigs at each capture.
## Run: xvfb-run -a --server-args="-screen 0 1920x1080x24" \
##   godot --path . res://tools/anim_probe.tscn
## Frames land in res://out/anim-probe-1..4.png (1920x1080).
const RIG_PATH := "res://assets/characters/character-ual-standard.glb"
const EXTRA_PATH := "res://assets/characters/ual_library.tres"
const WEAPON_PATH := ""

var _rigs: Array = [] # [{anim, skel, hips, foot_l, foot_r, label}]
var _t := 0.0
var _captures: Array = [0.6, 1.0, 1.4, 1.8]
var _next_capture := 0
var _walk_swing_min := 999.0
var _walk_swing_max := -999.0
var _walk_hips_min := 999.0
var _walk_hips_max := -999.0
var _dead_fired := false

func _ready() -> void:
	_build_environment()
	var cam := Camera3D.new()
	cam.position = Vector3(0.0, 2.0, 15.0)
	cam.fov = 45.0
	add_child(cam)
	cam.look_at(Vector3(0.0, 1.0, 0.0))
	cam.current = true
	# Six rigs, profile to the camera (facing +X, stride along X).
	_add_rig(-7.5, "IDLE", 0.0, CharacterAnimation.RemoteState.IDLE)
	_add_rig(-4.5, "WALK 4.8", 4.8, CharacterAnimation.RemoteState.MOVE)
	_add_rig(-1.5, "TAC 7.0", 7.0, CharacterAnimation.RemoteState.MOVE)
	_add_rig(1.5, "CROUCH 2.5", 2.5, CharacterAnimation.RemoteState.CROUCH)
	_add_rig(4.5, "SLIDE", 6.6, CharacterAnimation.RemoteState.SLIDE)
	_add_rig(7.5, "DEAD", 0.0, CharacterAnimation.RemoteState.DEAD)

func _build_environment() -> void:
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.35, 0.55, 0.75)
	sky_mat.sky_horizon_color = Color(0.85, 0.75, 0.6)
	sky_mat.ground_bottom_color = Color(0.2, 0.18, 0.15)
	sky_mat.ground_horizon_color = Color(0.7, 0.65, 0.55)
	sky_mat.sun_angle_max = 30.0
	sky.sky_material = sky_mat
	e.sky = sky
	e.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.environment = e
	add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.9, 0.4, 0.0)
	sun.shadow_enabled = true
	add_child(sun)
	var floor_mesh := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(60.0, 60.0)
	floor_mesh.mesh = plane
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.62, 0.62, 0.58)
	floor_mesh.material_override = mat
	add_child(floor_mesh)

func _add_rig(x: float, label: String, speed: float, state: int) -> void:
	var rig_scene: PackedScene = ResourceLoader.load(RIG_PATH) as PackedScene
	var extra: AnimationLibrary = ResourceLoader.load(EXTRA_PATH) as AnimationLibrary
	# No weapon library on the UAL rig (BUILD 11) — pass null.
	var weapon: AnimationLibrary = null
	if WEAPON_PATH != "":
		weapon = ResourceLoader.load(WEAPON_PATH) as AnimationLibrary
	var anim := CharacterAnimation.new()
	anim.name = "Anim_" + label.replace(" ", "_").replace(".", "_")
	add_child(anim)
	anim.setup(rig_scene, extra, weapon)
	anim.position = Vector3(x, 0.0, 0.0)
	anim.rotation.y = PI / 2.0 # face +X: profile to the camera, stride along X
	var tag := Label3D.new()
	tag.text = label
	tag.position = Vector3(x, 2.6, 0.0)
	tag.font_size = 96
	tag.pixel_size = 0.005 # ~0.48 m tall, ~2 m wide: fits the 3 m rig spacing
	tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	tag.modulate = Color.WHITE
	tag.outline_size = 16
	tag.outline_modulate = Color.BLACK
	add_child(tag)
	var skel: Skeleton3D = anim.skeleton
	_rigs.append({
		"anim": anim, "skel": skel, "speed": speed, "state": state, "label": label,
		"hips": skel.find_bone("mixamorig_Hips"),
		"foot_l": skel.find_bone("mixamorig_LeftFoot"),
		"foot_r": skel.find_bone("mixamorig_RightFoot"),
	})

func _bone_world(rig: Dictionary, bone: int) -> Vector3:
	var skel: Skeleton3D = rig["skel"]
	return skel.global_transform * skel.get_bone_global_pose(bone).origin

func _process(delta: float) -> void:
	_t += delta
	# Drive every rig every frame (DEAD fires once the tree has settled).
	if _t > 0.2 and not _dead_fired:
		_dead_fired = true
	for rig in _rigs:
		var anim: CharacterAnimation = rig["anim"]
		anim.drive_remote(float(rig["speed"]), int(rig["state"]))
	# Numeric sampling on the walk rig (index 1): foot swing fore-aft
	# relative to the hips, and hips bob, over the capture window.
	if _t >= 0.5:
		var walk: Dictionary = _rigs[1]
		var hips: Vector3 = _bone_world(walk, int(walk["hips"]))
		var fl: Vector3 = _bone_world(walk, int(walk["foot_l"]))
		var fr: Vector3 = _bone_world(walk, int(walk["foot_r"]))
		_walk_swing_min = minf(_walk_swing_min, minf(fl.x - hips.x, fr.x - hips.x))
		_walk_swing_max = maxf(_walk_swing_max, maxf(fl.x - hips.x, fr.x - hips.x))
		_walk_hips_min = minf(_walk_hips_min, hips.y)
		_walk_hips_max = maxf(_walk_hips_max, hips.y)
	if _next_capture < _captures.size() and _t >= float(_captures[_next_capture]):
		_next_capture += 1
		var idx: int = _next_capture
		var img: Image = get_viewport().get_texture().get_image()
		var path := "res://out/anim-probe-%d.png" % idx
		img.save_png(path)
		print("[anim-probe] frame %d t=%.2f saved %s (%dx%d)" % [idx, _t, path, img.get_width(), img.get_height()])
		for i in [1, 3, 4, 5]:
			var rig: Dictionary = _rigs[i]
			var hy: float = _bone_world(rig, int(rig["hips"])).y
			print("[anim-probe]   t=%.2f %-10s hips_y=%.2f state=%s blend=%.2f rate=%.2f" % [_t, String(rig["label"]), hy, String(rig["anim"].current_tree_state()), rig["anim"].current_blend(), rig["anim"].current_step_rate()])
	if _next_capture >= _captures.size() and _t >= 2.0:
		print("[anim-probe] WALK 4.8 foot swing fore-aft range: %.2f m (min %.2f max %.2f), hips bob %.2f-%.2f m" % [_walk_swing_max - _walk_swing_min, _walk_swing_min, _walk_swing_max, _walk_hips_min, _walk_hips_max])
		print("[anim-probe] DONE")
		get_tree().quit()
