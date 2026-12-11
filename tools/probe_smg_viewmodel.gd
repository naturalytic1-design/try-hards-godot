# Verify the SMG-direct viewmodel integration headless: instantiate the
# viewmodel exactly like the GUT tests do, then check the SMG rig is
# active, the old gun/arms are hidden, clips switch on fire/reload/draw,
# and the muzzle tracks the gun. Uses REAL frames (await process_frame)
# so the AnimationPlayer advances — manual _process steps alone do not
# advance it.
extends SceneTree


func _wait_frames(n: int) -> void:
	for i in n:
		await process_frame


func _init() -> void:
	var vm_script: Script = load("res://scripts/viewmodel.gd")
	var feel_script: Script = load("res://scripts/feel_preset.gd")
	var cam := Camera3D.new()
	cam.fov = 80.0
	get_root().add_child(cam)
	var vm: Node = vm_script.new()
	cam.add_child(vm)
	await _wait_frames(10)
	print("VM smg_active=%s smg_player=%s smg_clip=%s arms_visible=%s" % [
		str(vm.get("_smg_active")), str(vm.get("_smg_player") != null),
		str(vm.get("_smg_clip")), str(vm.get("_arms").visible if vm.get("_arms") != null else "no-arms")])
	print("VM mega_visible=%s proc_visible=%s muzzle=%s" % [
		str(vm.get("_mega_ak").visible if vm.get("_mega_ak") != null else "no-mega"),
		str(vm.get("_procedural_root").visible if vm.get("_procedural_root") != null else "no-proc"),
		str(vm.get("muzzle").position if vm.get("muzzle") != null else "no-muzzle")])
	vm.setup(null, null, feel_script.new(), cam)
	await _wait_frames(60)
	print("VM after setup+1s clip=%s state=%d muzzle=%s" % [
		str(vm.get("_smg_clip")), vm.get("current_state"),
		str(vm.get("muzzle").position if vm.get("muzzle") != null else "no-muzzle")])
	vm.fire()
	print("VM after fire clip=%s state=%d" % [str(vm.get("_smg_clip")), vm.get("current_state")])
	await _wait_frames(30)
	print("VM 0.5s after fire clip=%s state=%d muzzle=%s" % [
		str(vm.get("_smg_clip")), vm.get("current_state"),
		str(vm.get("muzzle").position if vm.get("muzzle") != null else "no-muzzle")])
	vm.play_reload(2.3)
	print("VM after play_reload clip=%s state=%d" % [str(vm.get("_smg_clip")), vm.get("current_state")])
	await _wait_frames(60)
	print("VM 1.0s into reload clip=%s state=%d" % [str(vm.get("_smg_clip")), vm.get("current_state")])
	await _wait_frames(150)
	print("VM after reload ends clip=%s state=%d" % [str(vm.get("_smg_clip")), vm.get("current_state")])
	vm.play_draw(0.5)
	print("VM after play_draw clip=%s state=%d" % [str(vm.get("_smg_clip")), vm.get("current_state")])
	await _wait_frames(60)
	print("VM after draw ends clip=%s state=%d muzzle=%s" % [
		str(vm.get("_smg_clip")), vm.get("current_state"),
		str(vm.get("muzzle").position if vm.get("muzzle") != null else "no-muzzle")])
	print("VM PROBE DONE")
	quit(0)
