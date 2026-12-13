## ADS aim wiring tests (BUILD 11, Stream K).
## The aimfix library (Stream G muzzle fix + Stream H rifle grip)
## existed but the game tree never played it: AdsLocomotion played
## weapon/ads_idle + weapon/ads_walk, and on UAL — where no weapon
## library is ever passed — the ADS branch was skipped entirely, so
## ADS showed the old grip (or nothing at all). Stream K wires
## aimfix/AimFixed into AdsLocomotion on the UAL rig (both blend
## points — no UAL aim-walk clip exists); the Cinevva path keeps its
## weapon/ads_idle + weapon/ads_walk points.
## Run headless (focused batch — the full suite hangs on net PvP wiring
## under contention):
##   godot --headless -s addons/gut/gut_cmdln.gd -gdir=res://.gut-batch-k \
##     -gjunit_xml_file=res://test/junit-ads-aim.xml -gexit
extends GutTest

const MAX_MUZZLE_DEG := 25.0
const MAX_L_TO_HANDGUARD := 0.06
const MIN_HANDS_SPREAD := 0.18
# Pistol-grip centre in hand space AFTER the 180 deg prop roll
# (same constant as test_rifle_grip.gd).
const GRIP_HAND := Vector3(0.0, -0.054, -0.001)

func _make_anim() -> CharacterAnimation:
	var rig_scene: PackedScene = load("res://assets/characters/character-ual-standard.glb")
	assert_not_null(rig_scene, "the rig GLB loads")
	var extra: AnimationLibrary = load("res://assets/characters/ual_library.tres") as AnimationLibrary
	assert_not_null(extra, "the extra library loads")
	# No weapon library on UAL — pass null; the ADS branch now comes
	# from aimfix, not weapon/.
	var anim := CharacterAnimation.new()
	add_child_autofree(anim)
	anim.setup(rig_scene, extra, null)
	# Pin the tree to the physics callback (test_blend_engine.gd
	# protocol): one 1/60 s update per physics_frame await.
	anim.anim_tree.process_callback = AnimationTree.ANIMATION_PROCESS_PHYSICS
	return anim

func _alive(anim: CharacterAnimation) -> AnimationNodeBlendTree:
	var life: AnimationNodeStateMachine = anim.anim_tree.tree_root as AnimationNodeStateMachine
	return life.get_node("Alive") as AnimationNodeBlendTree

func _ads_locomotion(anim: CharacterAnimation) -> AnimationNodeBlendSpace1D:
	var alive: AnimationNodeBlendTree = _alive(anim)
	assert_true(alive.has_node("AdsLocomotion"), "the AdsLocomotion node is in the tree")
	return alive.get_node("AdsLocomotion") as AnimationNodeBlendSpace1D

func _ads_point_clips(anim: CharacterAnimation) -> Array:
	var ads: AnimationNodeBlendSpace1D = _ads_locomotion(anim)
	var out := []
	for i in range(ads.get_blend_point_count()):
		var node: AnimationNodeAnimation = ads.get_blend_point_node(i) as AnimationNodeAnimation
		out.append([node.animation, ads.get_blend_point_position(i)])
	return out

func _bone_global(anim: CharacterAnimation, bone: String) -> Transform3D:
	return anim.skeleton.get_bone_global_pose(anim.skeleton.find_bone(bone))

func _dist_to_segment(p: Vector3, a: Vector3, b: Vector3) -> float:
	var ab: Vector3 = b - a
	var t: float = clampf((p - a).dot(ab) / ab.length_squared(), 0.0, 1.0)
	return p.distance_to(a + ab * t)

# --- UAL: both ADS points are the fixed aim clip, not weapon/ ---
func test_ads_uses_kevin_aim_on_ual_rig() -> void:
	var anim := _make_anim()
	assert_eq(anim.rig_profile(), CharacterAnimation.RigProfile.UAL, "the test rig is the UAL profile")
	assert_true(anim.anim_player.has_animation("aimfix/AimFixed"), "the fixed aim clip exists")
	assert_true(anim._has_ads, "the driver has an ADS branch on UAL")
	assert_true(_alive(anim).has_node("AdsBlend"), "the AdsBlend node is in the tree on UAL")
	var points: Array = _ads_point_clips(anim)
	assert_eq(points.size(), 2, "AdsLocomotion has two points")
	for pt in points:
		assert_eq(String(pt[0]), "kevin/kevin_rifle_aim", "ADS point plays the Kevin rifle aim clip, not %s" % String(pt[0]))
		assert_false(String(pt[0]).begins_with("weapon/"), "no ADS point feeds a weapon/ clip")
	var positions := [float(points[0][1]), float(points[1][1])]
	positions.sort()
	assert_almost_eq(positions[0], 0.0, 0.01, "ADS hold point sits at 0.0")
	assert_almost_eq(positions[1], CharacterAnimation.ADS_WALK_NATIVE, 0.01, "ADS walk point sits at the walk native (%.2f)" % CharacterAnimation.ADS_WALK_NATIVE)
	print("[ADS] UAL AdsLocomotion points: %s" % str(points))

