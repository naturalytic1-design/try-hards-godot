## TryHardsBukkbeekRig — bukkbeek FPS arms viewmodel (branch
## bukkbeek-arms, Patrick's order 2026-12-12).
##
## Asset: assets/viewmodel/bukkbeek-fps-arms.glb, copied verbatim
## from bukkbeek's GodotFPS-Template
## (resources/player/fps_demo_arms.glb). Licence: MIT,
## Copyright (c) 2026 bukkbeek — full notice in CREDITS.md.
## The README credits "3D assets + FPS arms animations by
## bukkbeek"; Mesh2Motion (undead) and Pixabay (SFX) assets are
## NOT copied. No reselling the assets standalone (README);
## in-game use is what this is.
##
## The GLB is one rig carrying EVERY weapon as a separate mesh
## node under the hand bones (assualt, pistol, smg, lmg, knife,
## ... plus a matching *_ammo mag node under Holder_R/L), 33
## bones, 27 baked clips (fire + reload per weapon; the author's
## "assualt" spelling is kept verbatim). Hands + gun are
## animated together by the clips, so this rig replaces the
## DJMaesen-arms BS rig (scripts/fpv_bs_rig.gd, dormant on this
## branch) as the viewmodel: exactly one weapon + its ammo mag
## are visible at a time, the rest are hidden at build.
##
## There is NO idle/walk/run/draw/inspect clip in the file.
## Idle = the fire clip held at frame 0 (the authored ready
## pose every fire/reload clip starts and ends on — verified by
## render, tools/bukkbeek_capture.gd). Walk/run = that pose
## plus the viewmodel's procedural stride bob on GunRoot.
## Draw = the viewmodel's procedural draw arc. Inspect has no
## clip, so clip_length("inspect") returns 0 and combat refuses
## the inspect instead of faking it.
##
## Placement is AS AUTHORED in bukkbeek's template: identity
## rotation, hip/ADS offsets per weapon from his
## StandardAimPosition/FocusedAimPosition markers
## (weapons/*.tscn). The rig node itself sits under GunRoot, so
## set_ads_blend() converts the authored camera-space pose into
## a GunRoot-local offset (authored minus the pose-table base
## pose); bob/kick/dip/sway on GunRoot still compose on top.
class_name TryHardsBukkbeekRig
extends Node3D

const ARMS_PATH := "res://assets/viewmodel/bukkbeek-fps-arms.glb"
## Palette texture: bukkbeek's 4x4 fps_demo_texture.png (the
## GLB's UVs pick palette cells; his template applies it via an
## external material whose texture path is broken in the repo).
## Shipped here nearest-upscaled to 256x256 so the viewmodel
## FOV shader's linear sampling stays inside each palette cell.
const PALETTE_PATH := "res://assets/viewmodel/bukkbeek-fps-palette.png"

## Per-GunData-viewmodel profile: which bukkbeek weapon mesh +
## ammo mag show, which clips fire/reload play, the authored
## hip/ADS camera-space offsets, and the authored muzzle marker
## (MuzzleFlashPosition in his weapon scenes, rig space).
## CAR-15 slot (MP5 GunData) = his assault rifle, per Patrick's
## order to wire the assault clips first. AK = assault burst
## (the bigger rifle), Glock/1911 = pistol.
const PROFILES := {
	"car15": {
		"gun": "assualt", "ammo": "assualt_ammo",
		"fire": "assualt_fire", "reload": "assualt_reload",
		"hip": Vector3(0.25, -0.05, 0.05),
		"ads": Vector3(0.0, -0.06, 0.28),
		"muzzle": Vector3(0.0, -0.118741, -1.162140),
	},
	"mega_ak": {
		"gun": "assualt_burst", "ammo": "assualt_burst_ammo",
		"fire": "assualt_burst_fire", "reload": "assualt_burst_reload",
		"hip": Vector3(0.25, -0.025, 0.15),
		"ads": Vector3(0.0, -0.05, 0.42),
		"muzzle": Vector3(0.0, -0.066041, -1.101827),
	},
	"madson_d9": {
		"gun": "pistol", "ammo": "pistol_ammo",
		"fire": "pistol_fire", "reload": "pistol_reload",
		"hip": Vector3(0.15, -0.02, -0.10),
		"ads": Vector3(0.0, 0.01, -0.06),
		"muzzle": Vector3(0.0, -0.007891, -0.454806),
	},
	"colt_1911": {
		"gun": "pistol", "ammo": "pistol_ammo",
		"fire": "pistol_fire", "reload": "pistol_reload",
		"hip": Vector3(0.15, -0.02, -0.10),
		"ads": Vector3(0.0, 0.01, -0.06),
		"muzzle": Vector3(0.0, -0.007891, -0.454806),
	},
}

