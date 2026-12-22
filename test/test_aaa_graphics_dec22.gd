extends SceneTree
## AAA graphics Dec22: split-tone LUT is a real Texture3D (a 2D
## strip scrambles channels in Godot), baked vertex AO curve.
const G := preload("res://scripts/graphics_aaa.gd")
var fails := 0
func check(cond: bool, msg: String) -> void:
	if cond:
		print("PASS ", msg)
	else:
		fails += 1
		print("FAIL ", msg)
func _init() -> void:
	var we := G.make_world_environment()
	var lut = we.environment.adjustment_color_correction
	check(lut is Texture3D, "grade LUT is Texture3D, not 2D strip")
	check(lut.get_width() == 16 and lut.get_height() == 16
		and lut.get_depth() == 16, "LUT is 16^3")
	check(G.grade_lut() == lut, "LUT cached, generated once")
	# Vertex AO: ground contact dark, fades by 1.15 m, up-facing
	# exempt, overhang darkened, never crushes to black.
	check(G.vertex_ao(0.0, 0.0) < 0.80, "AO dark at ground contact")
	check(G.vertex_ao(1.15, 0.0) > 0.99, "AO gone by 1.15 m")
	check(G.vertex_ao(0.3, 0.0) > G.vertex_ao(0.0, 0.0)
		and G.vertex_ao(0.3, 0.0) < 1.0, "AO monotonic ramp")
	check(G.vertex_ao(0.0, 1.0) == 1.0, "up-facing exempt (ground/roofs)")
	check(G.vertex_ao(3.0, -1.0) < 0.85, "down-facing overhang darkened")
	check(G.vertex_ao(-1.0, -1.0) > 0.5, "AO never crushes to black")
	print("aaa_graphics_dec22 fails=", fails)
	quit(fails)
