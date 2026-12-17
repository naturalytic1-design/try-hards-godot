## Bullet impact by area/surface (Patrick 2026-12-17): metal /
## concrete / wood / dirt sounds, grazing ricochet, distance delay
## + air-absorption cutoff; arena bodies carry surface meta; sun /
## reflection probe covers the 56x36 yard.
extends GutTest

var _am: TryHardsAudioManager

func before_each() -> void:
	_am = TryHardsAudioManager.new()
	add_child_autofree(_am)

func test_impact_sounds_loaded_distinct() -> void:
	assert_true(_am.streams_loaded())
	var seen := {}
	for surf in TryHardsAudioManager.IMPACT_SURFACES:
		for side in ["a", "b"]:
			var path := "res://audio/impact_%s_%s.ogg" % [surf, side]
			assert_true(ResourceLoader.exists(path), "missing " + path)
			var res: Resource = ResourceLoader.load(path)
			assert_true(res is AudioStream, "not audio " + path)
			assert_false(seen.has(res), "impact reused: " + path)
			seen[res] = true
	for side in ["a", "b"]:
		assert_true(ResourceLoader.exists("res://audio/ricochet_%s.ogg" % side))

func test_surface_normalisation() -> void:
	assert_eq(TryHardsAudioManager.impact_surface("metal"), "metal")
	assert_eq(TryHardsAudioManager.impact_surface("ContainerNE"), "metal")
	assert_eq(TryHardsAudioManager.impact_surface("BarrelsSW"), "metal")
	assert_eq(TryHardsAudioManager.impact_surface("CrateMid"), "wood")
	assert_eq(TryHardsAudioManager.impact_surface("sand"), "dirt")
	assert_eq(TryHardsAudioManager.impact_surface("WallN"), "concrete")
	assert_eq(TryHardsAudioManager.impact_surface(""), "concrete")

func test_ricochet_only_grazing_hard_surfaces() -> void:
	# Head-on: no ricochet anywhere.
	for surf in TryHardsAudioManager.IMPACT_SURFACES:
		assert_eq(float(TryHardsAudioManager.impact_profile(surf, 1.0, 5.0)["ricochet_chance"]), 0.0, surf)
	# Skimming metal: strong chance; concrete less; wood/dirt never.
	var metal := float(TryHardsAudioManager.impact_profile("metal", 0.05, 5.0)["ricochet_chance"])
	var conc := float(TryHardsAudioManager.impact_profile("concrete", 0.05, 5.0)["ricochet_chance"])
	assert_gt(metal, 0.5)
	assert_gt(conc, 0.0)
	assert_lt(conc, metal)
	assert_eq(float(TryHardsAudioManager.impact_profile("wood", 0.0, 5.0)["ricochet_chance"]), 0.0)
	assert_eq(float(TryHardsAudioManager.impact_profile("dirt", 0.0, 5.0)["ricochet_chance"]), 0.0)

func test_distance_delay_and_air_absorption() -> void:
	var near := TryHardsAudioManager.impact_profile("metal", 1.0, 3.43)
	var far := TryHardsAudioManager.impact_profile("metal", 1.0, 68.6)
	assert_almost_eq(float(near["delay_s"]), 0.01, 0.001)
	assert_almost_eq(float(far["delay_s"]), 0.20, 0.001)
	assert_lt(float(far["cutoff_hz"]), float(near["cutoff_hz"]))
	assert_lt(float(far["volume_db"]), float(near["volume_db"]))

func test_play_bullet_impact_records() -> void:
	var listener := Node3D.new()
	add_child_autofree(listener)
	listener.global_position = Vector3.ZERO
	_am.listener_node = listener
	var p := _am.play_bullet_impact("metal", Vector3(10, 0, 0), Vector3.LEFT, Vector3.RIGHT)
	assert_eq(String(p["surface"]), "metal")
	assert_almost_eq(float(p["distance_m"]), 10.0, 0.01)
	assert_true(_am.last_action.begins_with("impact_metal"))
	assert_eq(TryHardsAudioManager.radius_for("impact_metal"), 55.0)
	assert_eq(TryHardsAudioManager.radius_for("ricochet"), 70.0)

func test_resolve_surface_meta_and_flesh() -> void:
	var body := StaticBody3D.new()
	body.name = "Whatever"
	body.set_meta("surface", "wood")
	add_child_autofree(body)
	assert_eq(ShotPipeline.resolve_surface(body), "wood")
	var plain := StaticBody3D.new()
	plain.name = "ContainerStack"
	add_child_autofree(plain)
	assert_eq(ShotPipeline.resolve_surface(plain), "metal")

func test_arena_bodies_tagged_and_probe_covers_yard() -> void:
	var holder := Node3D.new()
	add_child_autofree(holder)
	ArenaNeon.build_arena(holder)
	var counts := {}
	for node in holder.find_children("*", "StaticBody3D", true, false):
		var surf := String(node.get_meta("surface", ""))
		counts[surf] = int(counts.get(surf, 0)) + 1
	assert_gt(int(counts.get("metal", 0)), 10, "containers/barrels metal: %s" % counts)
	assert_gt(int(counts.get("wood", 0)), 0, "crates wood: %s" % counts)
	assert_gt(int(counts.get("concrete", 0)), 0, "floor/walls concrete: %s" % counts)
	var probe := holder.find_child("ArenaReflectionProbe", true, false) as ReflectionProbe
	assert_not_null(probe)
	assert_gte(probe.size.x, 56.0, "probe must cover yard width")
	assert_gte(probe.size.z, 36.0, "probe must cover yard depth")
	assert_gt(probe.intensity, 0.8)
	var sun := holder.find_child("Sun", true, false) as DirectionalLight3D
	assert_not_null(sun)
	assert_true(sun.shadow_enabled)
	assert_gt(sun.light_energy, 1.8)
