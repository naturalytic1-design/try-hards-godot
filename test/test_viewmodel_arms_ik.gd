## Viewmodel arms IK tests — Stream A (BUILD 12).
## The two-bone IK hands: head collapsed, left shoulder shifted into
## reach, both hands pinned to the gun (right = pistol grip, left =
## foregrip, or the magazine while reloading) in idle, fire, ADS and
## reload, for the AK, MP5 and Glock.
## Run headless:
##   godot --headless -d -s addons/gut/gut_cmdln.gd -gdir=res://test \
##     -gtest=res://test/test_viewmodel_arms_ik.gd \
##     -gjunit_xml_file=res://test/junit-viewmodel-arms-ik.xml -gexit
extends GutTest

const STEP := 1.0 / 60.0
const GRIP := Vector3(0.0, -0.09, 0.12)
## AK foregrip (handguard bottom) in gun-root space — the MEGA AK's
## (A2b, 2026-12-08): the Mega handguard sits 7 cm closer than the
## procedural gun's foregrip (old value (0, -0.07, -0.24)), and the
## live path reads the same position off the _mega_foregrip marker
## node; the Blender FPV preview verifies the left hand grips the
## Mega handguard at this position. The MP5/Glock keep their own
## procedural targets below.
const FOREGRIP := Vector3(0.0, -0.051, -0.168)
## MP5 foregrip: the MP5 is still the PROCEDURAL gun, so its
## handguard bottom stays at the old value (0, -0.07, -0.24) — the
## shared LEFT_WRIST above is the Mega AK's, not the MP5's.
const MP5_FOREGRIP := Vector3(0.0, -0.07, -0.24)
const MP5_LEFT_WRIST := MP5_FOREGRIP + TryHardsViewmodelArms.LEFT_WRIST_OFFSET
## The wrist sits below the grip (LEFT_WRIST_OFFSET in the arms) so
## the palm lies on the grip — the hand bone is at the grip + offset,
## not at the grip itself.
const LEFT_WRIST := FOREGRIP + TryHardsViewmodelArms.LEFT_WRIST_OFFSET
const GLOCK_SUPPORT := Vector3(0.0, -0.12, 0.06)
const RIGHT_HAND := "mixamorig_RightHand"
const LEFT_HAND := "mixamorig_LeftHand"

var _camera: Camera3D
var _vm: TryHardsViewmodel


func _make_viewmodel() -> TryHardsViewmodel:
	_camera = Camera3D.new()
	_camera.fov = 80.0
	add_child_autofree(_camera)
	var vm := TryHardsViewmodel.new()
	_camera.add_child(vm)
	vm.setup(null, null, FeelPreset.new(), _camera)
	# Let the spawn draw finish AND the shoulder shift converge.
	_step(vm, 40)
	return vm


func _step(vm: TryHardsViewmodel, frames: int) -> void:
	for i in range(frames):
		vm._process(STEP)


func before_each() -> void:
	_vm = _make_viewmodel()


func after_each() -> void:
	_vm = null
	_camera = null


func _hand(bone_name: String) -> Vector3:
	return _vm._arms.get_bone_gun_position(bone_name)


func _assert_hand_near(bone_name: String, target: Vector3, tol: float, what: String) -> void:
	var got := _hand(bone_name)
	assert_almost_eq(got.x, target.x, tol, what + " (x)")
	assert_almost_eq(got.y, target.y, tol, what + " (y)")
	assert_almost_eq(got.z, target.z, tol, what + " (z)")


# --- Arms ship ON (Stream A): the IK rework replaced the hold-off ---

func test_arms_enabled_by_default() -> void:
	assert_true(_vm.arms_enabled, "arms ship enabled after the Stream A IK rework")
	assert_not_null(_vm._arms, "arms node built")
	assert_true(_vm._arms.visible, "arms node visible by default")
	_vm.set_arms_enabled(false)
	assert_false(_vm._arms.visible, "set_arms_enabled(false) still hides them")
	_vm.set_arms_enabled(true)
	assert_true(_vm._arms.visible, "set_arms_enabled(true) shows them again")


# --- Head collapse: the head bone is scaled to ~0, never in-frame ---

func test_head_collapsed_in_hip_and_ads() -> void:
	assert_almost_eq(_vm._arms.head_pose_scale(), 0.001, 0.0005,
		"the head bone is collapsed in hip")
	_vm.set_ads(true)
	_step(_vm, 40)
	assert_almost_eq(_vm._arms.head_pose_scale(), 0.001, 0.0005,
		"the head bone stays collapsed in ADS (0.10 m from the camera)")
	assert_almost_eq(_vm._ads_blend, 1.0, 0.02, "ADS settled for the check")


# --- Idle: right hand on the pistol grip, left hand on the foregrip ---

