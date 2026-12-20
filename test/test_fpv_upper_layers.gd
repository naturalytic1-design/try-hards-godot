## FPV upper layers (Worker 7/10): idle low-ready / ADS raise-hold /
## melee over locomotion, critically damped sway/bob (not lerp),
## BoneAttachment3D grip socket, slide-melee gate, upper mask
## (legs never in mask). Run:
##   godot --headless -d -s addons/gut/gut_cmdln.gd -gdir=res://test \
##     -gtest=res://test/test_fpv_upper_layers.gd -gexit
extends GutTest

const STEP := 1.0 / 60.0


func _run_spring(x: float, v: float, target: float, omega: float, secs: float, dt: float) -> Array:
	var peak := x
	var steps := int(round(secs / dt))
	for i in range(steps):
		var r := FpvUpperLayers.spring_step(x, v, target, omega, dt)
		x = r[0]
		v = r[1]
		peak = maxf(peak, x)
	return [x, v, peak]


# --- Critically damped: no overshoot, frame-rate independent ---

func test_spring_no_overshoot_from_rest() -> void:
	var r := _run_spring(0.0, 0.0, 1.0, FpvUpperLayers.SWAY_OMEGA, 2.0, STEP)
	assert_lte(r[2], 1.0 + 0.000001, "zeta=1 spring never overshoots target")
	assert_almost_eq(r[0], 1.0, 0.001, "settles on target")


func test_spring_frame_rate_independent() -> void:
	# Same spring at 20/60/240 fps lands on the same value — an
	# exp-lerp with velocity state cannot promise this, and a raw
	# speed*delta lerp diverges outright at hitch dt.
	var a := _run_spring(0.0, 0.0, 1.0, 10.0, 0.3, 1.0 / 20.0)
	var b := _run_spring(0.0, 0.0, 1.0, 10.0, 0.3, 1.0 / 60.0)
	var c := _run_spring(0.0, 0.0, 1.0, 10.0, 0.3, 1.0 / 240.0)
	assert_almost_eq(a[0], b[0], 0.0001, "20fps == 60fps")
	assert_almost_eq(b[0], c[0], 0.0001, "60fps == 240fps")
	# Analytic value at t=0.3, omega=10: 1-(1+3)*exp(-3)=0.8009
	assert_almost_eq(b[0], 0.8009, 0.001, "matches analytic critically damped curve")


func test_spring_velocity_carries_through_reversal() -> void:
	# The lerp kink: target flips mid-swing. Spring velocity must
	# decay continuously, not snap to the new direction in 1 frame.
	var x := 0.0
	var v := 0.0
	for i in range(6): # 0.1 s toward +1, building velocity
		var r := FpvUpperLayers.spring_step(x, v, 1.0, 10.0, STEP)
		x = r[0]
		v = r[1]
	assert_gt(v, 1.0, "velocity built up toward target")
	var v_before := v
	var r2 := FpvUpperLayers.spring_step(x, v, -1.0, 10.0, STEP)
	assert_gt(r2[1], 0.0, "one frame after reversal velocity still positive (no kink)")
	assert_lt(r2[1], v_before, "but decaying toward the new target")


func test_ads_spring_damping_ratio_documented() -> void:
	# ADS raise spring is deliberately underdamped (snappy, ~4.6%
	# overshoot); sway/bob/low-ready are the critically damped
	# ones. Pin both facts so neither drifts silently.
	var zeta := FpvUpperLayers.damping_ratio(
		TryHardsViewmodel.ADS_SPRING_STIFFNESS, TryHardsViewmodel.ADS_SPRING_DAMPING)
	assert_between(zeta, 0.6, 0.8, "ADS spring zeta ~0.69 (snappy raise, by design)")


# --- Mask: spine-up only, legs never ---

func test_is_upper_bone_excludes_legs() -> void:
	for leg in ["pelvis", "thigh_l", "shin_r", "foot_l", "toe_r", "hips", "upperleg_l"]:
		assert_false(FpvUpperLayers.is_upper_bone(leg), leg + " not upper")
	for up in ["spine_01", "chest_01", "neck", "head", "clavicle_l",
			"upperarm_r", "lowerarm_l", "hand_r", "hand_r_wep", "R_wrist_027"]:
		assert_true(FpvUpperLayers.is_upper_bone(up), up + " is upper")


func test_upper_mask_from_skeleton_excludes_leg_subtree() -> void:
	var skel := Skeleton3D.new()
	add_child_autofree(skel)
	# pelvis -> spine -> chest -> arm/hand ; pelvis -> thigh -> shin
	var names := ["pelvis", "spine_01", "chest", "upperarm_r", "hand_r",
		"hand_r_wep", "thigh_l", "shin_l", "foot_l"]
	var parents := [-1, 0, 1, 2, 3, 4, 0, 6, 7]
	for i in range(names.size()):
		skel.add_bone(names[i])
		if parents[i] >= 0:
			skel.set_bone_parent(i, parents[i])
	var mask := FpvUpperLayers.upper_mask(skel)
	assert_true("hand_r_wep" in mask, "weapon bone in mask")
	assert_true("upperarm_r" in mask, "arm in mask")
	for leg in ["pelvis", "thigh_l", "shin_l", "foot_l"]:
		assert_false(leg in mask, leg + " never in upper mask (legs unchanged)")


