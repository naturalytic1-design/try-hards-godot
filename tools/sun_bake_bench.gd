extends Node3D
## Sun-bake bench + before/after capture (Patrick 2026-12-20:
## "Bake the sun cuz the game is not smooth").
## Measures frame cost with dynamic sun shadows ON vs OFF at the
## same camera angles/tiers, and saves paired stills so the look
## can be frame-checked. llvmpipe numbers are RELATIVE only.
const OUT := "res://out/sun-bake"
const SHOTS := [
	["lane", Vector3(-24, 1.7, -14), Vector3(10, 1.2, -13)],
	["centre", Vector3(-16.5, 2.6, 2.5), Vector3(4, 1.4, -0.5)],
	["spawn", Vector3(25.5, 1.7, 0), Vector3(0, 1.2, 0)],
	["overview", Vector3(-38, 30, 34), Vector3(2, 0, -2)],
]

func _ready() -> void:
	get_window().size = Vector2i(1280, 720)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	add_child(GraphicsAAA.make_world_environment())
	ArenaNeon.build_arena(self)
	var sun := find_child("Sun", true, false) as DirectionalLight3D
	var cam := Camera3D.new()
	cam.fov = 78.0
	cam.near = 0.05
	cam.far = 260.0
	add_child(cam)
	cam.current = true
	# label, level, shadows forced
	var runs := [
		["med_baked", 1, false],
		["med_shadow_on", 1, true],
		["high_baked", 2, false],
	]
	for run in runs:
		FeelAdaptiveQuality.apply_level(run[1], sun, get_viewport())
		sun.shadow_enabled = run[2] # force: bench pre/post bake code
		print("SUNPROPS ", run[0], " energy=", sun.light_energy, " shadow=", sun.shadow_enabled, " visible=", sun.visible)
		var total_ms := 0.0
		var draws := 0
		var prims := 0
		for shot in SHOTS:
			cam.position = shot[1]
			cam.look_at(shot[2], Vector3.UP)
			for i in 6: # warmup (shader compile, probe bake)
				await get_tree().process_frame
			var t0 := Time.get_ticks_usec()
			var frames := 12
			for i in frames:
				await get_tree().process_frame
			total_ms += (Time.get_ticks_usec() - t0) / 1000.0 / frames
			draws += RenderingServer.get_rendering_info(
				RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
			prims += RenderingServer.get_rendering_info(
				RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
			var img := get_viewport().get_texture().get_image()
			img.save_png("%s/%s_%s.png" % [OUT, run[0], shot[0]])
		print("SUNBAKE %s avg_frame_ms=%.2f draws_per_shot=%d prims_per_shot=%d" % [
			run[0], total_ms / SHOTS.size(), draws / SHOTS.size(),
			prims / SHOTS.size()])
	get_tree().quit()
