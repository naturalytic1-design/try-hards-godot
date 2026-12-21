extends SceneTree
## APK diet guard (bo6-diet-dec21): bank/build-source assets must stay
## OUT of the Android export while remaining in the repo, and no
## exclude pattern may match a runtime-referenced resource.
## Run: godot --headless --script test/test_export_diet.gd
var fails := 0
func check(cond: bool, msg: String) -> void:
	if cond: print("PASS ", msg)
	else: fails += 1; print("FAIL ", msg)

const MUST_EXCLUDE: Array[String] = [
	"assets/characters/WZ_Fullbody_Movement_Expansion.glb",
	"assets/characters/wz_fullbody_library_ual.res",
	"assets/characters/character-ual-wz-animations.glb",
	"assets/characters/fresh-idle.glb",
	"assets/characters/fresh-slide.glb",
	"assets/viewmodel/fpv-arms-poses.glb",
	"assets/weapons/mega-ak-wood-stock-rifle.glb",
	"assets/weapons/pistol-kenney.glb",
]
## Runtime-referenced on main (boot preloads, shared containers,
## viewmodel arms, map props) — an exclude match here breaks the game.
const MUST_KEEP: Array[String] = [
	"assets/characters/character-ual-standard.glb",
	"assets/characters/character-cinevva-wz-adjusted.glb",
	"assets/characters/shared_ual_libraries.res",
	"assets/characters/derived/derived_shared_libraries.res",
	"assets/characters/weapon_library.res",
	"assets/viewmodel/ak74u-viewmodel.glb",
	"assets/viewmodel/first-person-arms.glb",
	"assets/weapons/car15-fpv.glb",
	"assets/weapons/mega-ak-low5k.glb",
	"assets/weapons/mp5a5.glb",
	"assets/maps/fps_map_pvp_pve_game_neon.glb",
	"assets/props/kaykit-city-builder-bits/building_A.gltf",
	"assets/props/kaykit-city-builder-bits/citybits_texture.png",
	"assets/iron-rift/models/sandbags.glb",
	"main.tscn",
]

func _init() -> void:
	var text := FileAccess.get_file_as_string("res://export_presets.cfg")
	var patterns: Array[String] = []
	for line in text.split("\n"):
		if line.begins_with("exclude_filter="):
			var raw := line.trim_prefix("exclude_filter=").strip_edges().trim_prefix("\"").trim_suffix("\"")
			for p in raw.split(","):
				if not p.is_empty(): patterns.append(p)
	check(patterns.size() > 0, "exclude_filter parsed (%d patterns)" % patterns.size())
	for path in MUST_EXCLUDE:
		var hit := false
		for pat in patterns:
			if path.match(pat): hit = true
		check(hit, "excluded from APK: " + path)
		check(FileAccess.file_exists("res://" + path), "source kept in repo: " + path)
	for path in MUST_KEEP:
		var hit := ""
		for pat in patterns:
			if path.match(pat): hit = pat
		check(hit.is_empty(), "runtime resource not excluded: %s (matched '%s')" % [path, hit])
	print("EXPORT DIET: ", "ALL PASS" if fails == 0 else "%d FAILS" % fails)
	quit(1 if fails > 0 else 0)
