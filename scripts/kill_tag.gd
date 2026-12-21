## KillTag — world visual for one Kill Confirmed tag.
##
## Floating spinning diamond + floor ring + short beacon, the
## HardpointZone colour language from the LOCAL team's perspective:
## enemy tag orange-red (collect = confirm), friendly tag cyan
## (collect = deny). Cheap unshaded meshes, no lights/particles,
## pooled by main.gd. Presentation only: rules live in
## MatchController. No yellow anywhere.
class_name KillTag
extends Node3D

const COL_CONFIRM := Color(1.0, 0.32, 0.05) # enemy tag: take it, score.
const COL_DENY := Color(0.15, 0.75, 1.0) # friendly tag: take it, deny.

var _diamond: Node3D
var _ring_mat: StandardMaterial3D
var _gem_mat: StandardMaterial3D
var _beacon_mat: StandardMaterial3D
var _label: Label3D
var _t := 0.0
var tag_id := -1

func _ready() -> void:
	_gem_mat = _make_mat(0.95)
	_ring_mat = _make_mat(0.8)
	_beacon_mat = _make_mat(0.22)
	_diamond = Node3D.new()
	_diamond.name = "TagDiamond"
	_diamond.position.y = 1.0
	add_child(_diamond)
	# Octahedron from two 4-sided cones point-to-point.
	for flip in [1.0, -1.0]:
		var cone := MeshInstance3D.new()
		var mesh := CylinderMesh.new()
		mesh.top_radius = 0.0
		mesh.bottom_radius = 0.44
		mesh.height = 0.64
		mesh.radial_segments = 4
		mesh.material = _gem_mat
		cone.mesh = mesh
		cone.position.y = 0.32 * flip
		if flip < 0.0:
			cone.rotation.x = PI
		_diamond.add_child(cone)
	var ring := MeshInstance3D.new()
	ring.name = "TagRing"
	var ring_mesh := TorusMesh.new()
	ring_mesh.inner_radius = 0.66
	ring_mesh.outer_radius = 0.76
	ring_mesh.rings = 28
	ring_mesh.ring_segments = 6
	ring_mesh.material = _ring_mat
	ring.mesh = ring_mesh
	ring.position.y = 0.06
	add_child(ring)
	var beacon := MeshInstance3D.new()
	beacon.name = "TagBeacon"
	var beacon_mesh := CylinderMesh.new()
	beacon_mesh.top_radius = 0.11
	beacon_mesh.bottom_radius = 0.11
	beacon_mesh.height = 3.2
	beacon_mesh.radial_segments = 8
	beacon_mesh.material = _beacon_mat
	beacon.mesh = beacon_mesh
	beacon.position.y = 1.6
	add_child(beacon)
	_label = Label3D.new()
	_label.name = "TagLabel"
	_label.text = "◆"
	_label.font_size = 96
	_label.pixel_size = 0.005
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.no_depth_test = true
	_label.outline_size = 14
	_label.outline_modulate = Color(0, 0, 0, 0.85)
	_label.position.y = 2.05
	add_child(_label)
	visible = false

func _make_mat(alpha: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(COL_CONFIRM, alpha)
	return mat

## Place + colour from one MatchController objective-state tag.
## `local_team` decides confirm (enemy) vs deny (friendly) colour.
func set_tag(tag: Dictionary, local_team: int) -> void:
	if _diamond == null:
		return # _ready has not run yet; main re-sends every tick.
	tag_id = int(tag.get("id", -1))
	var pos: Vector3 = tag.get("position", Vector3.ZERO)
	global_position = pos + Vector3(0.0, 0.02, 0.0)
	var col := COL_DENY if int(tag.get("team", 0)) == local_team else COL_CONFIRM
	_gem_mat.albedo_color = Color(col, 0.95)
	_ring_mat.albedo_color = Color(col, 0.8)
	_beacon_mat.albedo_color = Color(col, 0.22)
	_label.modulate = col
	visible = true

func hide_tag() -> void:
	tag_id = -1
	visible = false

func _process(delta: float) -> void:
	if not visible or _diamond == null:
		return
	_t += delta
	_diamond.rotation.y = _t * 2.4
	_diamond.position.y = 1.0 + sin(_t * 3.2) * 0.10