func test_hands_on_gun_at_idle() -> void:
	_assert_hand_near(RIGHT_HAND, GRIP, 0.02, "right hand on the pistol grip at idle")
	_assert_hand_near(LEFT_HAND, LEFT_WRIST, 0.02, "left hand on the foregrip at idle")


func test_left_shoulder_shift_applied() -> void:
	# The foregrip is 0.634 m from the clip's left shoulder (max reach
	# 0.489 m), so the shift must be large — otherwise the hand cannot
	# physically reach the foregrip.
	assert_true(_vm._arms.left_shoulder_shift().length() > 0.1,
		"the left shoulder is shifted toward the foregrip")
	assert_true(_vm._arms.left_shoulder_shift().length() < 0.30,
		"the shoulder shift stays within its cap")


# --- ADS: the gun moves to centre, the hands stay glued ---

func test_hands_stay_on_gun_in_ads() -> void:
	_vm.set_ads(true)
	_step(_vm, 40)
	assert_almost_eq(_vm._ads_blend, 1.0, 0.02, "ADS settled")
	_assert_hand_near(RIGHT_HAND, GRIP, 0.02, "right hand stays on the grip in ADS")
	_assert_hand_near(LEFT_HAND, LEFT_WRIST, 0.02, "left hand stays on the foregrip in ADS")


# --- Fire: recoil + gun kick move the gun, the hands ride it ---

func test_hands_stay_on_gun_after_fire() -> void:
	_vm.fire()
	_step(_vm, 12)
	_assert_hand_near(RIGHT_HAND, GRIP, 0.02, "right hand stays on the grip after firing")
	_assert_hand_near(LEFT_HAND, LEFT_WRIST, 0.02, "left hand stays on the foregrip after firing")


# --- Reload: right hand stays on the grip, left hand follows the mag ---

func test_reload_hands() -> void:
	_vm.play_reload(2.3)
	_step(_vm, 69) # 1.15 s in: mid-reload, magazine fully out
	assert_true(_vm.is_reloading_anim(), "mid-reload the reload is still running")
	_assert_hand_near(RIGHT_HAND, GRIP, 0.02,
		"right hand stays on the grip mid-reload")
	# Gun-root space, not the magazine node's LOCAL position: the
	# Mega magazine pivot lives inside the rotated AK scene, so its
	# local position is not a gun-root position — the viewmodel uses
	# _gun_root.to_local(magazine.global_position) and so must the
	# test, or it asserts against the wrong frame.
	var mag_pos: Vector3 = _vm._gun_root.to_local(_vm._magazine_root.global_position)
	_assert_hand_near(LEFT_HAND, mag_pos + TryHardsViewmodelArms.LEFT_WRIST_OFFSET, 0.02,
		"left hand is on the dropped magazine mid-reload")
	_step(_vm, 69 + 30) # past 2.3 s total: reload done
	assert_false(_vm.is_reloading_anim(), "the reload ends on time")
	_assert_hand_near(RIGHT_HAND, GRIP, 0.02, "right hand on the grip after reload")
	_assert_hand_near(LEFT_HAND, LEFT_WRIST, 0.02,
		"left hand is back on the foregrip after reload")


# --- Full reload: same hand behaviour over the longer duration ---

func test_reload_full_hands() -> void:
	_vm.play_reload_full() # AK: 2.9 s
	_step(_vm, 87) # 1.45 s in: mid full-reload, magazine out
	_assert_hand_near(RIGHT_HAND, GRIP, 0.02,
		"right hand stays on the grip mid full-reload")
	_assert_hand_near(LEFT_HAND, _vm._gun_root.to_local(_vm._magazine_root.global_position) + TryHardsViewmodelArms.LEFT_WRIST_OFFSET, 0.02,
		"left hand is on the magazine mid full-reload")
	_step(_vm, 120) # past 2.9 s total
	assert_false(_vm.is_reload_full_anim(), "the full reload ends on time")
	_assert_hand_near(LEFT_HAND, LEFT_WRIST, 0.02,
		"left hand is back on the foregrip after the full reload")


# --- MP5: same targets (foregrip under the shorter handguard) ---

func test_mp5_hands_on_gun() -> void:
	_vm.set_weapon(load("res://resources/weapons/mp5.tres") as WeaponResource)
	_step(_vm, 40)
	_assert_hand_near(RIGHT_HAND, GRIP, 0.02, "MP5 right hand on the grip")
	_assert_hand_near(LEFT_HAND, MP5_LEFT_WRIST, 0.02, "MP5 left hand on the foregrip")


# --- Glock: right hand on the grip, left hand is the support hand ---