# --- Cinevva: the weapon-library points are untouched ---
func test_ads_keeps_weapon_clips_on_cinevva_rig() -> void:
	var rig_scene: PackedScene = load("res://assets/characters/character-cinevva-wz-adjusted.glb")
	assert_not_null(rig_scene, "the Cinevva rig GLB loads")
	var weapon: AnimationLibrary = load("res://assets/characters/weapon_library.tres") as AnimationLibrary
	assert_not_null(weapon, "the weapon library loads")
	var anim := CharacterAnimation.new()
	add_child_autofree(anim)
	anim.setup(rig_scene, null, weapon)
	assert_eq(anim.rig_profile(), CharacterAnimation.RigProfile.CINEVVA, "the test rig is the Cinevva profile")
	assert_true(anim._has_ads, "the driver has an ADS branch on Cinevva")
	var points: Array = _ads_point_clips(anim)
	assert_eq(points.size(), 2, "AdsLocomotion has two points")
	assert_eq(String(points[0][0]), "weapon/ads_idle", "Cinevva ADS hold still plays weapon/ads_idle")
	assert_eq(String(points[1][0]), "weapon/ads_walk", "Cinevva ADS walk still plays weapon/ads_walk")
	assert_almost_eq(float(points[0][1]), 0.0, 0.01, "Cinevva ADS hold sits at 0.0")
	assert_almost_eq(float(points[1][1]), CharacterAnimation.ADS_WALK_NATIVE, 0.01, "Cinevva ADS walk sits at the walk native")
	print("[ADS] Cinevva AdsLocomotion points: %s" % str(points))

# --- Live ADS hold: the tree actually plays AimFixed — muzzle forward,
# both hands on the weapon (Stream G's bar + Stream H's bar, read off
# the live skeleton, not the clip) ---
func test_ads_hold_muzzle_forward_and_hands_on_weapon_live() -> void:
	var anim := _make_anim()
	anim.set_ads(true)
	for i in range(30):
		anim.drive_remote(0.0, CharacterAnimation.RemoteState.IDLE, true)
		await get_tree().physics_frame
	var amount: float = float(anim.anim_tree.get("parameters/Alive/AdsBlend/blend_amount"))
	var pos: float = float(anim.anim_tree.get("parameters/Alive/AdsLocomotion/blend_position"))
	print("[ADS] live hold: AdsBlend=%.2f AdsLocomotion pos=%.2f" % [amount, pos])
	assert_almost_eq(amount, 1.0, 0.05, "the ADS blend converges to 1.0 (got %.2f)" % amount)
	assert_almost_eq(pos, 0.0, 0.05, "standing ADS sits on the hold point (got %.2f)" % pos)
	# Muzzle: hand_r live basis * +Z vs skeleton forward (+Z) — the
	# same definition as CharacterAnimation.muzzle_angle_deg, read off
	# the driven tree instead of the clip. (The UAL prop roll is about
	# +Z, so it preserves the muzzle direction.)
	var hr: Transform3D = _bone_global(anim, "hand_r")
	var muzzle: Vector3 = (hr.basis * Vector3(0, 0, 1)).normalized()
	var muzz_deg: float = rad_to_deg(muzzle.angle_to(Vector3(0, 0, 1)))
	var hl: Transform3D = _bone_global(anim, "hand_l")
	var seg_a: Vector3 = hr * CharacterAnimation.GRIP_FORE_REAR_LOCAL
	var seg_b: Vector3 = hr * CharacterAnimation.GRIP_FORE_MID_LOCAL
	var d_l: float = _dist_to_segment(hl.origin, seg_a, seg_b)
	var spread: float = hr.origin.distance_to(hl.origin)
	print("[ADS] live hold: muzz=%.1f deg L->guard=%.3f spread=%.3f handR=(%.2f, %.2f, %.2f)" % [muzz_deg, d_l, spread, hr.origin.x, hr.origin.y, hr.origin.z])
	assert_lt(muzz_deg, MAX_MUZZLE_DEG, "live ADS hold muzzle within %.0f deg of forward (got %.1f)" % [MAX_MUZZLE_DEG, muzz_deg])
	assert_lt(d_l, MAX_L_TO_HANDGUARD, "live ADS hold left hand on the handguard (got %.3f)" % d_l)
	assert_gt(spread, MIN_HANDS_SPREAD, "live ADS hold hands not bunched (spread %.3f)" % spread)
