extends SceneTree

const SharedAnimLibraries := preload("res://scripts/shared_anim_libraries.gd")
## audit_animation_timeline — rig-overhaul timeline audit (Patrick
## 2026-12-15). Drives a real CharacterAnimation through the
## omnimovement sequences via drive_remote (the remote/bot path)
## and prints one line per sampled frame: state, speed, blend
## vectors, sprint/jump latches, pelvis/head heights, hand spread.
## Flags pops (pelvis jump > 0.22 m in one physics frame; slide drop-in is ~0.18 m/frame and reported in the showcase notes) and prone flips
## (head z behind pelvis while prone). Exit 1 on any flag.
## Usage: godot --headless --path . -s tools/audit_animation_timeline.gd

var anim: CharacterAnimation
var flags := 0
var _prev_pelvis := Vector3.INF
var _t := 0.0

func _init() -> void:
	_run.call_deferred()

func _bone(bone_name: String) -> Vector3:
	return anim.skeleton.get_bone_global_pose(
		anim.skeleton.find_bone(bone_name)).origin

func _sample(label: String, speed: float, state: int, dir: Vector2) -> void:
	var pelvis := _bone("pelvis")
	var head := _bone("Head")
	var hl := _bone("hand_l")
	var hr := _bone("hand_r")
	var pop := ""
	var flip := ""
	if state == CharacterAnimation.RemoteState.PRONE and head.z < pelvis.z - 0.05:
		flip = " PRONE-FLIP!"
		flags += 1
	print("[audit] t=%.2f %-22s spd=%.1f dir=(%.1f,%.1f) crouch_pos=%s prone_pos=%s sprint=%d jump=%d pelvis=(%.2f,%.2f,%.2f) head_z=%.2f hand_sep=%.2f%s%s" % [
		_t, label, speed, dir.x, dir.y,
		str(anim.current_crouch_pos()), str(anim.current_prone_pos()),
		anim.sprint_transition(), anim.jump_phase(),
		pelvis.x, pelvis.y, pelvis.z, head.z, hl.distance_to(hr), pop, flip])

func _seq(label: String, secs: float, speed: float, state: int,
		dir: Vector2 = Vector2(0, 1)) -> void:
	var frames := int(secs * 60.0) # physics-rate drive, like the game
	for i in range(frames):
		anim.drive_remote(speed, state, false, dir)
		_t += 1.0 / 60.0
		await physics_frame
		# Pop/flip check every frame; print every 15th.
		var pelvis := _bone("pelvis")
		if _prev_pelvis != Vector3.INF and pelvis.distance_to(_prev_pelvis) > 0.22:
			print("[audit] POP t=%.2f %s pelvis %s -> %s" % [_t, label, str(_prev_pelvis), str(pelvis)])
			flags += 1
		_prev_pelvis = pelvis
		if i % 15 == 0 or i == frames - 1:
			_sample(label, speed, state, dir)

func _run() -> void:
	await process_frame
	var rig_scene: PackedScene = load("res://assets/characters/character-ual-standard.glb")
	var extra: AnimationLibrary = SharedAnimLibraries.shared_library("extra")
	anim = CharacterAnimation.new()
	root.add_child(anim)
	anim.setup(rig_scene, extra, null)
	print("[audit] rig_overhaul=", anim.has_rig_overhaul())
	if not anim.has_rig_overhaul():
		flags += 1
	var RS := CharacterAnimation.RemoteState
	await _seq("idle", 0.5, 0.0, RS.IDLE)
	await _seq("walk", 1.0, 4.8, RS.MOVE)
	await _seq("sprint-enter+sprint", 1.5, 5.5, RS.MOVE)
	await _seq("sprint-stop", 1.5, 0.0, RS.IDLE)
	await _seq("sprint-left", 1.5, 5.5, RS.MOVE, Vector2(-1, 0))
	await _seq("sprint-stop-left", 1.5, 0.0, RS.IDLE, Vector2(-1, 0))
	await _seq("tac", 1.5, 7.0, RS.MOVE)
	await _seq("crouch-enter", 1.0, 0.0, RS.CROUCH)
	for spec in [["crouch-fwd", Vector2(0, 1)], ["crouch-fwd-left", Vector2(-0.7, 0.7)],
			["crouch-left", Vector2(-1, 0)], ["crouch-back-left", Vector2(-0.7, -0.7)],
			["crouch-back", Vector2(0, -1)], ["crouch-back-right", Vector2(0.7, -0.7)],
			["crouch-right", Vector2(1, 0)], ["crouch-fwd-right", Vector2(0.7, 0.7)]]:
		await _seq(spec[0], 1.2, 2.5, RS.CROUCH, spec[1])
	await _seq("crouch-exit", 1.0, 0.0, RS.IDLE)
	await _seq("prone-entry", 1.2, 0.0, RS.PRONE)
	for spec in [["prone-crawl-fwd", Vector2(0, 1)], ["prone-crawl-left", Vector2(-1, 0)],
			["prone-crawl-back", Vector2(0, -1)], ["prone-crawl-right", Vector2(1, 0)]]:
		await _seq(spec[0], 1.6, 2.0, RS.PRONE, spec[1])
	await _seq("prone-exit", 1.2, 0.0, RS.IDLE)
	await _seq("jump", 0.8, 4.8, RS.JUMP)
	await _seq("land-recovery", 1.2, 0.0, RS.IDLE)
	await _seq("slide", 1.2, 6.6, RS.SLIDE)
	await _seq("slide-exit-idle", 1.0, 0.0, RS.IDLE)
	await _seq("dive", 1.0, 5.0, RS.DIVE)
	await _seq("prone-after-dive", 1.2, 0.0, RS.PRONE)
	await _seq("stand", 1.2, 0.0, RS.IDLE)
	print("[audit] %s flags=%d" % ["PASS" if flags == 0 else "FAIL", flags])
	quit(1 if flags > 0 else 0)
