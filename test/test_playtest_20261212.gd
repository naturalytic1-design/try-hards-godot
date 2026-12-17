extends GutTest
## Regression coverage for Patrick's 2026-12-12 phone playtest
## (try-hards-9b505e0 screenshot): viewmodel rotated 180 degrees on
## screen and the map a blue slab over the sky ground colour.
##
## Bug 1: shaders/viewmodel_fov.gdshader divided by the SIGNED
## PROJECTION_MATRIX[1][1], which is negative in Godot shader space,
## so k went negative and both projection axes flipped. The shader
## must divide by abs(f_world).
##
## Bug 2: the player start spawn (0, 1.2, 27) and the bot spawns
## (±27, ±27) were ArenaPvP coordinates, outside the ArenaNeon slab
## (x ±23, z ±11) with no floor under them. Every start spawn must
## sit on the slab.

func _on_slab(p: Vector3) -> bool:
	return absf(p.x) <= ArenaNeon.BOUNDS_HALF_X \
		and absf(p.z) <= ArenaNeon.BOUNDS_HALF_Z

func test_viewmodel_shader_divides_by_abs_projection() -> void:
	var code := FileAccess.get_file_as_string(
		"res://shaders/viewmodel_fov.gdshader")
	assert_true(code.contains("abs(f_world)"),
		"viewmodel FOV shader must divide by abs(f_world); signed "
		+ "PROJECTION_MATRIX[1][1] is negative and flips the viewmodel 180 deg")

func test_player_start_spawn_on_neon_slab() -> void:
	# Source-text check (loading main.gd here drags in engine warnings
	# GUT counts as errors): PLAYER_SPAWN must be the east-base centre
	# spawn and the old off-slab start must be gone.
	var code := FileAccess.get_file_as_string("res://scripts/main.gd")
	assert_true(code.contains("PLAYER_SPAWN := Vector3(25.5, 1.2, 0.0)"),
		"player start spawn must be the east-base centre spawn (25.5, 1.2, 0)")
	assert_false(code.contains("Vector3(0.0, 1.2, 27.0)"),
		"old ArenaPvP start spawn (0, 1.2, 27) is off the neon slab")

func test_bot_spawns_on_neon_slab() -> void:
	for spec in BotSpawner.BOTS:
		var pos: Vector3 = spec[0]
		assert_true(_on_slab(pos),
			"bot spawn %s must be on the neon slab" % pos)

func test_neon_spawns_on_slab() -> void:
	for p in ArenaNeon.get_spawn_points():
		assert_true(_on_slab(p), "neon spawn %s must be on the slab" % p)
