## Footstep surface detection (mech-footstep): ONE footfall notify,
## downward ray at the landing foot, surface -> sample/pitch/particle
## picked dynamically. Covers the raycast against real physics
## bodies (meta/group/name tagging, foot-offset straddle, miss),
## the profile table, local + bot/enemy audio selection on the §6
## radius/occlusion path, and the pooled surface dust.
extends GutTest

var _am: TryHardsAudioManager


func before_each() -> void:
	_am = TryHardsAudioManager.new()
	add_child_autofree(_am)


func _floor(at: Vector3, surface: String = "", node_name: String = "Floor",
		group: String = "") -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = node_name
	body.collision_layer = 1
	if surface != "":
		body.set_meta("surface", surface)
	if group != "":
		body.add_to_group(group)
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(4.0, 0.5, 4.0)
	shape.shape = box
	body.add_child(shape)
	body.position = at
	add_child_autofree(body)
	return body


func _stepper(at: Vector3) -> CharacterBody3D:
	var body := CharacterBody3D.new()
	body.collision_layer = 1
	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.35
	capsule.height = 1.7
	shape.shape = capsule
	shape.position = Vector3(0, 0.9, 0)
	body.add_child(shape)
	body.position = at
	add_child_autofree(body)
	return body


func test_normalize_every_surface_and_alias() -> void:
	for surf in FootstepSurface.SURFACES:
		assert_eq(FootstepSurface.normalize(surf), surf)
	assert_eq(FootstepSurface.normalize("Container"), "metal")
	assert_eq(FootstepSurface.normalize("barrel"), "metal")
	assert_eq(FootstepSurface.normalize("crate"), "wood")
	assert_eq(FootstepSurface.normalize("gravel"), "gravel")
	assert_eq(FootstepSurface.normalize("rug"), "carpet")
	assert_eq(FootstepSurface.normalize(""), "concrete")
	assert_eq(FootstepSurface.normalize("mystery"), "concrete")


func test_profile_sample_and_particle_per_surface() -> void:
	# Every surface has its own pair: Kenney CC0 recordings for
	# concrete/grass/wood/carpet, original synth for the rest.
	assert_eq(String(FootstepSurface.profile("grass")["sample"]), "grass")
	assert_eq(String(FootstepSurface.profile("wood")["sample"]), "wood")
	assert_eq(String(FootstepSurface.profile("carpet")["sample"]), "carpet")
	assert_eq(String(FootstepSurface.profile("metal")["sample"]), "metal")
	assert_eq(String(FootstepSurface.profile("dirt")["sample"]), "dirt")
	assert_eq(String(FootstepSurface.profile("sand")["sample"]), "sand")
	assert_eq(String(FootstepSurface.profile("bogus")["surface"]), "concrete")
	# Sampled set matches the audio manager's loaded pairs exactly.
	assert_eq(FootstepSurface.SAMPLED_SURFACES, TryHardsAudioManager.SURFACES)
	for surf in FootstepSurface.SAMPLED_SURFACES:
		for side in ["a", "b"]:
			assert_true(ResourceLoader.exists(
				"res://audio/step_%s_%s.ogg" % [surf, side]),
				"missing step sample %s_%s" % [surf, side])
	# Particle look differs by material: dirt puffs browner/stronger
	# than metal, grass is green.
	var dirt: Color = FootstepSurface.profile("dirt")["color"]
	var metal: Color = FootstepSurface.profile("metal")["color"]
	var grass: Color = FootstepSurface.profile("grass")["color"]
	assert_gt(dirt.a, metal.a, "dirt kicks up more dust than metal")
	assert_gt(grass.g, grass.r, "grass puff is green")
	assert_gt(float(FootstepSurface.profile("sand")["speed"]),
		float(FootstepSurface.profile("carpet")["speed"]))


func test_downward_ray_detects_tagged_surfaces() -> void:
	var cases := ["concrete", "metal", "wood", "dirt", "grass",
		"carpet", "sand"]
	for i in cases.size():
		_floor(Vector3(float(i) * 10.0, -0.25, 0.0), cases[i])
	# Group-tagged and name-only bodies resolve too.
	_floor(Vector3(100.0, -0.25, 0.0), "", "Slab", "surface_wood")
	_floor(Vector3(110.0, -0.25, 0.0), "", "CrateStack")
	await get_tree().physics_frame
	await get_tree().physics_frame
	for i in cases.size():
		var body := _stepper(Vector3(float(i) * 10.0, 0.0, 0.0))
		var hit := FootstepSurface.detect(body)
		assert_true(bool(hit["hit"]), cases[i] + " ray hits")
		assert_eq(String(hit["surface"]), cases[i])
		assert_almost_eq((hit["position"] as Vector3).y, 0.0, 0.05,
			cases[i] + " contact on the floor top")
		assert_almost_eq((hit["normal"] as Vector3).y, 1.0, 0.05)
	var grouped := FootstepSurface.detect(_stepper(Vector3(100, 0, 0)))
	assert_eq(String(grouped["surface"]), "wood", "surface_ group wins")
	var named := FootstepSurface.detect(_stepper(Vector3(110, 0, 0)))
	assert_eq(String(named["surface"]), "wood", "crate name heuristic")


