extends SceneTree
## Probe CC0 candidate GLBs: AABB, tris, materials. Run headless.
const CANDIDATES := [
	"res://assets/props/zombie-quarantine-streets/zombie-quarantine-streets-shipping-container-barricade-f9f58463.glb",
	"res://assets/props/zombie-quarantine-streets/zombie-quarantine-streets-sealed-supply-crate-e2af1a24.glb",
	"res://assets/props/zombie-quarantine-streets/zombie-quarantine-streets-fuel-drum-pair-8591f276.glb",
	"res://assets/props/zombie-quarantine-streets/zombie-quarantine-streets-concrete-jersey-barrier-fe81cf2f.glb",
	"res://assets/props/zombie-quarantine-streets/zombie-quarantine-streets-diesel-generator-b63e7795.glb",
	"res://assets/props/zombie-quarantine-streets/zombie-quarantine-streets-empty-cable-reel-aabe27c2.glb",
	"res://assets/props/zombie-quarantine-streets/zombie-quarantine-streets-sandbag-wall-6c08585c.glb",
	"res://assets/props/zombie-quarantine-streets/zombie-quarantine-streets-chain-fence-bay-014919d4.glb",
	"res://assets/props/zombie-quarantine-streets/zombie-quarantine-streets-inspection-canopy-9a6fb56c.glb",
	"res://assets/props/zombie-quarantine-streets/zombie-quarantine-streets-guard-booth-0f9d35d9.glb",
	"res://assets/props/zombie-quarantine-streets/zombie-quarantine-streets-searchlight-tower-a4ecd9f5.glb",
	"res://assets/props/zombie-quarantine-streets/zombie-quarantine-streets-checkpoint-gate-b1b5f991.glb",
	"res://assets/props/zombie-quarantine-streets/zombie-quarantine-streets-stacked-road-plates-ff335a1c.glb",
	"res://assets/props/zombie-quarantine-streets/zombie-quarantine-streets-water-filled-barrier-23d455a1.glb",
	"res://assets/props/kenney-survival-kit/barrel.glb",
	"res://assets/props/kenney-platformer-kit/crate-strong.glb",
	"res://assets/props/kenney-city-kit-roads/construction-barrier.glb",
	"res://assets/iron-rift/models/sandbags.glb",
	"res://assets/iron-rift/models/jersey_barrier.glb",
]

func _init() -> void:
	for path in CANDIDATES:
		var doc := GLTFDocument.new()
		var state := GLTFState.new()
		if doc.append_from_file(path, state) != OK:
			print("PROBE FAIL ", path)
			continue
		var scene := doc.generate_scene(state) as Node3D
		var aabb := AABB()
		var first := true
		var tris := 0
		var mats := {}
		for m in scene.find_children("*", "MeshInstance3D", true, false):
			var mi := m as MeshInstance3D
			var t := Transform3D.IDENTITY
			var n := mi as Node3D
			while n != null and n != scene:
				t = n.transform * t
				n = n.get_parent() as Node3D
			var ga: AABB = t * mi.get_aabb()
			aabb = ga if first else aabb.merge(ga)
			first = false
			for surf in mi.mesh.get_surface_count():
				tris += mi.mesh.surface_get_arrays(surf)[Mesh.ARRAY_INDEX].size() / 3 \
					if mi.mesh.surface_get_arrays(surf)[Mesh.ARRAY_INDEX] != null \
					else mi.mesh.surface_get_arrays(surf)[Mesh.ARRAY_VERTEX].size() / 3
				var mat := mi.mesh.surface_get_material(surf) as StandardMaterial3D
				if mat != null:
					mats[str(mat.albedo_color) + (" tex" if mat.albedo_texture else "")] = true
		print("PROBE ", path.get_file(), " size=", aabb.size.snapped(Vector3.ONE * 0.01),
			" pos=", aabb.position.snapped(Vector3.ONE * 0.01),
			" tris=", tris, " mats=", mats.keys())
	quit()
