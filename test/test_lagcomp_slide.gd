## Lag-comp rewind slide/dive/prone matrix (audit 2026-12-20,
## anim-parallel/lagcomp-slide/AUDIT.md): G1 dive stance, G2
## stance-aware no-capsule fallback, G3 stance hit-point gate,
## G4 stance-mismatch segments recorded as [].
##
## Geometry mirrors the phase-9 duel, low-cover variant: shooter
## eye (0,1.6,0), target lane z=-10, low wall top y=0.9 spanning
## x -0.8..0.4 at z=-5. Target moves exposed x=1.0 -> covered
## x=0 over 200 ms in each state, with synthetic chest capsules at
## stance heights (prone y~0.35, slide y~0.55, dive y~0.8).
##
## Self-contained for sparse-checkout worktrees (no assets/ or
## resources/): registry entries are inserted directly (no rig
## puppet), the stock gun is a synthetic GunData (penetration 0),
## and history samples are recorded with synthetic segments.
extends GutTest

## Puppet hitbox stand-in for G4: stance + segments without a rig.
class FakeHitboxes:
	extends Hitboxes
	var fake_stance := PlayerSnapshot.Stance.STAND
	var fake_segments: Array = []

	func stance() -> int:
		return fake_stance

	func capsule_segments() -> Array:
		return fake_segments.duplicate(true)

var _net: TryHardsNetManager = null
var _gun: GunData = null

const EYE := Vector3(0.0, 1.6, 0.0)
const SLIDE_Y := 0.55
const PRONE_Y := 0.35
const DIVE_Y := 0.8

func before_each() -> void:
	_net = TryHardsNetManager.new()
	add_child_autofree(_net)
	_gun = GunData.new()
	_gun.base_damage = 10.0
	_gun.penetration_depth_m = 0.0

func after_each() -> void:
	if _net != null:
		_net.stop_match()
		_net = null

func _entry(peer_id: int) -> Dictionary:
	return {
		"peer_id": peer_id, "name": "P%d" % peer_id,
		"position": Vector3.ZERO, "yaw": 0.0, "pitch": 0.0,
		"health": GameConfig.MAX_HEALTH, "kills": 0,
		"armor": 0.0, "plates": 0, "downed": false, "bleed_left": 0.0,
		"last_damage_msec": -100000, "last_attacker": 0,
		"revive_progress": 0.0, "revive_by": 0,
		"revive_heartbeat_msec": -100000,
		"last_plate_msec": -100000, "team": 1,
		"weapon_kind": WeaponDefs.WeaponKind.AK,
		"has_validated_position": false, "position_reset": true,
		"validated_msec": 0,
		"move_credit_m": TryHardsNetManager._move_credit_cap(),
		"rise_credit_m": TryHardsNetManager._rise_credit_cap(),
		"fall_credit_m": TryHardsNetManager._fall_credit_cap(),
		"pending_respawn_position": null,
		"grenade_available": true,
		"equipment_kind": -1, "equipment_count": 0,
		"movement_state": -1, "move_dir": Vector2.ZERO, "speed": -1.0,
		"boost_started_msec": -1, "non_boost_since_msec": -1,
	}

## Host + shooter 7 at origin, target 8 covered at (0,0,-10),
## low wall top y=0.9. Target history cleared for direct records.
func _setup_duel() -> void:
	assert_eq(_net.host_match("Host"), OK, "host first")
	_net._stock_guns[WeaponDefs.WeaponKind.AK] = _gun
	_net._players[7] = _entry(7)
	_net._players[8] = _entry(8)
	var wall := StaticBody3D.new()
	wall.collision_layer = 1
	wall.collision_mask = 0
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1.2, 0.9, 0.4) # x -0.8..0.4, top y=0.9
	shape.shape = box
	wall.add_child(shape)
	add_child_autofree(wall)
	wall.global_position = Vector3(-0.2, 0.45, -5.0)
	_net._update_registry_state(7, Vector3.ZERO, 0.0, 0.0,
		WeaponDefs.WeaponKind.AK, -1, Vector2.ZERO, -1.0, 100000)
	_net._update_registry_state(8, Vector3(0.0, 0.0, -10.0), 0.0, 0.0,
		WeaponDefs.WeaponKind.AK, -1, Vector2.ZERO, -1.0, 100000)
	_net._lag.forget(8)
	await get_tree().physics_frame
	await get_tree().physics_frame
	await get_tree().process_frame

