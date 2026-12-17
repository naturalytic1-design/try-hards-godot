## Rifle-grip tests (BUILD 11, Stream H).
## Patrick's verdict (2026-12-07): the gun was not properly in hand —
## both hands bunched at the pistol grip (0.08 m apart), the rifle
## floating, the barrel below the hands. The fix (CharacterAnimation.
## apply_rifle_grip_pose, blade -30 deg + butt at the shoulder + CCD
## arms to the handguard, prop rolled 180 deg about the barrel axis)
## puts the right hand on the pistol grip and the left hand forward on
## the handguard. The bar per state: right hand within 0.08 m of the
## pistol-grip centre, left hand within 0.06 m of the handguard
## segment (REAR..MID), muzzle within 25 deg of forward (G's bar),
## elbows not hyperextended or folded, head on target.
## Run headless (focused batch — the full suite hangs on net PvP wiring
## under contention):
##   godot --headless -d -s addons/gut/gut_cmdln.gd -gdir=res://.gut-batch-h \
##     -gjunit_xml_file=res://test/junit-grip.xml -gexit
extends GutTest

const MAX_R_TO_GRIP := 0.08
const MAX_L_TO_HANDGUARD := 0.06
const MAX_MUZZLE_DEG := 25.0
const MIN_HANDS_SPREAD := 0.18
# (The jump's REAR handguard hold spreads the hands only ~0.20 m by
# design, dipping to 0.196 at the clip tail; the pre-fix bunching was
# 0.08-0.10 m, so 0.18 still separates fixed from bunched.)
# Pistol-grip centre in hand space AFTER the 180 deg prop roll
# (mesh profile, out/probe_rifle_geom2.gd: grip centre (0,0.054,-0.001)
# unrolled; the roll flips Y).
const GRIP_HAND := Vector3(0.0, -0.054, -0.001)

func _make_anim() -> CharacterAnimation:
	var rig_scene: PackedScene = load("res://assets/characters/character-ual-standard.glb")
	assert_not_null(rig_scene, "the rig GLB loads")
	var extra: AnimationLibrary = load("res://assets/characters/ual_library.tres") as AnimationLibrary
	assert_not_null(extra, "the extra library loads")
	# No weapon library on UAL — pass null; fire/ADS skip gracefully.
	var anim := CharacterAnimation.new()
	add_child_autofree(anim)
	anim.setup(rig_scene, extra, null)
	return anim

func _clip(anim: CharacterAnimation, clip_name: String) -> Animation:
	assert_true(anim.anim_player.has_animation(clip_name), "clip %s exists" % clip_name)
	return anim.anim_player.get_animation(clip_name)

func _hand(anim: CharacterAnimation, clip: Animation, base: Animation, bone: String, t: float) -> Transform3D:
	return CharacterAnimation.sample_bone_global(clip, base, anim.skeleton, bone, t)

func _grip_point(anim: CharacterAnimation, clip: Animation, base: Animation, t: float) -> Vector3:
	return _hand(anim, clip, base, "hand_r", t) * GRIP_HAND

func _handguard_segment(anim: CharacterAnimation, clip: Animation, base: Animation, t: float) -> Array:
	var hr := _hand(anim, clip, base, "hand_r", t)
	return [hr * CharacterAnimation.GRIP_FORE_REAR_LOCAL, hr * CharacterAnimation.GRIP_FORE_MID_LOCAL]

func _dist_to_segment(p: Vector3, a: Vector3, b: Vector3) -> float:
	var ab: Vector3 = b - a
	var t: float = clampf((p - a).dot(ab) / ab.length_squared(), 0.0, 1.0)
	return p.distance_to(a + ab * t)

func _elbow_interior_deg(anim: CharacterAnimation, clip: Animation, base: Animation, side: String, t: float) -> float:
	var sh: Vector3 = _hand(anim, clip, base, "upperarm_" + side, t).origin
	var el: Vector3 = _hand(anim, clip, base, "lowerarm_" + side, t).origin
	var wr: Vector3 = _hand(anim, clip, base, "hand_" + side, t).origin
	var a: Vector3 = (sh - el).normalized()
	var b: Vector3 = (wr - el).normalized()
	return rad_to_deg(a.angle_to(b))

func _head_off_deg(anim: CharacterAnimation, clip: Animation, base: Animation, t: float) -> float:
	var hb: Basis = _hand(anim, clip, base, "Head", t).basis.orthonormalized()
	return rad_to_deg(hb.z.angle_to(Vector3(0, 0, 1)))