# --- Grip socket ---

func test_grip_socket_created_and_reused() -> void:
	var skel := Skeleton3D.new()
	add_child_autofree(skel)
	skel.add_bone("chest")
	skel.add_bone("hand_r")
	skel.set_bone_parent(1, 0)
	var sock := FpvUpperLayers.ensure_grip_socket(skel)
	assert_not_null(sock, "socket created")
	assert_eq(sock.bone_name, "hand_r")
	var again := FpvUpperLayers.ensure_grip_socket(skel)
	assert_eq(again, sock, "second call reuses, never duplicates")
	assert_not_null(sock.get_node_or_null("GripSocketMarker"), "marker under socket")


func test_grip_socket_reuses_existing_rig_attachment() -> void:
	var skel := Skeleton3D.new()
	add_child_autofree(skel)
	skel.add_bone("R_wrist_027")
	skel.add_bone("hand_r_wep")
	skel.set_bone_parent(1, 0)
	var existing := BoneAttachment3D.new()
	existing.name = "RightHandWeaponAttachment"
	existing.bone_name = "hand_r_wep"
	skel.add_child(existing)
	assert_eq(FpvUpperLayers.ensure_grip_socket(skel), existing,
		"BS rig attachment reused, no second socket")


# --- Slide-melee gate ---

func test_slide_melee_gate() -> void:
	assert_true(FpvUpperLayers.melee_gate_open(false, 0.0), "not sliding: knife free")
	assert_false(FpvUpperLayers.melee_gate_open(true, 0.0), "slide entry: queued")
	assert_false(FpvUpperLayers.melee_gate_open(true, 0.54), "still dropping: queued")
	assert_true(FpvUpperLayers.melee_gate_open(true, 0.55), "full slide/contact: swing")
	assert_true(FpvUpperLayers.melee_gate_open(true, 0.95), "late slide/exit: swing")
	assert_true(FpvUpperLayers.melee_gate_open(false, 0.2), "slide exit (cancel): swing fires")


# --- Layer weights / priority ---

func test_layer_weights_priority() -> void:
	var idle := FpvUpperLayers.layer_weights(0.0, false, 0.0, false, false, false)
	assert_eq(idle["idle_low_ready"], 1.0, "idle hip = low-ready")
	var walk := FpvUpperLayers.layer_weights(0.0, false, 3.0, false, false, false)
	assert_eq(walk["idle_low_ready"], 0.0, "locomotion = ready, not low")
	var ads := FpvUpperLayers.layer_weights(1.0, false, 0.0, false, false, false)
	assert_eq(ads["ads_raise"], 1.0)
	assert_eq(ads["ads_hold"], 1.0, "full ADS = hold")
	assert_eq(ads["idle_low_ready"], 0.0)
	var melee := FpvUpperLayers.layer_weights(1.0, true, 0.0, false, false, false)
	assert_eq(melee["melee"], 1.0)
	assert_eq(melee["ads_raise"], 0.0, "melee beats ADS")
	var slide := FpvUpperLayers.layer_weights(0.0, false, 6.0, true, false, false)
	assert_eq(slide["idle_low_ready"], 0.0, "slide never low-ready")


func test_sway_bob_suppression() -> void:
	assert_almost_eq(FpvUpperLayers.sway_bob_scale(0.0, false, false), 1.0, 0.001, "hip full")
	assert_almost_eq(FpvUpperLayers.sway_bob_scale(0.5, false, false), 0.625, 0.001, "raise partial")
	assert_almost_eq(FpvUpperLayers.sway_bob_scale(1.0, false, false), 0.15, 0.001, "hold near-dead")
	assert_almost_eq(FpvUpperLayers.sway_bob_scale(0.0, true, false), 0.0, 0.001, "melee contact zero")
	assert_lt(FpvUpperLayers.sway_bob_scale(1.0, false, true), 0.03, "breath hold deadest")


# --- Melee curve ---

func test_melee_curve_phases() -> void:
	assert_almost_eq(FpvUpperLayers.melee_curve(0.0), 0.0, 0.001, "starts at rest")
	assert_lt(FpvUpperLayers.melee_curve(0.22), 0.0, "windup pulls back")
	assert_almost_eq(FpvUpperLayers.melee_curve(0.42), 1.0, 0.001, "contact at 42%")
	assert_almost_eq(FpvUpperLayers.melee_curve(0.5), 1.0, 0.001, "contact held")
	assert_almost_eq(FpvUpperLayers.melee_curve(1.0), 0.0, 0.001, "recovers to rest")
	# Strike is the fastest segment (contact reads, not a sine).
	var strike_rate := (FpvUpperLayers.melee_curve(0.42) - FpvUpperLayers.melee_curve(0.37)) / 0.05
	var recover_rate := absf(FpvUpperLayers.melee_curve(0.8) - FpvUpperLayers.melee_curve(0.75)) / 0.05
	assert_gt(strike_rate, recover_rate * 1.5, "strike faster than recover")