func _record_one(msec: int, x: float, move_state: int,
		chest_y: float, with_segments: bool) -> void:
	var segments: Array = []
	if with_segments:
		segments = [{"zone": "chest", "bone": "spine_03",
			"a": Vector3(x, chest_y - 0.15, -10.0),
			"b": Vector3(x, chest_y + 0.15, -10.0),
			"radius": 0.18}]
	_net._lag.record(8, msec, Vector3(x, 0.0, -10.0), 0.0, 0.0,
		move_state, PlayerSync.stance_for_state(move_state), segments)

## Exposed x=1.0 at t=100000 -> covered x=0 at t=100200, stays.
func _record_to_cover(move_state: int, chest_y: float,
		with_segments: bool) -> void:
	var xs := [1.0, 0.75, 0.5, 0.25, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
	for i in xs.size():
		_record_one(100000 + i * 50, xs[i], move_state, chest_y,
			with_segments)

func _record_covered(move_state: int, chest_y: float,
		with_segments: bool) -> void:
	for i in range(10):
		_record_one(100000 + i * 50, 0.0, move_state, chest_y,
			with_segments)

func _validate(hit: Vector3, ping_msec: float,
		now_msec: int) -> Dictionary:
	return _net.validate_damage_request(8, 10.0, false, 7,
		{"kind": "gun", "origin": EYE, "hit_position": hit,
			"zone": "torso", "ping_msec": ping_msec,
			"shot_age_msec": 0.0}, now_msec)

func _direct_ray(hit: Vector3, sample: Dictionary) -> Dictionary:
	var space := _net._players_root.get_world_3d().direct_space_state
	return ShotPipeline.validate_rewound_ray(space, EYE, hit,
		sample, [], _gun)

# Case 1: clamp re-asserted.
func test_case1_plan_rewind_clamps_to_200ms() -> void:
	var plan := LagCompensation.plan_rewind(100000, 800.0, -1.0, 0.0, -1)
	assert_true(bool(plan["ok"]))
	assert_eq(int(plan["rewind_msec"]), 200, "800ms ping clamps to bound")

# Case 2: slide/prone/dive exposed->covered, ping 100 at covered
# time, ray at stance height to the exposed pose: ACCEPT, 200 ms.
func test_case2_low_stance_exposed_rewind_accepted() -> void:
	await _setup_duel()
	var cases := [
		[CharacterAnimation.RemoteState.SLIDE, SLIDE_Y, "slide"],
		[CharacterAnimation.RemoteState.PRONE, PRONE_Y, "prone"],
		[CharacterAnimation.RemoteState.DIVE, DIVE_Y, "dive"],
	]
	for c in cases:
		_net._lag.forget(8)
		_record_to_cover(int(c[0]), float(c[1]), true)
		var verdict := _validate(
			Vector3(1.0, float(c[1]), -10.0), 100.0, 100200)
		assert_true(bool(verdict["ok"]),
			"%s rewound exposed hit passes: %s" % [c[2], verdict["reason"]])
		assert_eq(int(verdict.get("rewind_msec", 0)), 200,
			"%s rewind is the full bound" % c[2])
		assert_eq(String(verdict["zone"]), "chest")

# Case 3: same claim 250 ms later, ping 800 clamped: the covered
# pose is sampled and the exposed-pose ray rejects, every stance.
func test_case3_low_stance_beyond_bound_rejected() -> void:
	await _setup_duel()
	var cases := [
		[CharacterAnimation.RemoteState.SLIDE, SLIDE_Y, "slide"],
		[CharacterAnimation.RemoteState.PRONE, PRONE_Y, "prone"],
		[CharacterAnimation.RemoteState.DIVE, DIVE_Y, "dive"],
	]
	for c in cases:
		_net._lag.forget(8)
		_record_to_cover(int(c[0]), float(c[1]), true)
		var verdict := _validate(
			Vector3(1.0, float(c[1]), -10.0), 800.0, 100450)
		assert_false(bool(verdict["ok"]),
			"%s beyond-bound claim rejects" % c[2])
		assert_eq(String(verdict["reason"]),
			"rewound_ray_misses_target", "%s covered pose sampled" % c[2])

# Case 4 (G2): prone behind low cover, no capsules recorded, ray
# y=1.3 over the cover: REJECT (standing fallback accepted today).
# A ray at prone height still accepts through the fallback.
func test_case4_prone_no_capsules_over_cover_rejected() -> void:
	await _setup_duel()
	_record_covered(CharacterAnimation.RemoteState.PRONE, PRONE_Y, false)
	var sample := _net._lag.sample_at(8, 100000)
	assert_eq((sample["hitboxes"] as Array).size(), 0)
	var ray := _direct_ray(Vector3(0.0, 1.3, -10.0), sample)
	assert_false(bool(ray["ok"]), "y=1.3 ray misses prone axis")
	assert_eq(String(ray["reason"]), "rewound_ray_misses_target")
	var verdict := _validate(Vector3(0.0, 1.3, -10.0), 100.0, 100200)
	assert_false(bool(verdict["ok"]), "integration claim rejects")
	ray = _direct_ray(Vector3(0.0, PRONE_Y, -10.0), sample)
	assert_true(bool(ray["ok"]),
		"prone-height ray accepts via fallback: %s" % ray["reason"])
	assert_eq(String(ray["zone"]), "torso",
		"chest-height prone ray is not a fake headshot")

# Case 5 (G2): slide behind low cover, segments=[]: y=1.3 over
# cover REJECT; low ray into the cover REJECT occluded; exposed
# slide at y=0.55 rewound ACCEPT. (Occlusion ray is y=0.1, not
# the audit's 0.55: from a 1.6 m eye a ray to y=0.55 at z=-10
# crosses the z=-5 wall plane at y=1.075 and clears the 0.9 top,
# so it cannot be the occluded case; y=0.1 crosses at y=0.88.)
func test_case5_slide_no_capsules_fallback() -> void:
	await _setup_duel()
	_record_covered(CharacterAnimation.RemoteState.SLIDE, SLIDE_Y, false)
	var sample := _net._lag.sample_at(8, 100000)
	var ray := _direct_ray(Vector3(0.0, 1.3, -10.0), sample)
	assert_false(bool(ray["ok"]), "y=1.3 ray misses slide axis")
	var verdict := _validate(Vector3(0.0, 0.1, -10.0), 100.0, 100200)
	assert_false(bool(verdict["ok"]), "low ray into cover rejects")
	assert_eq(String(verdict["reason"]), "occluded")
	_net._lag.forget(8)
	_record_to_cover(CharacterAnimation.RemoteState.SLIDE, SLIDE_Y, false)
	verdict = _validate(Vector3(1.0, SLIDE_Y, -10.0), 100.0, 100200)
	assert_true(bool(verdict["ok"]),
		"exposed slide fallback rewound accepts: %s" % verdict["reason"])
	assert_eq(int(verdict.get("rewind_msec", 0)), 200)

# Case 6 (G1): dive stance is PRONE, capsule scale 0.82, recorded
# dive samples carry PRONE; legacy STAND+dive still profiles prone.
func test_case6_dive_stance_is_prone() -> void:
	assert_eq(PlayerSync.stance_for_state(
		CharacterAnimation.RemoteState.DIVE),
		PlayerSnapshot.Stance.PRONE, "DIVE -> PRONE stance")
	assert_almost_eq(float(Hitboxes.STANCE_SCALE[
		PlayerSync.stance_for_state(
			CharacterAnimation.RemoteState.DIVE)]), 0.82, 0.001,
		"dive capsule scale is the prone 0.82")
	assert_eq(ShotPipeline.effective_stance(
		PlayerSnapshot.Stance.STAND,
		CharacterAnimation.RemoteState.DIVE),
		PlayerSnapshot.Stance.PRONE, "legacy dive sample profiles prone")
	assert_almost_eq(ShotPipeline.stance_axis_profile(
		PlayerSnapshot.Stance.CROUCH).y, 1.25, 0.001,
		"crouch axis top")
	await _setup_duel()
	_net._update_registry_state(8, Vector3(0.0, 0.0, -10.0), 0.0, 0.0,
		WeaponDefs.WeaponKind.AK,
		CharacterAnimation.RemoteState.DIVE, Vector2.ZERO, 8.0, 100000)
	var sample := _net._lag.sample_at(8, 100000)
	assert_eq(int(sample["stance"]), PlayerSnapshot.Stance.PRONE,
		"recorded dive sample carries PRONE stance")

# Case 7 (G4): validated SLIDE + puppet still STAND -> recorded
# segments []; stance-aware fallback then accepts the exposed
# slide-height ray and rejects the y=1.3 over-cover ray.
func test_case7_transition_hybrid_records_no_segments() -> void:
	await _setup_duel()
	var sync := PlayerSync.new()
	sync.peer_id = 8
	sync.is_local = true # logic-only: no rig build in sparse tree
	sync.name = "8"
	_net._players_root.add_child(sync)
	sync.global_position = Vector3(1.0, 0.0, -10.0)
	var fake := FakeHitboxes.new()
	autofree(fake)
	fake.fake_stance = PlayerSnapshot.Stance.STAND
	fake.fake_segments = [{"zone": "chest", "bone": "spine_03",
		"a": Vector3(1.0, 1.05, -10.0), "b": Vector3(1.0, 1.35, -10.0),
		"radius": 0.20}]
	var wm := WorldModel.new()
	autofree(wm)
	wm.hitboxes = fake
	sync.world_model = wm
	var segments := _net._hitbox_segments_of(8,
		Vector3(1.0, 0.0, -10.0), PlayerSnapshot.Stance.SLIDE)
	assert_eq(segments.size(), 0,
		"stance mismatch records [] (no standing hybrid pose)")
	segments = _net._hitbox_segments_of(8,
		Vector3(1.0, 0.0, -10.0), PlayerSnapshot.Stance.STAND)
	assert_eq(segments.size(), 1, "matching stance records segments")
	# The [] sample the mismatch produces, judged by the G2 fallback:
	_record_to_cover(CharacterAnimation.RemoteState.SLIDE, SLIDE_Y, false)
	var verdict := _validate(Vector3(1.0, SLIDE_Y, -10.0), 100.0, 100200)
	assert_true(bool(verdict["ok"]),
		"fallback accepts exposed slide ray: %s" % verdict["reason"])
	verdict = _validate(Vector3(0.0, 1.3, -10.0), 100.0, 100400)
	assert_false(bool(verdict["ok"]),
		"fallback rejects y=1.3 over-cover ray vs covered slide")

# Case 8 (G3): prone sample, hit point at target.y + 1.8 rejects
# at the stance gate even though capsules exist.
func test_case8_prone_hit_point_gate() -> void:
	await _setup_duel()
	_record_covered(CharacterAnimation.RemoteState.PRONE, PRONE_Y, true)
	var verdict := _validate(Vector3(0.0, 1.8, -10.0), 100.0, 100200)
	assert_false(bool(verdict["ok"]))
	assert_eq(String(verdict["reason"]), "hit_point_not_on_target")
	# Standing-height cap sanity: prone cap is axis top + slack.
	assert_almost_eq(ShotPipeline.stance_hit_cap_y(
		PlayerSnapshot.Stance.PRONE), 1.05, 0.001)
	assert_almost_eq(ShotPipeline.stance_hit_cap_y(
		PlayerSnapshot.Stance.STAND), 2.15, 0.001)

# Case 9: respawn break mid-slide: no rewind into the pre-death
# exposed slide pose.
func test_case9_respawn_break_mid_slide() -> void:
	await _setup_duel()
	_record_to_cover(CharacterAnimation.RemoteState.SLIDE, SLIDE_Y, true)
	(_net._players[8] as Dictionary)["health"] = 0.0
	assert_true(_net._handle_respawned(8, 100300))
	assert_true(_net._lag.sample_at(8, 100000).is_empty(),
		"pre-death slide pose unreachable")
	var verdict := _validate(Vector3(1.0, SLIDE_Y, -10.0), 100.0, 100350)
	assert_false(bool(verdict["ok"]),
		"no rewind through respawn into slide pose: %s" % verdict["reason"])
