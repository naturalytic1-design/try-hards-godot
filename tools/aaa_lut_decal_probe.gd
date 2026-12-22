extends Node3D
## Empirical Compatibility probe (aaa-orm-trim, 2026-12-22):
## does Godot 4.7.2 gl_compatibility honour
##   1. Environment.adjustment_color_correction (LUT), and in
##      which texture format, and
##   2. the Decal node?
## Renders an unshaded mid-grey wall; every candidate LUT is an
## extreme transform (channel swap / invert) so a supported path
## moves the centre pixel a long way from the no-LUT baseline.
## Decal probe: opaque red Decal over the same wall.
## Run: xvfb-run godot --path . res://tools/aaa_lut_decal_probe.tscn
## (llvmpipe software GL; prints PROBE lines, saves out/aaa-orm/*.png)

var _env: Environment
var _decal: Decal
var _wall_mat: StandardMaterial3D

func _wall() -> void:
	var mi := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(8, 5)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(0.45, 0.55, 0.65)
	_wall_mat = mat
	quad.material = mat
	mi.mesh = quad
	mi.position = Vector3(0, 0, -4)
	add_child(mi)

func _swap_lut(w: int, h: int, tiles: int) -> ImageTexture:
	# Identity 3D LUT strip with R/B swapped: tiles along X, each
	# tile is R across, G down, B = tile index. For tiles == 1 this
	# degenerates to a 2D ramp (still an extreme transform).
	var img := Image.create(w, h, false, Image.FORMAT_RGB8)
	var tw := w / maxi(tiles, 1)
	for y in h:
		for x in w:
			var b := float(x / tw) / float(maxi(tiles - 1, 1))
			var r := float(x % tw) / float(maxi(tw - 1, 1))
			var g := float(y) / float(maxi(h - 1, 1))
			img.set_pixel(x, y, Color(b, g, r)) # R<->B swapped
	return ImageTexture.create_from_image(img)

func _gradient_lut() -> GradientTexture1D:
	var grad := Gradient.new()
	grad.set_color(0, Color(1, 0, 0))
	grad.set_color(1, Color(0, 0, 1))
	var tex := GradientTexture1D.new()
	tex.gradient = grad
	tex.width = 256
	return tex

func _shot(tag: String) -> Color:
	for i in 6:
		await get_tree().process_frame
	var img := get_viewport().get_texture().get_image()
	DirAccess.make_dir_recursive_absolute(
		ProjectSettings.globalize_path("res://out/aaa-orm"))
	img.save_png("res://out/aaa-orm/probe-%s.png" % tag)
	var c := img.get_pixel(img.get_width() / 2, img.get_height() / 2)
	print("PROBE ", tag, " centre=", c)
	return c

func _ready() -> void:
	get_window().size = Vector2i(640, 360)
	var we := WorldEnvironment.new()
	_env = Environment.new()
	_env.background_mode = Environment.BG_COLOR
	_env.background_color = Color(0.45, 0.55, 0.65)
	_env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	_env.adjustment_enabled = true
	we.environment = _env
	add_child(we)
	_wall()
	var cam := Camera3D.new()
	cam.current = true
	add_child(cam)
	print("PROBE renderer=", RenderingServer.get_current_rendering_method(),
		" driver=", RenderingServer.get_current_rendering_driver_name())
	await _shot("lut-none")
	_env.adjustment_color_correction = _gradient_lut()
	await _shot("lut-gradient1d")
	_env.adjustment_color_correction = _swap_lut(256, 16, 16)
	await _shot("lut-strip256x16")
	_env.adjustment_color_correction = _swap_lut(1024, 32, 32)
	await _shot("lut-strip1024x32")
	_env.adjustment_color_correction = _swap_lut(256, 1, 1)
	await _shot("lut-ramp256x1")
	# Identity diagnostics: which layout does the shader sample?
	# A correct identity LUT returns the wall colour unchanged for
	# several distinct inputs; wrong layouts scramble channels.
	var id256 := Image.create(256, 1, false, Image.FORMAT_RGB8)
	for x in 256:
		var v := float(x) / 255.0
		id256.set_pixel(x, 0, Color(v, v, v))
	var id256_tex := ImageTexture.create_from_image(id256)
	var id_strip := _swap_lut(1024, 32, 32) # placeholder, replaced below
	var strip_img := Image.create(1024, 32, false, Image.FORMAT_RGB8)
	for y in 32:
		for x in 1024:
			strip_img.set_pixel(x, y, Color(
				float(x % 32) / 31.0, float(y) / 31.0,
				float(x / 32) / 31.0))
	id_strip = ImageTexture.create_from_image(strip_img)
	var grad := Gradient.new()
	grad.set_color(0, Color(0, 0, 0))
	grad.set_color(1, Color(1, 1, 1))
	var id_grad := GradientTexture1D.new()
	id_grad.gradient = grad
	id_grad.width = 256
	for entry in [["id-ramp256x1", id256_tex],
			["id-strip1024x32", id_strip],
			["id-gradient1d", id_grad]]:
		_env.adjustment_color_correction = entry[1]
		for col in [Color(0.45, 0.55, 0.65), Color(0.8, 0.3, 0.1),
				Color(0.2, 0.7, 0.35)]:
			_wall_mat.albedo_color = col
			print("PROBE ", entry[0], " in=", col)
			await _shot("%s-%s" % [entry[0], str(col).substr(1, 4)])
	_wall_mat.albedo_color = Color(0.45, 0.55, 0.65)
	_env.adjustment_color_correction = null
	# Decal node over the wall centre.
	var dimg := Image.create(64, 64, false, Image.FORMAT_RGBA8)
	dimg.fill(Color(1, 0, 0, 1))
	_decal = Decal.new()
	_decal.texture_albedo = ImageTexture.create_from_image(dimg)
	_decal.size = Vector3(2, 2, 2)
	_decal.position = Vector3(0, 0, -3.6)
	add_child(_decal)
	await _shot("decal-red")
	_decal.visible = false
	await _shot("decal-hidden")
	print("PROBE DONE")
	get_tree().quit()
