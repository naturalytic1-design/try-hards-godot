## ResourcePacks — CODM top-5 #5 (2026-12-19): small packs per
## content group + low-RAM preload discipline with a memory budget.
##
## Honest scope: Try Hards ships ONE APK with everything inside
## (Patrick installs one file, no downloads), so splitting the base
## game into .pck files inside the same APK would not save RAM —
## RAM is spent by *loaded* resources, not by pack layout. What
## saves RAM on a low-end phone is preload discipline: on <=3 GB
## devices boot preloads only the essential packs and everything
## else loads lazily on first use (trade load time, never OOM).
##
## The pack manifest below is that discipline made explicit, plus
## the runtime half of real PCK packs: any .pck dropped in
## user://packs/ (future downloadable maps/weapons) is mounted at
## boot via ProjectSettings.load_resource_pack before preloading,
## so its resources resolve under res:// like base content.
## Verified by test/test_resource_packs.gd, which builds a real
## .pck with PCKPacker, mounts it, and loads a resource that does
## not exist in the base project.
class_name ResourcePacks
extends RefCounted

const LOW_RAM_BYTES := 3 * 1073741824 # <=3 GB physical = low-memory path
const PACK_DIRS: Array[String] = ["user://packs", "res://packs"]

## Content groups. essential = preloaded even on low RAM (needed
## for lobby + first match). Non-essential groups load lazily.
const PACKS := {
	"core": {
		"essential": true,
		"paths": ["res://main.tscn"],
	},
	"map": {
		"essential": true,
		"paths": ["res://assets/maps/fps_map_pvp_pve_game_neon.glb"],
	},
	"characters": {
		"essential": true,
		"paths": [
			"res://assets/characters/character-ual-standard.glb",
			"res://assets/characters/shared_ual_libraries.res",
		],
	},
	"derived_anims": {
		"essential": false, # baked fix-up libs: lazy on low RAM
		"paths": [
			"res://assets/characters/derived/derived_shared_libraries.res",
		],
	},
	"viewmodel": {
		"essential": true,
		"paths": ["res://assets/viewmodel/first-person-arms.glb"],
	},
	"ak74u_rig": {
		"essential": false, # 69k-tri authored rig: lazy on low RAM
		"paths": ["res://assets/viewmodel/ak74u-viewmodel.glb"],
	},
	"weapons": {
		# Non-essential (perf audit 2026-12-21): all 18 gun GLBs are
		# ~49 MiB of source; the viewmodel/TPS loaders load() per gun
		# on equip/spawn, so low-RAM boot must not warm every gun
		# before the lobby. Normal RAM still preloads all of them.
		"essential": false,
		"paths": [
			"res://assets/weapons/car15-fpv.glb",
			"res://assets/weapons/mp5a5.glb",
			"res://assets/weapons/mega-ak-low5k.glb",
			"res://assets/weapons/mega-ar-low5k.glb",
			"res://assets/weapons/short-carbine-low5k.glb",
			"res://assets/weapons/service-pistol-low5k.glb",
			"res://assets/weapons/madson-d9.glb",
			"res://assets/weapons/colt-1911.glb",
			"res://assets/weapons/mega-pump-shotgun.glb",
			"res://assets/weapons/mega-mag-shotgun.glb",
			"res://assets/weapons/mega-semi-shotgun.glb",
			"res://assets/weapons/chassis-sniper-low5k.glb",
			"res://assets/weapons/wood-sniper-low5k.glb",
			"res://assets/weapons/battle-marksman-low5k.glb",
			"res://assets/weapons/gpmg.glb",
			"res://assets/weapons/bullpup-smg.glb",
			"res://assets/weapons/classic-smg.glb",
			"res://assets/weapons/folding-smg.glb",
		],
	},
	"tps_props": {
		"essential": false,
		"paths": ["res://assets/weapons/rifle-quaternius-zombie.glb"],
	},
}

static var _mounted: Array[String] = []

static func physical_ram_bytes() -> int:
	var mem := OS.get_memory_info()
	return int(mem.get("physical", 0))

## --low-ram on the command line forces the low path (proof/QA on
## a big machine); otherwise physical RAM decides. Unknown RAM
## (0, some platforms) is treated as NOT low — never degrade blind.
static func is_low_memory(ram_bytes: int = -1) -> bool:
	if "--low-ram" in OS.get_cmdline_user_args():
		return true
	var ram := physical_ram_bytes() if ram_bytes < 0 else ram_bytes
	return ram > 0 and ram <= LOW_RAM_BYTES

## After boot, should BootLoader drop its preload references so
## unused warmed resources (unequipped guns, the AK74U rig) can be
## evicted instead of staying resident for the whole session?
## Yes on <=4 GB (the 2019 floor: 3-4 GB devices pinning ~99 MiB
## of preload source is how you get killed in the background /
## OOM on match start); Main holds what it actually uses and a
## later equip load()s from the PCK. Above 4 GB pinning is the
## right trade (zero swap hitches). Unknown RAM: keep pinned,
## same never-degrade-blind rule as is_low_memory.
static func should_release_preload_cache(ram_bytes: int = -1) -> bool:
	if "--low-ram" in OS.get_cmdline_user_args():
		return true
	var ram := physical_ram_bytes() if ram_bytes < 0 else ram_bytes
	return ram > 0 and ram <= 4 * 1073741824

## Preload memory budget (MB of source files boot may warm).
## A target for preload discipline, not a total-RAM promise:
## emulator PSS was ~1.2 GB upper bound with 4 bots (Dec 19).
static func memory_budget_mb(ram_bytes: int = -1) -> int:
	var ram := physical_ram_bytes() if ram_bytes < 0 else ram_bytes
	if ram <= 0:
		return 700
	var gb := float(ram) / 1073741824.0
	if gb <= 2.0:
		return 300
	if gb <= 3.0:
		return 450
	if gb <= 4.0:
		return 650
	return 1000

static func all_preload_paths() -> Array[String]:
	var out: Array[String] = []
	for pack_name in PACKS:
		for p in PACKS[pack_name]["paths"]:
			out.append(p)
	return out

## Boot preload list for a device: everything normally, essential
## packs only on low RAM.
static func preload_paths(ram_bytes: int = -1) -> Array[String]:
	if not is_low_memory(ram_bytes):
		return all_preload_paths()
	var out: Array[String] = []
	for pack_name in PACKS:
		if PACKS[pack_name]["essential"]:
			for p in PACKS[pack_name]["paths"]:
				out.append(p)
	return out

## Mount one .pck file. Returns true if Godot accepted it.
static func mount_pack_file(path: String) -> bool:
	if path in _mounted:
		return true
	var ok := ProjectSettings.load_resource_pack(path, false)
	if ok:
		_mounted.append(path)
		print("[TryHards] Mounted resource pack: %s" % path)
	else:
		push_warning("[TryHards] Failed to mount resource pack: %s" % path)
	return ok

## Mount every .pck in user://packs + res://packs (future DLC).
## No packs shipped in the base APK today = clean no-op.
static func mount_optional_packs() -> Array[String]:
	for dir_path in PACK_DIRS:
		var dir := DirAccess.open(dir_path)
		if dir == null:
			continue
		for f in dir.get_files():
			if f.ends_with(".pck"):
				mount_pack_file(dir_path.path_join(f))
	return _mounted.duplicate()

static func mounted_packs() -> Array[String]:
	return _mounted.duplicate()
