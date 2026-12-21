## TracerPool — fake tracers as pooled stretched meshes (CODM lesson, Ask 12).
## One raycast per shot; the tracer is a thin unshaded box from the muzzle
## to the hit point (or to max range on a miss), visible for ~0.1 s, then
## reused. No particles — on the Compatibility renderer GPUParticles
## silently fail, and a mesh is cheaper than a particle system anyway.
## One pool is shared by the player and all 4 bots (created by main.gd).
## Inactive tracers are hidden + process_mode DISABLED + never cast
## shadows, and the pool set_process(false) while idle — zero callbacks
## per frame until the next shot (same contract as EffectsManager).
class_name TracerPool
extends Node3D

const POOL_SIZE := 6
const TRACER_LIFETIME := 0.14 # fades out; at 15 fps 0.08 was a single frame
## Patrick 2026-12-17: tracer as thin as possible — 4 mm, bright
## unshaded so it still reads, never blocks the view.
const TRACER_THICKNESS := 0.004

var _tracers: Array[MeshInstance3D] = []
var _timers: Array[float] = []
var _next := 0

func _ready() -> void:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(1.0, 0.62, 0.30, 0.9) # orange-white; NO yellow (Patrick 2026-12-20)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var mesh := BoxMesh.new()
	mesh.size = Vector3(TRACER_THICKNESS, TRACER_THICKNESS, 1.0) # 1 m long, scaled to the shot
	for i in POOL_SIZE:
		var t := MeshInstance3D.new()
		t.mesh = mesh
		# B2: per-tracer material — the shared one made every
		# tracer's fade write the same albedo alpha (last writer
		# won, all tracers faded in lockstep with the oldest).
		t.material_override = mat.duplicate()
		t.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(t)
		_deactivate(t)
		_tracers.append(t)
		_timers.append(0.0)
	set_process(false) # idle pool: zero callbacks until the first shot


static func _activate(t: MeshInstance3D) -> void:
	t.process_mode = Node.PROCESS_MODE_INHERIT
	t.visible = true


static func _deactivate(t: MeshInstance3D) -> void:
	t.visible = false
	t.process_mode = Node.PROCESS_MODE_DISABLED

## Show a tracer from `from` to `to` for TRACER_LIFETIME. Round-robins
## the pool, so a burst of shots never allocates.
func fire(from: Vector3, to: Vector3) -> void:
	var dist: float = from.distance_to(to)
	if dist < 0.5:
		return
	var idx: int = _next
	var t: MeshInstance3D = _tracers[idx]
	_next = (_next + 1) % POOL_SIZE
	var mid: Vector3 = (from + to) * 0.5
	t.global_transform = Transform3D(Basis.looking_at(to - from), mid)
	t.scale = Vector3(1.0, 1.0, dist)
	(t.material_override as StandardMaterial3D).albedo_color.a = 0.9
	_activate(t)
	_timers[idx] = TRACER_LIFETIME
	set_process(true)

func _process(delta: float) -> void:
	var any_live := false
	for i in _tracers.size():
		if _timers[i] > 0.0:
			_timers[i] -= delta
			if _timers[i] <= 0.0:
				_deactivate(_tracers[i])
			else:
				any_live = true
				var m := _tracers[i].material_override as StandardMaterial3D
				m.albedo_color.a = 0.9 * clampf(_timers[i] / TRACER_LIFETIME, 0.0, 1.0)
	if not any_live:
		set_process(false) # idle again: zero callbacks until next shot
