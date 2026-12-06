extends SceneTree

const FILES := [
	"res://assets/characters/character-ual-standard.glb",
	"res://assets/characters/character-ual2-standard.glb",
]

func _scn_present() -> bool:
	for f in ["character-ual-standard", "character-ual2-standard"]:
		var found := false
		for name in DirAccess.get_files_at("res://.godot/imported/"):
			if name.begins_with(f) and name.ends_with(".scn"):
				found = true
		if not found:
			return false
	return true

func _init() -> void:
	print("[REIMPORT-TREE] init")
	call_deferred("_do")

func _do() -> void:
	var fs = EditorInterface.get_resource_filesystem()
	# 1. Wait for the scan to finish (up to 540 s).
	var waited := 0.0
	while fs.is_scanning() and waited < 540.0:
		await process_frame
		waited += 0.1
		if int(waited) % 60 == 0 and int(waited * 10) % 600 == 0:
			print("[REIMPORT-TREE] still scanning at ", int(waited), "s")
	print("[REIMPORT-TREE] scan done, is_scanning=", fs.is_scanning(), " waited=", int(waited), "s")
	# 2. Force reimport of the two GLBs.
	fs.reimport_files(PackedStringArray(FILES))
	print("[REIMPORT-TREE] reimport_files called")
	# 3. Poll for .scn (up to 420 s).
	waited = 0.0
	while waited < 420.0:
		await process_frame
		waited += 0.1
		if _scn_present():
			print("[REIMPORT-TREE] both .scn present after ", int(waited), "s")
			quit(0)
			return
		if int(waited) % 60 == 0 and int(waited * 10) % 600 == 0:
			print("[REIMPORT-TREE] still waiting for .scn at ", int(waited), "s")
	print("[REIMPORT-TREE] TIMEOUT waiting for .scn")
	quit(3)
