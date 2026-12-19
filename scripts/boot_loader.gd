## BootLoader — first scene (Patrick 2026-12-17: black screen was
## loading with no loading screen). Renders immediately, threaded-
## preloads the heavy resources with a real progress bar, then builds
## Main in stages across frames (Main staged_boot meta) so the bar
## keeps moving instead of one giant synchronous block.
extends Node

const ResourcePacks := preload("res://scripts/resource_packs.gd")

const MAIN_SCENE := "res://main.tscn"
## Heavy resources Main/CharacterAnimation/viewmodel load in _ready.
## Threaded-preloading them here warms ResourceLoader's cache; the
## later load() calls in setup are cache hits.
const PRELOAD_PATHS: Array[String] = [
	"res://assets/maps/fps_map_pvp_pve_game_neon.glb",
	"res://assets/characters/character-ual-standard.glb",
	"res://assets/characters/ual_library.res",
	"res://assets/characters/rifle_library_ual.res",
	"res://assets/characters/kevin_library_ual.res",
	"res://assets/characters/basic_shooter_library_ual.res",
	"res://assets/characters/cinevva_library_ual.res",
	"res://assets/characters/authored_library_ual.res",
	"res://assets/characters/wz_library_ual.res",
	"res://assets/characters/wz_authored_library_ual.res",
	"res://assets/characters/wz_fullbody_wired_ual.res",
	"res://assets/characters/derived/wzfix_1.res",
	"res://assets/characters/derived/wzfullfix_1.res",
	"res://assets/characters/derived/slidefix_1_extra_Slide_Start_extra_Slide_extra_Slide_Exit.res",
	"res://assets/characters/derived/rigfix_1.res",
	"res://assets/characters/derived/jumpfix_1.res",
	"res://assets/characters/derived/aimfix.res",
	"res://assets/viewmodel/ak74u-viewmodel.glb",
	"res://assets/viewmodel/first-person-arms.glb",
	"res://assets/weapons/car15-fpv.glb",
	"res://assets/weapons/mp5a5.glb",
	"res://assets/weapons/mega-ak-wood-stock-rifle.glb",
	"res://assets/weapons/madson-d9.glb",
	"res://assets/weapons/colt-1911.glb",
	"res://assets/weapons/rifle-quaternius-zombie.glb",
	MAIN_SCENE,
]

var _bar: ProgressBar
var _status: Label
var _layer: CanvasLayer
var _loaded_refs: Array[Resource] = [] # keep cache entries alive
var _t0 := 0
var _shot_saved := false
var _tip: Label
var _tip_idx := 0
var _tip_t := 0.0
const TIPS: Array[String] = [
	"Slide = crouch while running",
	"Dive = triple-tap jump",
	"Tap sprint to toggle it on or off",
	"Enemies show on the minimap only when they fire",
	"Headshots deal double damage",
	"Crouch while sliding to dive out of it",
	"You can mantle containers and ledges",
	"Customise your HUD layout in settings",
]

func _ready() -> void:
	_t0 = Time.get_ticks_msec()
	_build_ui()
	# Let the loading screen actually paint before any heavy work.
	await get_tree().process_frame
	await get_tree().process_frame
	if "--boot-shot" in OS.get_cmdline_user_args():
		_save_shot("res://out/loading/boot-loading.png")
	# Mount optional .pck packs (future DLC in user://packs) before
	# preloading so their resources resolve like base content.
	ResourcePacks.mount_optional_packs()
	print("[TryHards] RAM %.1f GB, low_memory=%s, preload budget %d MB, preloading %d/%d paths" % [
		float(ResourcePacks.physical_ram_bytes()) / 1073741824.0,
		str(is_low_memory()), ResourcePacks.memory_budget_mb(),
		preload_paths().size(), ResourcePacks.all_preload_paths().size()])
	await _preload_all()
	await _build_main_staged()
	print("[TryHards] Boot complete in %.2fs" % ((Time.get_ticks_msec() - _t0) / 1000.0))
	if is_low_memory():
		# Don't pin the preload cache on low RAM; Main holds what
		# it actually uses, the rest may be evicted under pressure.
		_loaded_refs.clear()
	_layer.queue_free()

