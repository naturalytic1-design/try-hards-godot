## TryHardsViewmodelArms — first-person arms for the viewmodel, from OUR
## OWN 72-joint Cinevva rig (res://assets/characters/character-cinevva-wz-adjusted.glb,
## MD5 0ae531c7a1cfc009ba74d70189796125 in ~/workspace/rust-game/assets/).
##
## CLEAN-ROOM: no code, model or animation from any other FPS-hands repo is
## used here. The arms are the rig our game already ships, posed by the
## weapon clips our game already ships (weapon_library.tres: ads_idle,
## reload, knife_swing, weapon_swap; the rig's own Pistol Aim Neutral /
## Pistol Reload for the Glock). Only generic FPS technique is applied
## (aim pose frozen at a mid-clip time, one-shot clips for reload/melee/
## swap, hands placed on the gun by a measured rigid offset).
##
## HOW IT FITS: the arms node is a child of the viewmodel's _gun_root, so
## the hands ride the gun through bob / sway / recoil / dip / melee /
## hide / tac-raise / slide-cant — they can never drift off the weapon.
## The rig is rotated PI around Y (its clips face +Z; the gun faces -Z)
## and offset so the right hand lands on the grip and the left hand on
## the receiver front. Offsets measured by FK probe (2026-12-06):
##   ads_idle @0.5s: R hand (-0.063, 1.511, 0.358), L hand (-0.085, 1.552, 0.493)
##   rotated (PI about Y) + offset (-0.063, -1.601, 0.44):
##     R hand -> (0.000, -0.090, 0.082)  (grip centre is (0, -0.09, 0.12))
##     L hand -> (0.022, -0.049, -0.053) (receiver front / handguard rear)
## The torso/head sit ~0.43 m below the camera at ~0.3 m depth, i.e.
## below the frame bottom at that depth, so only forearms + hands read.
## The aim pose is FROZEN (seek + no advance): the gun's own bob/sway/
## recoil supplies the motion, and a frozen pose can never fight the
## procedural gun motion. One-shot clips (reload / melee / swap) play
## in real time and return to the frozen aim pose when they finish.
## In the frame-stepped probe the Lead drives advance(delta) manually.
class_name TryHardsViewmodelArms
extends Node3D

const RIG_PATH := "res://assets/characters/character-cinevva-wz-adjusted.glb"
const WEAPON_LIB_PATH := "res://assets/characters/weapon_library.tres"

## Rigid rig offset in gun-root space (see header for the measurement).
const RIG_OFFSET := Vector3(-0.063, -1.601, 0.44)
const AIM_SEEK_SECS := 0.5

var skeleton: Skeleton3D
var player: AnimationPlayer
var is_rifle := true

var _rig: Node3D
var _clip_playing := false
var _aim_clip := "weapon/ads_idle"


func _ready() -> void:
	var rig_scene: PackedScene = ResourceLoader.load(RIG_PATH) as PackedScene
	if rig_scene == null:
		push_warning("[TryHards] ViewmodelArms: could not load Cinevva rig")
		return
	_rig = rig_scene.instantiate() as Node3D
	if _rig == null:
		push_warning("[TryHards] ViewmodelArms: rig did not instantiate as Node3D")
		return
	add_child(_rig)
	_rig.rotation.y = PI
	_rig.position = RIG_OFFSET
	skeleton = _find_skeleton(_rig)
	player = _find_player(_rig)
	if player != null:
		var lib: AnimationLibrary = ResourceLoader.load(WEAPON_LIB_PATH) as AnimationLibrary
		if lib != null and not player.has_animation_library("weapon"):
			player.add_animation_library("weapon", lib)
		play_aim()


## Switch the clip set for the equipped weapon kind (rifle = AK/MP5,
## pistol = Glock). Rifles use the weapon-library clips; the pistol
## uses the rig's own pistol clips.
func set_weapon_kind(kind: int) -> void:
	is_rifle = kind != WeaponDefs.WeaponKind.GLOCK
	_aim_clip = "weapon/ads_idle" if is_rifle else "Pistol Aim Neutral"
	play_aim()


## Frozen aim pose: seek to the middle of the aim clip and hold it by
## freezing playback (speed_scale 0). Returns false if the clip is
## missing (arms stay in the rig's rest pose).
func play_aim() -> bool:
	if player == null or not player.has_animation(_aim_clip):
		return false
	_clip_playing = false
	player.speed_scale = 0.0
	player.play(_aim_clip)
	player.seek(AIM_SEEK_SECS, true)
	return true


## Play the reload clip for the current weapon kind. Returns false if
## the clip is missing (the gun's own procedural reload still plays).
func play_reload() -> bool:
	return _play_clip("weapon/reload" if is_rifle else "Pistol Reload")


## Melee swing (knife_swing) for rifles/SMGs; the pistol has no
## knife clip, so it falls back to the aim pose (no fake swing).
func play_melee() -> bool:
	if not is_rifle:
		return false
	return _play_clip("weapon/knife_swing")


## Weapon swap / take (weapon_swap). The pistol has no swap clip, so
## it returns false and the gun's procedural draw carries the take.
func play_swap() -> bool:
	if not is_rifle:
		return false
	return _play_clip("weapon/weapon_swap")


func is_clip_playing() -> bool:
	return _clip_playing


## Advance one-shot clips by `delta` (the frame-stepped probe calls
## this per frame). When a one-shot finishes, the arms return to the
## frozen aim pose.
func advance(delta: float) -> void:
	if player == null or not _clip_playing:
		return
	player.advance(delta)
	if _clip_finished():
		_clip_playing = false
		play_aim()


## Live game: the player's own _process watches for a one-shot clip
## ending (the probe drives advance() manually instead, because the
## probe pins the whole viewmodel subtree to PROCESS_MODE_DISABLED).
func _process(_delta: float) -> void:
	if player == null or not _clip_playing:
		return
	if _clip_finished():
		_clip_playing = false
		play_aim()


func _clip_finished() -> bool:
	if player == null:
		return true
	var anim: Animation = player.get_animation(player.current_animation)
	if anim == null:
		return true
	return player.current_animation_position >= anim.length - 0.001


func _play_clip(clip: String) -> bool:
	if player == null or not player.has_animation(clip):
		return false
	_clip_playing = true
	player.speed_scale = 1.0
	player.play(clip)
	return true


func _find_skeleton(node: Node) -> Skeleton3D:
	if node is Skeleton3D:
		return node as Skeleton3D
	for child in node.get_children():
		var found := _find_skeleton(child)
		if found != null:
			return found
	return null


func _find_player(node: Node) -> AnimationPlayer:
	if node is AnimationPlayer:
		return node as AnimationPlayer
	for child in node.get_children():
		var found := _find_player(child)
		if found != null:
			return found
	return null