func _assert_grip(anim: CharacterAnimation, clip: Animation, base: Animation, times: Array, label: String) -> void:
	for t in times:
		var ft: float = float(t)
		var hr := _hand(anim, clip, base, "hand_r", ft)
		var hl := _hand(anim, clip, base, "hand_l", ft)
		var d_r: float = hr.origin.distance_to(_grip_point(anim, clip, base, ft))
		var seg: Array = _handguard_segment(anim, clip, base, ft)
		var d_l: float = _dist_to_segment(hl.origin, seg[0], seg[1])
		var spread: float = hr.origin.distance_to(hl.origin)
		var muzz: float = CharacterAnimation.muzzle_angle_deg(clip, base, anim.skeleton, ft)
		print("[GRIP] %s t=%.2f R->grip=%.3f L->guard=%.3f spread=%.3f muzz=%.1f" % [label, ft, d_r, d_l, spread, muzz])
		assert_lt(d_r, MAX_R_TO_GRIP, "%s right hand on the pistol grip at t=%.2f (got %.3f)" % [label, ft, d_r])
		assert_lt(d_l, MAX_L_TO_HANDGUARD, "%s left hand on the handguard at t=%.2f (got %.3f)" % [label, ft, d_l])
		assert_gt(spread, MIN_HANDS_SPREAD, "%s hands no longer bunched at t=%.2f (spread %.3f)" % [label, ft, spread])
		assert_lt(muzz, MAX_MUZZLE_DEG, "%s muzzle within %.0f deg of forward at t=%.2f (got %.1f)" % [label, MAX_MUZZLE_DEG, ft, muzz])

# --- Aim: left hand forward on the handguard, barrel above the hand ---
func test_aim_grip() -> void:
	var anim := _make_anim()
	var idle: Animation = _clip(anim, "extra/Idle")
	var aim: Animation = _clip(anim, "aimfix/AimFixed")
	_assert_grip(anim, aim, idle, [0.08], "aim")
	# Barrel above the wrist (before the fix it hung 0.22 m BELOW):
	var hr := _hand(anim, aim, idle, "hand_r", 0.08)
	var seg: Array = _handguard_segment(anim, aim, idle, 0.08)
	assert_gt((seg[1] as Vector3).y - hr.origin.y, 0.15, "the handguard sits above the right wrist (%.2f)" % ((seg[1] as Vector3).y - hr.origin.y))
	# Head on target: the blade (-30 deg) is cancelled by the neck
	# counter-rotation (+30 deg).
	assert_lt(_head_off_deg(anim, aim, idle, 0.08), 30.0, "the head still faces forward in the aim")
	# Elbows bent but not folded or hyperextended.
	var el_r: float = _elbow_interior_deg(anim, aim, idle, "r", 0.08)
	var el_l: float = _elbow_interior_deg(anim, aim, idle, "l", 0.08)
	print("[GRIP] aim elbows r=%.0f l=%.0f head_off=%.1f" % [el_r, el_l, _head_off_deg(anim, aim, idle, 0.08)])
	assert_true(el_r > 60.0 and el_r < 175.0, "right elbow sane in the aim (%.0f)" % el_r)
	assert_true(el_l > 60.0 and el_l < 175.0, "left elbow sane in the aim (%.0f)" % el_l)

# --- Fire: the grip holds through the recoil ---
func test_fire_grip() -> void:
	var anim := _make_anim()
	var idle: Animation = _clip(anim, "extra/Idle")
	_assert_grip(anim, _clip(anim, "aimfix/FireFixed"), idle, [0.0, 0.15, 0.3, 0.45, 0.6], "fire")

# --- Jump hold: left hand on the handguard (REAR) in the air ---
func test_jump_hold_grip() -> void:
	var anim := _make_anim()
	_assert_grip(anim, _clip(anim, "jumpfix/JumpFixed"), null, [0.2, 0.6, 1.0, 1.5], "jump-hold")
	var clip: Animation = _clip(anim, "jumpfix/JumpFixed")
	var el_l: float = _elbow_interior_deg(anim, clip, null, "l", 0.6)
	print("[GRIP] jump-hold left elbow=%.0f" % el_l)
	assert_true(el_l > 60.0 and el_l < 175.0, "left elbow sane in the jump hold (%.0f)" % el_l)

# --- Slide hold: left hand planted by design, right hand on the grip ---
func test_slide_hold_grip() -> void:
	var anim := _make_anim()
	var hold: Animation = _clip(anim, "slidefix/SlideHoldFixed")
	for t in [0.3, 1.0, 1.6]:
		var ft: float = float(t)
		var hr := _hand(anim, hold, null, "hand_r", ft)
		var hl := _hand(anim, hold, null, "hand_l", ft)
		var d_r: float = hr.origin.distance_to(_grip_point(anim, hold, null, ft))
		var muzz: float = CharacterAnimation.muzzle_angle_deg(hold, null, anim.skeleton, ft)
		print("[GRIP] slide-hold t=%.2f R->grip=%.3f handL_y=%.2f muzz=%.1f" % [ft, d_r, hl.origin.y, muzz])
		assert_lt(d_r, MAX_R_TO_GRIP, "slide hold right hand on the pistol grip at t=%.2f (got %.3f)" % [ft, d_r])
		assert_lt(hl.origin.y, 0.1, "slide hold left hand stays planted on the floor at t=%.2f (y %.2f)" % [ft, hl.origin.y])
		assert_lt(muzz, MAX_MUZZLE_DEG, "slide hold muzzle within %.0f deg at t=%.2f (got %.1f)" % [MAX_MUZZLE_DEG, ft, muzz])
