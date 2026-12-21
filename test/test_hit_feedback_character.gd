## Character hit-reaction tests — zone-scaled flesh feedback +
## additive flinch nudge on the target body (bot / remote puppet).
## The reaction hooks the existing hit_spark signature: flesh hits
## spawn a pooled billboard pop at the hit point and nudge the
## target's CharacterAnimation (additive Layer C envelope, no clip,
## no new state). Remote puppets never apply damage locally, so
## this is their only visible hit reaction; bots/local also flinch
## via apply_damage and trigger_flinch restarts, never stacks.
extends GutTest

const STEP := 1.0 / 60.0

var _fx: EffectsManager


func before_each() -> void:
	_fx = EffectsManager.new()
	add_child_autofree(_fx)


func after_each() -> void:
	_fx = null


func _step(frames: int) -> void:
	for i in range(frames):
		_fx._process(STEP)


func _live_spark() -> CPUParticles3D:
	for s in _fx.find_children("HitSpark*", "CPUParticles3D", true, false):
		if (s as CPUParticles3D).emitting:
			return s
	return null


func _live_flash() -> MeshInstance3D:
	for f in _fx.find_children("HitFlash*", "MeshInstance3D", true, false):
		if (f as MeshInstance3D).visible:
			return f
	return null


# --- Zone table: head > torso > limb, old callers derive head/torso ---

func test_zone_scale_and_strength_ordering() -> void:
	assert_gt(EffectsManager.hit_zone_scale("head", false),
		EffectsManager.hit_zone_scale("chest", false),
		"head visual scale beats torso")
	assert_gt(EffectsManager.hit_zone_scale("chest", false),
		EffectsManager.hit_zone_scale("thigh", false),
		"torso visual scale beats limb")
	assert_gt(EffectsManager.hit_flinch_strength("head", false),
		EffectsManager.hit_flinch_strength("torso", false),
		"head flinch beats torso flinch")
	assert_gt(EffectsManager.hit_flinch_strength("torso", false),
		EffectsManager.hit_flinch_strength("calf", false),
		"torso flinch beats limb flinch")
	# No zone passed (existing player_combat call sites): the
	# headshot flag alone still separates head from torso.
	assert_eq(EffectsManager.hit_reaction_zone("", true), "head")
	assert_eq(EffectsManager.hit_reaction_zone("", false), "torso")
	assert_eq(EffectsManager.hit_reaction_zone("bogus", true), "head",
		"unknown zone falls back to the headshot flag")


# --- Flesh burst is zone-scaled inside the existing particle budget ---

func test_head_hit_bigger_than_torso_hit() -> void:
	_fx.hit_spark(Vector3(0, 1.65, -3), Vector3.BACK, true, true)
	var head := _live_spark()
	assert_not_null(head, "head burst emitting")
	var head_amount: int = head.amount
	var head_size: float = head.scale_amount_max
	var head_speed: float = head.initial_velocity_max
	assert_eq(_fx.last_hit_reaction["zone"], "head")
	assert_eq(_fx.active_hit_flashes(), 1, "billboard pop at the hit point")
	var flash := _live_flash()
	assert_not_null(flash, "hit flash visible")
	assert_almost_eq(flash.global_position.z, -2.96, 0.001,
		"flash sits just off the hit surface along the normal")
	var head_flash_scale: float = flash.scale.x
	var head_flash_red: float = \
		(flash.material_override as StandardMaterial3D).albedo_color.r
	_step(60) # expire burst + flash
	assert_eq(_fx.active_hit_flashes(), 0, "flash retires itself")
	assert_false(flash.visible, "flash hidden after its life")
	assert_eq(flash.process_mode, Node.PROCESS_MODE_DISABLED,
		"retired flash is process-disabled (pooled inert)")

	_fx.hit_spark(Vector3(0, 1.3, -3), Vector3.BACK, true, false)
	var torso := _live_spark()
	assert_not_null(torso, "torso burst emitting")
	assert_eq(_fx.last_hit_reaction["zone"], "torso")
	assert_gt(head_amount, torso.amount,
		"head burst uses more particles than torso")
	assert_gt(head_size, torso.scale_amount_max,
		"head particles bigger than torso particles")
	assert_gt(head_speed, torso.initial_velocity_max,
		"head particles faster than torso particles")
	assert_lte(head_amount, EffectsManager.MAX_SPARK_PARTICLES,
		"head burst still inside the per-burst particle cap")
	var torso_flash := _live_flash()
	assert_not_null(torso_flash, "torso flash visible")
	assert_gt(head_flash_scale, torso_flash.scale.x,
		"head billboard pop bigger than torso pop")
	assert_gt(head_flash_red,
		(torso_flash.material_override as StandardMaterial3D).albedo_color.r,
		"head pop brighter red than torso pop")


