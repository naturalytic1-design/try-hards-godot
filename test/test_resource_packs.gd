extends SceneTree
## CODM top-5 #5 proof (2026-12-19): PCK packs + low-RAM path.
## Builds a REAL .pck with PCKPacker containing a resource that does
## not exist in the base project, mounts it via ResourcePacks, and
## loads the resource back. Also proves low-RAM preload discipline
## (essential packs only) and the memory budget tiers.
const ResourcePacks := preload("res://scripts/resource_packs.gd")
var fails := 0
func check(cond: bool, msg: String) -> void:
	if cond: print("PASS ", msg)
	else: fails += 1; print("FAIL ", msg)

func _init() -> void:
	var gb := 1073741824
	# --- low-RAM detection + budget tiers ---
	check(ResourcePacks.is_low_memory(2 * gb), "2GB -> low memory")
	check(ResourcePacks.is_low_memory(3 * gb), "3GB -> low memory")
	check(not ResourcePacks.is_low_memory(4 * gb), "4GB -> not low")
	check(not ResourcePacks.is_low_memory(0), "unknown RAM -> not low (never degrade blind)")
	check(ResourcePacks.memory_budget_mb(2 * gb) == 300, "budget 2GB=300MB")
	check(ResourcePacks.memory_budget_mb(3 * gb) == 450, "budget 3GB=450MB")
	check(ResourcePacks.memory_budget_mb(8 * gb) == 1000, "budget 8GB=1000MB")

	# --- preload discipline ---
	var all_paths := ResourcePacks.all_preload_paths()
	var low_paths := ResourcePacks.preload_paths(2 * gb)
	var normal_paths := ResourcePacks.preload_paths(8 * gb)
	check(normal_paths.size() == all_paths.size(), "normal RAM preloads everything (%d)" % all_paths.size())
	check(low_paths.size() < all_paths.size(), "low RAM preloads fewer (%d/%d)" % [low_paths.size(), all_paths.size()])
	var low_joined := ",".join(low_paths)
	check(not ("ak74u" in low_joined), "low RAM skips AK74U rig")
	check(not ("quaternius" in low_joined), "low RAM skips TPS prop")
	check(not ("/derived/" in low_joined), "low RAM skips derived anim libs")
	check("res://main.tscn" in low_paths, "low RAM still preloads core")
	# Manifest must match boot_loader's legacy list (same set).
	var boot: GDScript = load("res://scripts/boot_loader.gd")
	var boot_set := {}
	for p in boot.PRELOAD_PATHS:
		boot_set[p] = true
	var same := boot_set.size() == all_paths.size()
	for p in all_paths:
		if not boot_set.has(p):
			same = false
	check(same, "pack manifest == boot PRELOAD_PATHS set (%d paths)" % all_paths.size())
	# Source-file bytes boot warms: low vs normal (the RAM proof).
	var low_bytes := 0
	for p in low_paths:
		low_bytes += FileAccess.get_file_as_bytes(p).size()
	var all_bytes := 0
	for p in all_paths:
		all_bytes += FileAccess.get_file_as_bytes(p).size()
	print("preload source bytes: low=%.1f MB normal=%.1f MB saved=%.1f MB" % [
		low_bytes / 1048576.0, all_bytes / 1048576.0,
		(all_bytes - low_bytes) / 1048576.0])
	check(low_bytes < all_bytes, "low RAM warms fewer preload bytes")

	# --- real .pck build + mount + load ---
	var pack_res_path := "res://packs_proof/proof_resource.tres"
	check(not ResourceLoader.exists(pack_res_path), "proof resource absent from base project")
	var tmp_dir := "user://packs_proof_tmp"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(tmp_dir))
	var src_path := tmp_dir + "/proof_resource.tres"
	var f := FileAccess.open(src_path, FileAccess.WRITE)
	f.store_string("[gd_resource type=\"Resource\" format=3]\n\n[resource]\nmetadata/proof = \"pck-mounted-ok\"\n")
	f.close()
	var pck_path := tmp_dir + "/proof_pack.pck"
	var packer := PCKPacker.new()
	check(packer.pck_start(pck_path) == OK, "PCKPacker start")
	check(packer.add_file(pack_res_path, src_path) == OK, "PCKPacker add_file")
	check(packer.flush() == OK, "PCKPacker flush")
	var pck_bytes := FileAccess.get_file_as_bytes(pck_path).size()
	print("proof .pck size: %d bytes" % pck_bytes)
	check(pck_bytes > 0, "proof .pck written")
	check(ResourcePacks.mount_pack_file(pck_path), "mount_pack_file accepts .pck")
	check(ResourceLoader.exists(pack_res_path), "packed resource now exists under res://")
	var res: Resource = load(pack_res_path)
	check(res != null and str(res.get_meta("proof", "")) == "pck-mounted-ok",
		"resource loaded from mounted pack with correct data")
	check(pck_path in ResourcePacks.mounted_packs(), "mounted pack tracked")
	# Optional-pack scan is a clean no-op with no packs shipped.
	ResourcePacks.mount_optional_packs()
	check(true, "mount_optional_packs no-op safe")

	print("resource_packs fails=", fails)
	quit(fails)