## Every weapon/ammo mesh node in the GLB (all hidden except the
## active profile's gun + ammo). fps_arms_extended (the arms)
## always shows.
const WEAPON_NODES := [
	"assualt", "assualt_ammo", "assualt_burst", "assualt_burst_ammo",
	"flamethrower", "flamethrower_ammo", "grenade_launcher",
	"grenade_launcher_ammo", "handgreande", "lmg", "lmg_ammo",
	"pistol", "pistol_ammo", "railgun", "railgun_ammo", "rifle",
	"rifle_ammo", "rpg", "rpg_ammo", "shotgun", "shotgun_ammo",
	"smg", "smg_ammo", "smokegrenade", "knife", "medi_pack",
	"sniper", "sniper_ammo",
]

var active := false
var weapon_viewmodel_id := "car15"
var player: AnimationPlayer
var skeleton: Skeleton3D
## Muzzle hardpoint in GunRoot space (viewmodel reads it on
## weapon swap for the flash anchor; hardpoint_rig_pos() is the
## per-frame source).
var hp_tip := Vector3.ZERO

var _rig: Node3D
var _meshes: Dictionary = {} # weapon node name -> MeshInstance3D
var _clip := ""
var _draw_t := 0.0 # draw has no baked clip; hand back to idle on a timer
var _ads_blend := 0.0
var _base_hip_pos := Vector3.ZERO
var _base_ads_pos := Vector3.ZERO
var _base_hip_rot := Vector3.ZERO


func _ready() -> void:
	_rig = TryHardsViewmodel.load_glb_scene(ARMS_PATH)
	if _rig == null:
		push_warning("[BukkbeekRig] arms GLB failed to load")
		return
	_rig.name = "BukkbeekArms"
	add_child(_rig)
	player = _find(_rig, "AnimationPlayer") as AnimationPlayer
	skeleton = _find(_rig, "Skeleton3D") as Skeleton3D
	if player == null or skeleton == null:
		push_warning("[BukkbeekRig] no AnimationPlayer/Skeleton3D in GLB")
		return
	_collect_meshes(_rig)
	_apply_palette(_rig)
	for node_name in WEAPON_NODES:
		if not _meshes.has(node_name):
			push_warning("[BukkbeekRig] weapon node missing: " + node_name)
	player.animation_finished.connect(_on_animation_finished)
	active = true
	set_weapon_viewmodel(weapon_viewmodel_id)
	play_clip("idle")


## The viewmodel's pose-table base pose, so the authored
## camera-space pose can be expressed GunRoot-locally.
func set_base_pose(hip_pos: Vector3, ads_pos: Vector3, hip_rot: Vector3) -> void:
	_base_hip_pos = hip_pos
	_base_ads_pos = ads_pos
	_base_hip_rot = hip_rot
	set_ads_blend(_ads_blend)


