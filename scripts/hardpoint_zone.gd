## HardpointZone — the world visual for the active hill.
##
## Three cheap unshaded meshes (floor disc + ring + beacon pillar)
## and one billboard label: no lights, no particles, no per-frame
## allocation — the 2019-phone floor governs. Colour language is
## shared with the HUD: team 1 cyan, team 2 orange-red, neutral
## white-cyan, contested white pulse. No yellow anywhere.
## Presentation only: scoring lives in MatchController.
class_name HardpointZone
extends Node3D

const COL_NEUTRAL := Color(0.75, 0.95, 1.0)
const COL_TEAM1 := Color(0.15, 0.75, 1.0)
const COL_TEAM2 := Color(1.0, 0.32, 0.05)
const COL_CONTESTED := Color(1.0, 1.0, 1.0)

var _disc: MeshInstance3D
var _ring: MeshInstance3D
var _beacon: MeshInstance3D
var _label: Label3D
var _disc_mat: StandardMaterial3D
var _ring_mat: StandardMaterial3D
var _beacon_mat: StandardMaterial3D
var _contested := false
var _pulse_t := 0.0
var _base_color := COL_NEUTRAL

func _ready() -> void:
	_disc_mat = _make_mat(0.16)
	_ring_mat = _make_mat(0.85)
	_beacon_mat = _make_mat(0.10)
	_disc = MeshInstance3D.new()
	_disc.name = "HillDisc"
	var disc_mesh := CylinderMesh.new()
	disc_mesh.top_radius = 1.0
	disc_mesh.bottom_radius = 1.0
	disc_mesh.height = 0.06
	disc_mesh.radial_segments = 40
	disc_mesh.material = _disc_mat
	_disc.mesh = disc_mesh
	_disc.position.y = 0.04
	add_child(_disc)
	_ring = MeshInstance3D.new()
	_ring.name = "HillRing"
	var ring_mesh := TorusMesh.new()
	ring_mesh.inner_radius = 0.94
	ring_mesh.outer_radius = 1.0
	ring_mesh.rings = 40
	ring_mesh.ring_segments = 6
	ring_mesh.material = _ring_mat
	_ring.mesh = ring_mesh
	_ring.position.y = 0.07
	add_child(_ring)
	_beacon = MeshInstance3D.new()
	_beacon.name = "HillBeacon"
	var beacon_mesh := CylinderMesh.new()
	beacon_mesh.top_radius = 0.32
	beacon_mesh.bottom_radius = 0.32
	beacon_mesh.height = 9.0
	beacon_mesh.radial_segments = 12
	beacon_mesh.material = _beacon_mat
	_beacon.mesh = beacon_mesh
	_beacon.position.y = 4.5
	add_child(_beacon)
	_label = Label3D.new()
	_label.name = "HillLabel"
	_label.text = "HARDPOINT"
	_label.font_size = 64
	_label.pixel_size = 0.006
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.no_depth_test = true
	_label.outline_size = 16
	_label.outline_modulate = Color(0, 0, 0, 0.85)
	_label.position.y = 2.9
	add_child(_label)
	visible = false

func _make_mat(alpha: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(COL_NEUTRAL, alpha)
	mat.no_depth_test = false
	return mat

## Place + colour the zone from MatchController.get_objective_state().
func set_state(state: Dictionary) -> void:
	if _disc == null:
		return # _ready has not run yet; main re-sends every tick.
	var pos: Vector3 = state.get("hill_position", Vector3.ZERO)
	global_position = pos + Vector3(0.0, 0.02, 0.0)
	var radius := float(state.get("hill_radius", 4.5))
	_disc.scale = Vector3(radius, 1.0, radius)
	_ring.scale = Vector3(radius, 1.0, radius)
	_contested = bool(state.get("hill_contested", false))
	var holder := int(state.get("hill_holder", 0))
	_base_color = COL_CONTESTED if _contested else \
		COL_TEAM1 if holder == 1 else \
		COL_TEAM2 if holder == 2 else COL_NEUTRAL
	var hill_no := int(state.get("hill_index", 0)) + 1
	_label.text = "◆ HARDPOINT %d%s" % [hill_no,
		"  CONTESTED" if _contested else ""]
	_apply_color(_base_color, 1.0)
	visible = true

## Domination point visual: same disc/ring/beacon, letter label,
## owner colour, capture meter as a % while it is being taken,
## contested white pulse. `point` is one entry of
## MatchController.get_objective_state()["points"].
func set_point_state(point: Dictionary) -> void:
	if _disc == null:
		return
	var pos: Vector3 = point.get("position", Vector3.ZERO)
	global_position = pos + Vector3(0.0, 0.02, 0.0)
	var radius := float(point.get("radius", 4.5))
	_disc.scale = Vector3(radius, 1.0, radius)
	_ring.scale = Vector3(radius, 1.0, radius)
	_contested = bool(point.get("contested", false))
	var owner := int(point.get("owner", 0))
	var meter := float(point.get("meter", 0.0))
	# Colour follows the meter once a capture is under way, so the
	# ring flips to the attacking team before ownership does.
	var showing := owner
	if absf(meter) > 0.02 and absf(meter) < 0.98:
		showing = 1 if meter > 0.0 else 2
	_base_color = COL_CONTESTED if _contested else \
		COL_TEAM1 if showing == 1 else \
		COL_TEAM2 if showing == 2 else COL_NEUTRAL
	var letter := String(point.get("letter", "?"))
	var suffix := ""
	if _contested:
		suffix = "  CONTESTED"
	elif absf(meter) > 0.02 and absf(meter) < 0.98:
		suffix = "  %d%%" % int(round(absf(meter) * 100.0))
	_label.text = "◆ %s%s" % [letter, suffix]
	_apply_color(_base_color, 1.0)
	visible = true

func hide_zone() -> void:
	visible = false

func _apply_color(c: Color, pulse: float) -> void:
	_disc_mat.albedo_color = Color(c, 0.22 * pulse)
	_ring_mat.albedo_color = Color(c, 0.85)
	_beacon_mat.albedo_color = Color(c, 0.16 * pulse)
	_label.modulate = c

func _process(delta: float) -> void:
	if not visible or not _contested:
		return
	# Contested pulse: alpha only, no scale churn on the phone.
	_pulse_t += delta
	_apply_color(_base_color, 0.65 + 0.35 * sin(_pulse_t * 7.0))