func test_limb_zone_scales_down_and_wall_restores_budget() -> void:
	_fx.hit_spark(Vector3(0, 0.6, -3), Vector3.BACK, true, false, null, "thigh")
	assert_eq(_fx.last_hit_reaction["zone"], "thigh")
	assert_almost_eq(float(_fx.last_hit_reaction["strength"]), 0.5, 0.001,
		"limb nudge is a twitch, not a jolt")
	var limb_amount: int = _live_spark().amount
	_step(60)
	# Same pool slot, wall hit: full profile amount restored, and
	# no billboard pop / nudge for non-flesh.
	_fx.hit_spark(Vector3(0, 1, -3), Vector3.BACK, false, false)
	assert_eq(_fx.active_hit_flashes(), 0, "wall hit spawns no flesh pop")
	assert_gt(_live_spark().amount, limb_amount,
		"wall spark amount restored to the profile budget")


# --- Flinch nudge: explicit target, then nearest-body fallback ---

func test_explicit_target_gets_additive_nudge_no_clip() -> void:
	var anim := CharacterAnimation.new()
	anim.position = Vector3(20, 0, 20) # far: only the explicit ref can hit it
	add_child_autofree(anim)
	_fx.hit_spark(Vector3(0, 1.65, -3), Vector3.BACK, true, true, anim)
	assert_true(bool(_fx.last_hit_reaction["nudged"]),
		"explicit target nudged same frame as the burst")
	assert_almost_eq(anim.last_hit_nudge_strength, 1.4, 0.001,
		"headshot nudge strength is the head value")
	assert_almost_eq(anim._hit_cooldown, 0.0, 0.001,
		"nudge spends no HitShot clip cooldown (additive only)")


func test_fallback_resolves_nearest_registered_body() -> void:
	var anim := CharacterAnimation.new()
	anim.position = Vector3(2, 0, -3)
	add_child_autofree(anim)
	assert_true(anim.is_in_group("character_anim"),
		"CharacterAnimation registers for hit-reaction resolution")
	# Torso hit on that body, no target passed (today's call sites).
	_fx.hit_spark(Vector3(2.1, 1.3, -3), Vector3.BACK, true, false)
	assert_true(bool(_fx.last_hit_reaction["nudged"]),
		"nearest body axis within 0.55 m is nudged without wiring")
	assert_almost_eq(anim.last_hit_nudge_strength, 0.85, 0.001,
		"torso nudge strength is the torso value")
	# A flesh hit nowhere near any body nudges nobody.
	_fx.hit_spark(Vector3(-9, 1.3, 9), Vector3.BACK, true, false)
	assert_false(bool(_fx.last_hit_reaction["nudged"]),
		"no body near the hit point = no nudge, no guess")


func test_dead_body_is_not_nudged() -> void:
	var anim := CharacterAnimation.new()
	add_child_autofree(anim)
	anim._dead_latch = true
	assert_false(anim.play_hit_nudge(1.4), "dead latch refuses the nudge")
	assert_almost_eq(anim.last_hit_nudge_strength, 0.0, 0.001)


# --- Pool contract: capped, billboard, Compatibility-safe ---

func test_hit_flash_pool_capped_and_billboard() -> void:
	var allocated: int = _fx.allocated_nodes
	for i in range(EffectsManager.HIT_FLASH_POOL_SIZE + 6):
		_fx.hit_spark(Vector3(i * 0.1, 1.3, -3), Vector3.BACK, true, i % 2 == 0)
	assert_lte(_fx.active_hit_flashes(), EffectsManager.HIT_FLASH_POOL_SIZE,
		"rapid flesh hits reuse the flash pool")
	assert_eq(_fx.pool_sizes()["hit_flash"], EffectsManager.HIT_FLASH_POOL_SIZE)
	assert_eq(_fx.allocated_nodes, allocated,
		"no allocation during sustained flesh hits")
	assert_eq(_fx.gpu_particles_count(), 0,
		"no GPUParticles3D (Compatibility renderer rule)")
	for f in _fx.find_children("HitFlash*", "MeshInstance3D", true, false):
		var node := f as MeshInstance3D
		var mat := node.material_override as StandardMaterial3D
		assert_eq(mat.billboard_mode, BaseMaterial3D.BILLBOARD_ENABLED,
			"%s is a camera-facing billboard" % node.name)
		assert_eq(node.cast_shadow,
			GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,
			"%s never casts a shadow" % node.name)
	_step(60)
	assert_eq(_fx.active_effect_count(), 0,
		"every burst + pop cleans itself up")
	assert_false(_fx.is_processing(), "manager sleeps again once idle")
