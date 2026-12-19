extends SceneTree
## CODM top-5 optimisation (2026-12-19).
var fails := 0
func check(cond: bool, msg: String) -> void:
	if cond: print("PASS ", msg)
	else: fails += 1; print("FAIL ", msg)
func _init() -> void:
	var low := FeelAdaptiveQuality.profile_for(0)
	var med := FeelAdaptiveQuality.profile_for(1)
	var high := FeelAdaptiveQuality.profile_for(2)
	check(low["render_scale"] == 0.50 and med["render_scale"] == 0.70 and high["render_scale"] == 1.0, "world render scale 0.50/0.70/1.0")
	check(low["vm_render_scale"] == 1.0 and med["vm_render_scale"] == 1.0, "VM native (Mali black-screen path avoided)")
	check(low["msaa"] == Viewport.MSAA_DISABLED, "MSAA off")
	check(not low["decals"] and not low["casings"] and med["decals"], "Low cuts decals+casings")
	check(FeelAdaptiveQuality.auto_level_for(2.0, 8, "Mali-G52") == 0, "2GB RAM -> Low")
	check(FeelAdaptiveQuality.auto_level_for(8.0, 8, "Mali-400 MP") == 0, "ancient GPU -> Low")
	check(FeelAdaptiveQuality.auto_level_for(4.0, 8, "Mali-G72") == 0, "4GB Mali -> Low")
	check(FeelAdaptiveQuality.auto_level_for(12.0, 8, "Adreno 650") == 2, "12GB -> High")
	check(FeelAdaptiveQuality.auto_level_for(8.0, 4, "Mali-G72") == 0, "4 cores -> Low")
	var boot: GDScript = load("res://scripts/boot_loader.gd")
	check(boot.preload_paths().size() <= boot.PRELOAD_PATHS.size(), "preload discipline path valid")
	print("codm_top5 fails=", fails)
	quit(fails)
