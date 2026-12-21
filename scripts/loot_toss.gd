## LootToss — physics-ish scatter arc for death loot
## (Patrick 2026-12-21): item pops out of the body, arcs, and
## settles TIGHT around the death spot (never far). Pure
## kinematic parabola, no rigid body cost on a 2019 phone.
class_name LootToss
extends Node

const MAX_SCATTER_M := 1.4 # tight around death spot, hard cap
const TOSS_SECS := 0.45

var _from := Vector3.ZERO
var _to := Vector3.ZERO
var _t := 0.0
var _active := false

## Start tossing `item` from `from` toward a tight offset.
## angle/dist are clamped so loot can never fly far.
static func scatter(item: Node3D, from: Vector3, angle: float,
		dist: float) -> LootToss:
	var toss := LootToss.new()
	toss.name = "LootToss"
	item.add_child(toss)
	var d := clampf(dist, 0.0, MAX_SCATTER_M)
	toss._from = from
	toss._to = from + Vector3(cos(angle), 0.0, sin(angle)) * d
	toss._to.y = from.y
	toss._active = true
	item.global_position = from
	return toss

func _process(delta: float) -> void:
	if not _active:
		return
	var item := get_parent() as Node3D
	if item == null:
		queue_free()
		return
	_t += delta
	var u := clampf(_t / TOSS_SECS, 0.0, 1.0)
	var pos := _from.lerp(_to, u)
	pos.y += sin(u * PI) * 0.55 # pop up, settle down
	item.global_position = pos
	item.rotation.y += delta * 6.0 * (1.0 - u) # tumble, easing out
	if u >= 1.0:
		item.global_position = _to
		_active = false
		queue_free()

func is_active() -> bool:
	return _active

func target() -> Vector3:
	return _to