func test_pose_offset_generic_all_guns() -> void:
	# One pose function, no per-gun variant: same offset regardless
	# of weapon — grip socket offset is the only per-gun term.
	var low := FpvUpperLayers.pose_offset(1.0, -1.0)
	assert_eq(low["pos"], FpvUpperLayers.LOW_READY_POS)
	assert_lt(low["rot"].x, 0.0 + 1.0, "low-ready pitch present")
	assert_gt(low["rot"].x, 0.0, "muzzle dipped (pitch down)")
	var contact := FpvUpperLayers.pose_offset(0.0, 0.48)
	assert_eq(contact["pos"], FpvUpperLayers.MELEE_POS, "contact = full melee pose")
	var diluted := FpvUpperLayers.pose_offset(1.0, 0.48)
	assert_eq(diluted["pos"], FpvUpperLayers.MELEE_POS, "low-ready never dilutes melee")
	var ads_dip := FpvUpperLayers.pose_offset(1.0, -1.0, 1.0)
	assert_eq(ads_dip["pos"], Vector3.ZERO, "low-ready never dips ADS hold")
	var rest := FpvUpperLayers.pose_offset(0.0, -1.0)
	assert_eq(rest["pos"], Vector3.ZERO, "no layer = locomotion pose untouched")


# --- Live viewmodel wiring ---

func _make_vm() -> Array:
	var camera := Camera3D.new()
	add_child_autofree(camera)
	var movement := PlayerMovement.new()
	var shape := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.4
	cap.height = 1.8
	shape.shape = cap
	shape.position = Vector3(0.0, 0.9, 0.0)
	movement.add_child(shape)
	add_child_autofree(movement)
	var vm := TryHardsViewmodel.new()
	camera.add_child(vm)
	vm.setup(null, movement, FeelPreset.new(), camera)
	return [vm, movement, camera]


func test_viewmodel_low_ready_settles_and_lifts() -> void:
	var parts := _make_vm()
	var vm: TryHardsViewmodel = parts[0]
	var movement: PlayerMovement = parts[1]
	await wait_process_frames(5)
	# Drive manually (deterministic): idle 2 s -> low-ready on.
	movement.speed = 0.0
	for i in range(120):
		vm._process(STEP)
	assert_gt(vm._low_ready_w, 0.95, "idle hands settle to low-ready")
	assert_gt(vm.upper_layer_weights()["idle_low_ready"], 0.95)
	# Move: lifts out, no pop (spring), gone within ~1 s.
	movement.speed = 4.0
	var prev := vm._low_ready_w
	for i in range(60):
		vm._process(STEP)
		assert_lte(absf(vm._low_ready_w - prev), 0.05, "no one-frame pop leaving low-ready")
		prev = vm._low_ready_w
	assert_lt(vm._low_ready_w, 0.05, "locomotion lifts low-ready out")


func test_viewmodel_slide_melee_queues_until_contact() -> void:
	var parts := _make_vm()
	var vm: TryHardsViewmodel = parts[0]
	var movement: PlayerMovement = parts[1]
	await wait_process_frames(5)
	# Fake slide entry via the movement adapter vars the viewmodel
	# reads (is_sliding/slide_progress are derived; poke the timer
	# through the public slide entry if present, else set state).
	movement.current_pose = PlayerMovement.Pose.SLIDE
	movement._slide_timer = GameConfig.SLIDE_SECS # progress ~0
	assert_true(movement.is_sliding, "slide state forced via legacy adapter")
	vm.play_melee(0.4)
	assert_true(vm.is_melee_queued(), "knife queued in slide entry")
	assert_false(vm.is_melee_anim(), "no swing while legs dropping")
	# Advance to full slide/contact.
	movement._slide_timer = GameConfig.SLIDE_SECS * (1.0 - 0.6)
	vm._process(STEP)
	assert_false(vm.is_melee_queued(), "queue released at contact")
	assert_true(vm.is_melee_anim(), "swing fires at full slide")


func test_viewmodel_grip_socket_is_bone_attachment() -> void:
	var parts := _make_vm()
	var vm: TryHardsViewmodel = parts[0]
	await wait_process_frames(5)
	var sock := vm.grip_socket()
	assert_not_null(sock, "grip socket resolved on live viewmodel")
	assert_true(sock is BoneAttachment3D, "socket is BoneAttachment3D")
	assert_true(sock.bone_name in FpvUpperLayers.GRIP_BONE_CANDIDATES,
		"bound to a right-hand/weapon bone: " + sock.bone_name)