func _build_ui() -> void:
	_layer = CanvasLayer.new()
	_layer.layer = 100
	add_child(_layer)
	var bg := ColorRect.new()
	bg.color = Color(0.05, 0.09, 0.16) # fallback, never near-black
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	_layer.add_child(bg)
	# Real game BG art (rendered neon arena + AK, bright) — Patrick
	# 2026-12-17: good BG pic + tips + progress bar.
	var pic := TextureRect.new()
	pic.texture = load("res://assets/ui/loading_bg.jpg")
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	pic.set_anchors_preset(Control.PRESET_FULL_RECT)
	_layer.add_child(pic)
	var stripe := ColorRect.new()
	stripe.color = Color(1.0, 0.35, 0.05)
	stripe.set_anchors_preset(Control.PRESET_CENTER_TOP)
	stripe.position = Vector2(-320, 300)
	stripe.size = Vector2(640, 8)
	_layer.add_child(stripe)
	var title := Label.new()
	title.text = "TRY HARDS"
	title.add_theme_font_size_override("font_size", 96)
	title.add_theme_color_override("font_color", Color(0.95, 0.97, 1.0))
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_color_override("font_shadow_color", Color(0, 0.05, 0.2, 0.9))
	title.add_theme_constant_override("shadow_offset_x", 3)
	title.add_theme_constant_override("shadow_offset_y", 3)
	title.set_anchors_preset(Control.PRESET_CENTER_TOP)
	title.position = Vector2(-480, 180)
	title.size = Vector2(960, 120)
	_layer.add_child(title)
	var sub := Label.new()
	sub.text = "LOADING"
	sub.add_theme_font_size_override("font_size", 32)
	sub.add_theme_color_override("font_color", Color(0.0, 0.75, 0.95))
	sub.add_theme_color_override("font_shadow_color", Color(0, 0.05, 0.2, 0.9))
	sub.add_theme_constant_override("shadow_offset_x", 2)
	sub.add_theme_constant_override("shadow_offset_y", 2)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.set_anchors_preset(Control.PRESET_CENTER_TOP)
	sub.position = Vector2(-480, 330)
	sub.size = Vector2(960, 48)
	_layer.add_child(sub)
	_bar = ProgressBar.new()
	_bar.min_value = 0.0
	_bar.max_value = 1.0
	_bar.value = 0.0
	_bar.show_percentage = true
	var fill := StyleBoxFlat.new()
	fill.bg_color = Color(1.0, 0.35, 0.05)
	fill.corner_radius_top_left = 6
	fill.corner_radius_top_right = 6
	fill.corner_radius_bottom_left = 6
	fill.corner_radius_bottom_right = 6
	_bar.add_theme_stylebox_override("fill", fill)
	var track := StyleBoxFlat.new()
	track.bg_color = Color(0.12, 0.18, 0.28)
	track.corner_radius_top_left = 6
	track.corner_radius_top_right = 6
	track.corner_radius_bottom_left = 6
	track.corner_radius_bottom_right = 6
	_bar.add_theme_stylebox_override("background", track)
	_bar.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_bar.position = Vector2(-420, -150)
	_bar.size = Vector2(840, 36)
	_layer.add_child(_bar)
	_status = Label.new()
	_status.text = "Starting…"
	_status.add_theme_font_size_override("font_size", 26)
	_status.add_theme_color_override("font_color", Color(0.85, 0.9, 0.95))
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_status.position = Vector2(-480, -105)
	_status.size = Vector2(960, 40)
	_layer.add_child(_status)
	_tip = Label.new()
	_tip.text = "TIP: " + TIPS[0]
	_tip.add_theme_font_size_override("font_size", 27)
	_tip.add_theme_color_override("font_color", Color(1.0, 0.85, 0.4))
	_tip.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.9))
	_tip.add_theme_constant_override("shadow_offset_x", 2)
	_tip.add_theme_constant_override("shadow_offset_y", 2)
	_tip.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_tip.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_tip.position = Vector2(-480, -205)
	_tip.size = Vector2(960, 40)
	_layer.add_child(_tip)

func _set_progress(frac: float, label: String) -> void:
	_bar.value = clampf(frac, 0.0, 1.0)
	_status.text = label
	if not _shot_saved and frac >= 0.35 and "--boot-shot" in OS.get_cmdline_user_args():
		_shot_saved = true
		_save_shot("res://out/loading/boot-loading.png")

## CODM low-memory path (top-5 #5): pack manifest + budget live in
## scripts/resource_packs.gd. <=3 GB RAM preloads essential packs
## only (AK74U rig, TPS rifle prop, derived anim libs load lazily
## on first use) — trade load time for not OOMing.
static func is_low_memory() -> bool:
	return ResourcePacks.is_low_memory()

static func preload_paths() -> Array[String]:
	return ResourcePacks.preload_paths()

func _preload_all() -> void:
	var paths: Array[String] = []
	for p in preload_paths():
		if ResourceLoader.exists(p):
			paths.append(p)
			ResourceLoader.load_threaded_request(p, "", false, ResourceLoader.CACHE_MODE_REUSE)
	var done := 0
	while done < paths.size():
		done = 0
		var partial := 0.0
		for p in paths:
			var prog: Array = []
			var st := ResourceLoader.load_threaded_get_status(p, prog)
			if st == ResourceLoader.THREAD_LOAD_LOADED:
				done += 1
				partial += 1.0
			elif st == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
				partial += float(prog[0]) if not prog.is_empty() else 0.0
			else:
				# Failed/invalid: count it and move on — Main's own
				# load path reports the real error, boot never hangs.
				done += 1
				partial += 1.0
				push_warning("[TryHards] Boot preload failed: %s" % p)
		_set_progress(0.7 * partial / maxf(1.0, float(paths.size())),
			"Loading assets… %d/%d" % [done, paths.size()])
		if done < paths.size():
			await get_tree().process_frame
	for p in paths:
		var res := ResourceLoader.load_threaded_get(p)
		if res != null:
			_loaded_refs.append(res)

func _build_main_staged() -> void:
	_set_progress(0.7, "Building arena…")
	await get_tree().process_frame
	var packed := load(MAIN_SCENE) as PackedScene
	var main: Node = packed.instantiate()
	main.set_meta("staged_boot", true)
	main.boot_progress.connect(func(frac: float, label: String) -> void:
		_set_progress(0.7 + 0.3 * frac, label))
	add_child(main)
	await main.boot_complete
	_set_progress(1.0, "Ready")
	await get_tree().process_frame

func _save_shot(path: String) -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(path.get_base_dir()))
	var tex := get_viewport().get_texture()
	if tex == null:
		return
	var img := tex.get_image()
	if img == null:
		return
	img.save_png(ProjectSettings.globalize_path(path))
	print("[TryHards] Boot shot saved: %s" % path)

func _process(delta: float) -> void:
	if _tip == null:
		return
	_tip_t += delta
	if _tip_t >= 2.5:
		_tip_t = 0.0
		_tip_idx = (_tip_idx + 1) % TIPS.size()
		_tip.text = "TIP: " + TIPS[_tip_idx]