## ADS transition: authored hip -> authored ADS, countering the
## GunRoot base pose so the net camera-space pose is bukkbeek's.
func set_ads_blend(blend: float) -> void:
	_ads_blend = clampf(blend, 0.0, 1.0)
	var prof: Dictionary = PROFILES[weapon_viewmodel_id]
	var authored: Vector3 = (prof["hip"] as Vector3).lerp(prof["ads"], _ads_blend)
	var base: Vector3 = _base_hip_pos.lerp(_base_ads_pos, _ads_blend)
	# GunRoot carries the hip rotation at hip, blending to zero
	# at ADS; counter it so the rig itself stays identity-rotated
	# as authored (sway/kick on GunRoot still apply). The local
	# offset is counter-rotated too, so GunRoot's rotation maps
	# it back to exactly (authored - base) in camera space.
	var counter := Basis.from_euler(_base_hip_rot * (1.0 - _ads_blend)).inverse()
	transform = Transform3D(counter, counter * (authored - base))
	hp_tip = hardpoint_rig_pos("HP_tip")


func set_weapon_viewmodel(viewmodel_id: String) -> bool:
	if not PROFILES.has(viewmodel_id):
		push_warning("[BukkbeekRig] unknown weapon viewmodel: " + viewmodel_id)
		return false
	weapon_viewmodel_id = viewmodel_id
	var prof: Dictionary = PROFILES[viewmodel_id]
	for node_name in _meshes:
		(_meshes[node_name] as MeshInstance3D).visible = \
			node_name == prof["gun"] or node_name == prof["ammo"]
	set_ads_blend(_ads_blend)
	# Re-pose on the new weapon's ready pose unless a one-shot
	# (reload) is mid-flight on the old weapon — a swap cancels
	# the reload in combat, and the draw arc covers the change.
	if _clip not in ["shot"]:
		play_clip("idle")
	return true


## Generic clip names from the viewmodel (BS_CLIP_MAP):
## idle/walk/run/draw = authored ready pose (no clip in file);
## shot/reload/reload_full = the profile's baked clips.
func play_clip(clip: String) -> void:
	if not active or player == null:
		return
	if _clip == clip and clip in ["idle", "walk", "run", "draw"]:
		return
	_clip = clip
	_draw_t = 0.0
	match clip:
		"shot":
			_play_baked(_profile_clip("fire"), 1.0)
		"reload", "reload_full":
			_play_baked(_profile_clip("reload"), 1.0)
		_:
			_hold_ready_pose()


func _process(delta: float) -> void:
	_tick_draw(delta)


func _tick_draw(delta: float) -> void:
	if _clip == "draw":
		_draw_t += delta
		if _draw_t >= 0.6:
			play_clip("idle")


func force_clip(clip: String, speed: float = 1.0) -> void:
	if not active or player == null:
		return
	_clip = clip
	_draw_t = 0.0
	match clip:
		"shot":
			_play_baked(_profile_clip("fire"), speed)
		"reload", "reload_full":
			_play_baked(_profile_clip("reload"), speed)
		_:
			_hold_ready_pose()


func current_clip() -> String:
	return _clip


func clip_length(clip: String) -> float:
	if player == null:
		return 0.0
	match clip:
		"shot":
			return _baked_length(_profile_clip("fire"))
		"reload", "reload_full":
			return _baked_length(_profile_clip("reload"))
		_:
			return 0.0 # idle/walk/run/draw/inspect: no clip in file


## Frame-stepped advance for probes/tests (the live game lets
## the AnimationPlayer's own processing run; never both).
func advance(delta: float) -> void:
	if player != null and active:
		player.advance(delta)
		_tick_draw(delta)