func test_glock_hands_on_gun() -> void:
	_vm.set_weapon(load("res://resources/weapons/glock.tres") as WeaponResource)
	_step(_vm, 40)
	assert_false(_vm._arms.is_rifle, "the Glock uses the pistol clip set")
	_assert_hand_near(RIGHT_HAND, GRIP, 0.02, "Glock right hand on the grip")
	assert_true(_vm._arms.right_shoulder_shift().length() > 0.05,
		"the pistol clip holds the right shoulder past max reach, so the right shoulder is shifted too")
	_assert_hand_near(LEFT_HAND, GLOCK_SUPPORT, 0.03,
		"Glock left hand is the support hand under the trigger hand")


# --- gamedev-animation verification: no joint exceeds a plausible
# range (elbow < 160 deg). The IK clamps the reach so the arm can
# never hyperextend, and the shoulder shift keeps the support arm at
# a natural ~128 deg — check the real solved angles, not the clamp.

func _elbow_angle(side: String) -> float:
	var shoulder := _vm._arms.get_bone_gun_position("mixamorig_%sArm" % side)
	var elbow := _vm._arms.get_bone_gun_position("mixamorig_%sForeArm" % side)
	var hand := _vm._arms.get_bone_gun_position("mixamorig_%sHand" % side)
	var a := (shoulder - elbow).normalized()
	var b := (hand - elbow).normalized()
	return rad_to_deg(a.angle_to(b))


func test_elbow_angles_stay_in_plausible_range() -> void:
	for side in ["Right", "Left"]:
		var angle := _elbow_angle(side)
		assert_true(angle < 160.0, "%s elbow below 160 deg at idle (got %.1f)" % [side, angle])
		assert_true(angle > 60.0, "%s elbow above 60 deg at idle (got %.1f)" % [side, angle])
	_vm.set_ads(true)
	_step(_vm, 40)
	for side in ["Right", "Left"]:
		var angle := _elbow_angle(side)
		assert_true(angle < 160.0, "%s elbow below 160 deg in ADS (got %.1f)" % [side, angle])


# --- Layer 4a: the left hand is pinned to the foregrip hold — palm
# faces the grip (+X in gun space), fingers point up-forward along
# the grip (32 deg off vertical). The first version pinned the
# fingers forward along the gun and the hand read as floating by
# the front sight.

func test_left_hand_palm_faces_foregrip() -> void:
	var basis := _vm._arms.get_bone_gun_basis("mixamorig_LeftHand")
	assert_true(basis.z.dot(Vector3.RIGHT) > 0.7,
		"left palm faces the foregrip (basis.z . +X = %.2f)" % basis.z.dot(Vector3.RIGHT))
	assert_true(basis.y.dot(Vector3.UP) > 0.7,
		"left fingers point up along the grip (basis.y . +Y = %.2f)" % basis.y.dot(Vector3.UP))
	assert_true(basis.y.dot(Vector3.FORWARD) > 0.4,
		"left fingers tilt forward along the grip (basis.y . -Z = %.2f)" % basis.y.dot(Vector3.FORWARD))


# --- Layer 4b: the fingers curl (the clips carry no finger tracks,
# so the curl is procedural). The local rotation change of a middle
# finger joint equals the curl angle applied there.

func _local_rotation_change(bone_name: String) -> float:
	var skel := _vm._arms.skeleton
	var idx := skel.find_bone(bone_name)
	var rest_q: Quaternion = skel.get_bone_rest(idx).basis.get_rotation_quaternion()
	var cur_q: Quaternion = skel.get_bone_pose(idx).basis.get_rotation_quaternion()
	return (cur_q * rest_q.inverse()).get_angle()


func test_fingers_curl_around_grip() -> void:
	assert_almost_eq(_local_rotation_change("mixamorig_LeftHandIndex2"), 1.5, 0.15,
		"left index middle joint curls 1.5 rad")
	assert_almost_eq(_local_rotation_change("mixamorig_LeftHandMiddle2"), 1.5, 0.15,
		"left middle middle joint curls 1.5 rad")
	assert_almost_eq(_local_rotation_change("mixamorig_RightHandIndex2"), 0.4, 0.15,
		"right trigger finger curls less (0.4 rad, rests near the trigger)")
	assert_almost_eq(_local_rotation_change("mixamorig_RightHandMiddle2"), 1.5, 0.15,
		"right middle middle joint curls 1.5 rad")


# --- godot-animation gotcha: play() on the clip that is already
# playing continues from the current position instead of restarting.
# A retriggered reload must start from the beginning.

func test_reload_retrigger_restarts_clip() -> void:
	_vm.play_reload(2.3)
	_vm.advance_arms(STEP * 30) # 0.5 s into the reload clip
	assert_true(_vm._arms.player.current_animation_position > 0.3,
		"the reload clip advanced (precondition)")
	_vm.play_reload(2.3)
	assert_almost_eq(_vm._arms.player.current_animation_position, 0.0, 0.05,
		"retriggering the reload restarts the clip from the beginning")
	assert_true(_vm._arms.is_clip_playing(), "the retriggered reload is playing")