func test_foot_offset_straddle_and_miss() -> void:
	# Metal left of x=0, wood right: the landing foot decides.
	var left := _floor(Vector3(-2.0, -0.25, 0.0), "metal")
	left.get_child(0).shape.size = Vector3(4.0, 0.5, 4.0)
	var right := _floor(Vector3(2.0, -0.25, 0.0), "wood")
	right.get_child(0).shape.size = Vector3(4.0, 0.5, 4.0)
	await get_tree().physics_frame
	await get_tree().physics_frame
	var body := _stepper(Vector3.ZERO)
	assert_eq(String(FootstepSurface.detect(
		body, Vector3(-0.14, 0, 0))["surface"]), "metal", "left foot")
	assert_eq(String(FootstepSurface.detect(
		body, Vector3(0.14, 0, 0))["surface"]), "wood", "right foot")
	# No world underfoot: miss, concrete default, hit=false (no puff).
	var air := _stepper(Vector3(0.0, 50.0, 60.0))
	var miss := FootstepSurface.detect(air)
	assert_false(bool(miss["hit"]))
	assert_eq(String(miss["surface"]), "concrete")


func test_local_step_picks_sample_and_pitch_by_surface() -> void:
	_am.play_footstep_local("footstep_walk", "grass", true)
	assert_eq(String(_am.last_footstep["surface"]), "grass")
	assert_eq(String(_am.last_footstep["sample"]), "grass")
	assert_true(bool(_am.last_footstep["left_foot"]))
	_am.play_footstep_local("footstep_walk", "metal", false)
	assert_eq(String(_am.last_footstep["sample"]), "metal",
		"metal has its own synth pair")
	var metal_pitch := float(_am.last_footstep["pitch"])
	_am.play_footstep_local("footstep_walk", "dirt", false)
	assert_gt(metal_pitch, float(_am.last_footstep["pitch"]),
		"metal rings higher than dirt thuds")
	_am.play_footstep_local("footstep_crouch", "carpet", true)
	assert_eq(String(_am.last_footstep["sample"]), "carpet")
	assert_lt(float(_am.last_footstep["pitch"]), metal_pitch)


func test_enemy_step_surface_on_radius_and_occlusion_path() -> void:
	var listener := Node3D.new()
	listener.position = Vector3(0.0, 1.6, -6.0)
	add_child_autofree(listener)
	var wall := StaticBody3D.new()
	wall.collision_layer = 1
	var wall_shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(4.0, 3.0, 0.2)
	wall_shape.shape = box
	wall_shape.position = Vector3(0.0, 1.5, -3.0)
	wall.add_child(wall_shape)
	add_child_autofree(wall)
	await get_tree().physics_frame
	await get_tree().physics_frame
	_am.listener_node = listener
	# Bot on wood, clear line: wood sample, walk radius, full band.
	var clear := _am.play_footstep_kind(Vector3(5.0, 0.1, -6.0),
		"footstep_walk", "wood", false)
	assert_eq(String(clear["surface"]), "wood")
	assert_eq(String(clear["sample"]), "wood")
	assert_false(bool(clear["occluded"]))
	assert_true(bool(clear["audible"]))
	assert_eq(float(clear["radius_m"]), 20.0)
	# Same bot behind the wall on metal: occluded low-pass, metal
	# surface still resolved, pitch above the wood step's.
	var occluded := _am.play_footstep_kind(Vector3(0.0, 0.1, 0.0),
		"footstep_walk", "metal", false)
	assert_true(bool(occluded["occluded"]), "wall occludes enemy step")
	assert_almost_eq(float(occluded["cutoff_hz"]),
		TryHardsAudioManager.OCCLUDED_CUTOFF_HZ, 1.0)
	assert_eq(String(occluded["surface"]), "metal")
	assert_gt(float(occluded["pitch"]), float(clear["pitch"]))
	# Crouch radius still caps audibility regardless of surface.
	var far := _am.play_footstep_kind(Vector3(0.0, 0.1, 20.0),
		"footstep_crouch", "grass", true)
	assert_false(bool(far["audible"]), "crouch step inaudible at 26 m")
	assert_eq(String(far["sample"]), "grass")
	_am.listener_node = null


func test_footstep_puff_pool_tints_by_surface() -> void:
	var fx := EffectsManager.new()
	add_child_autofree(fx)
	await get_tree().process_frame
	assert_eq(fx.pool_sizes()["footstep"], EffectsManager.FOOTSTEP_POOL_SIZE)
	assert_eq(fx.gpu_particles_count(), 0, "CPU particles only")
	var dirt := fx.footstep_puff(Vector3.ZERO, "dirt", 1.3)
	assert_eq(String(dirt["surface"]), "dirt")
	assert_gt(fx.active_effect_count(), 0, "puff is live")
	var metal := fx.footstep_puff(Vector3(2, 0, 0), "metal", 0.6)
	assert_ne(dirt["color"], metal["color"], "surface tints differ")
	assert_eq(int(metal["amount"]),
		EffectsManager.FOOTSTEP_PARTICLES[fx.particle_level()])
	assert_lte(fx.max_total_particles(), EffectsManager.MAX_TOTAL_PARTICLES,
		"footstep pool stays inside the particle cap")