## Hardpoints in GunRoot space, for markers/flash. HP_tip is
## the authored muzzle marker; the rest are measured offsets
## from it / the hand bones (see capture probe output).
func hardpoint_rig_pos(hp_name: String) -> Vector3:
	var prof: Dictionary = PROFILES[weapon_viewmodel_id]
	var muzzle: Vector3 = prof["muzzle"]
	var local := muzzle
	match hp_name:
		"HP_tip":
			local = muzzle
		"HP_sight":
			local = muzzle + Vector3(0.0, 0.035, 0.30)
		"HP_eject":
			local = muzzle + Vector3(0.035, 0.01, 0.55)
		"HP_mag":
			local = muzzle + Vector3(0.0, -0.10, 0.62)
		"HP_gun":
			local = _bone_local("hand.R")
		"HP_Hand_Left_IK":
			local = _bone_local("hand.L")
	return transform * local


func wrist_rig_pos(side: String) -> Vector3:
	return transform * _bone_local("hand.R" if side == "R" else "hand.L")


func _profile_clip(key: String) -> String:
	return String(PROFILES[weapon_viewmodel_id][key])


func _baked_length(clip: String) -> float:
	if player.has_animation(clip):
		return player.get_animation(clip).length
	return 0.0


func _play_baked(clip: String, speed: float) -> void:
	if not player.has_animation(clip):
		push_warning("[BukkbeekRig] missing clip: " + clip)
		_hold_ready_pose()
		return
	player.play(clip, -1.0, speed)
	player.seek(0.0, true)


## Idle: fire clip frame 0, paused. Every baked clip starts on
## the same ready pose, so fire/reload hand back to this with
## no snap.
func _hold_ready_pose() -> void:
	var clip := _profile_clip("fire")
	if player.has_animation(clip):
		player.play(clip)
		player.seek(0.0, true)
		player.pause()


func _on_animation_finished(anim_name: String) -> void:
	if anim_name == _profile_clip("fire") or anim_name == _profile_clip("reload"):
		_clip = ""
		play_clip("idle")


func _bone_local(bone_name: String) -> Vector3:
	if skeleton == null:
		return Vector3.ZERO
	var idx := skeleton.find_bone(bone_name)
	if idx < 0:
		return Vector3.ZERO
	# Skeleton space -> rig space: the Skeleton3D sits under
	# Armature under the GLB root, all identity at rest in this
	# file, but compose the real transforms anyway.
	var xf := Transform3D.IDENTITY
	var n: Node = skeleton
	while n != null and n != self:
		if n is Node3D:
			xf = (n as Node3D).transform * xf
		n = n.get_parent()
	return xf * skeleton.get_bone_global_pose(idx).origin


## The GLB's single material is flat 0.8 grey; the authored
## colours live in the palette texture the UVs index. Apply it
## to the shared surface material (the viewmodel FOV shader
## copies albedo colour + texture from there).
func _apply_palette(n: Node) -> void:
	var tex := load(PALETTE_PATH) as Texture2D
	if tex == null:
		push_warning("[BukkbeekRig] palette texture missing: " + PALETTE_PATH)
		return
	var stack: Array = [n]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		if node is MeshInstance3D:
			var mi := node as MeshInstance3D
			if mi.mesh != null:
				for surf in mi.mesh.get_surface_count():
					var mat := mi.mesh.surface_get_material(surf) as StandardMaterial3D
					if mat != null:
						mat.albedo_color = Color.WHITE
						mat.albedo_texture = tex
						mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
						mat.roughness = 0.9
		for c in node.get_children():
			stack.append(c)


func _collect_meshes(n: Node) -> void:
	if n is MeshInstance3D:
		# Godot's GLB import: MeshInstance3D named after the mesh,
		# under a BoneAttachment3D named after the glTF node.
		var parent_name := String(n.get_parent().name) if n.get_parent() else ""
		var key := parent_name if parent_name in WEAPON_NODES else String(n.name)
		if key in WEAPON_NODES:
			_meshes[key] = n
	for c in n.get_children():
		_collect_meshes(c)


static func _find(n: Node, cls: String) -> Node:
	if n.get_class() == cls:
		return n
	for c in n.get_children():
		var found := _find(c, cls)
		if found != null:
			return found
	return null
