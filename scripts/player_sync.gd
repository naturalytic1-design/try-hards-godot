## PlayerSync — one networked player puppet.
##
## Every peer in a match has one PlayerSync node per player, all under
## NetManager/Players/<peer_id>, so RPCs route by identical paths:
##   - The LOCAL player's node (is_local=true) is logic-only: no body, no
##     visual, collision layer 0 (it sits inside the real PlayerMovement
##     and must never catch the local player's own hitscan). It is the
##     endpoint that sends state to the server and receives health.
##   - A REMOTE player's node is a visible hittable puppet: capsule body
##     on collision layer 2 (same as bots, so player_combat.gd's hitscan
##     hits it), a capsule mesh + name label, and it interpolates toward
##     the state the server relays. Its apply_damage() is the interface
##     the local hitscan already calls — in a match it routes to the
##     server instead of applying locally.
##
## Authority: the host (peer 1) owns all health/kills. State flows
## client -> server -> all (the server relays _rpc_state); health/kills
## flow server -> all via _rpc_health / _rpc_score. State packets never
## carry health — a stale unreliable packet must never resurrect a player
## after a reliable health update.
class_name PlayerSync
extends CharacterBody3D

signal health_changed(health: float)
signal died
## The server says WE were killed by <shooter_peer_id>. Fires BEFORE the
## local death flow (combat.apply_damage(0.0) -> died), so the lead can
## record the attacker first and the MatchController credits the right
## killer instead of "WORLD". Only fires on the local node.
signal killed_by(shooter_peer_id: int)

var peer_id := 0
var player_name := "Player"
var is_local := false
var net_manager: TryHardsNetManager = null

var health := GameConfig.MAX_HEALTH
var kills := 0

## Set while mirroring a server health update into the local combat, so
## NetManager's health watcher does not echo it back to the server.
var _applying_server_health := false

var _target_position := Vector3.ZERO
var _target_yaw := 0.0
var _target_pitch := 0.0
var _has_target := false
var _shape: CollisionShape3D = null
var _label: Label3D = null

const INTERP_RATE := 12.0 # /s; snap instead when further than this
const SNAP_DISTANCE := 6.0

func _ready() -> void:
	collision_mask = 0
	if is_local:
		# Logic-only endpoint: never hittable, never visible.
		collision_layer = 0
		return
	collision_layer = 2
	_build_body()
	_build_visual()

func _process(delta: float) -> void:
	if is_local or not _has_target:
		return
	var dist: float = global_position.distance_to(_target_position)
	if dist > SNAP_DISTANCE:
		global_position = _target_position
	else:
		global_position = global_position.lerp(_target_position, minf(1.0, delta * INTERP_RATE))
	rotation.y = lerp_angle(rotation.y, _target_yaw, minf(1.0, delta * INTERP_RATE))

func _build_body() -> void:
	_shape = CollisionShape3D.new()
	_shape.name = "CollisionShape3D"
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.4
	capsule.height = 1.8
	_shape.shape = capsule
	_shape.position = Vector3(0.0, 0.9, 0.0)
	add_child(_shape)

func _build_visual() -> void:
	# Placeholder body (the lead swaps this for the Cinevva rig): a
	# capsule in a per-player colour + a floating name label.
	var mesh_inst := MeshInstance3D.new()
	mesh_inst.name = "BodyMesh"
	var capsule_mesh := CapsuleMesh.new()
	capsule_mesh.radius = 0.4
	capsule_mesh.height = 1.8
	mesh_inst.mesh = capsule_mesh
	var mat := StandardMaterial3D.new()
	var hue := fmod(float(peer_id % 10) * 0.13 + 0.05, 1.0)
	mat.albedo_color = Color.from_hsv(hue, 0.7, 0.85)
	mat.roughness = 0.6
	mesh_inst.material_override = mat
	mesh_inst.position = Vector3(0.0, 0.9, 0.0)
	add_child(mesh_inst)
	_label = Label3D.new()
	_label.name = "NameLabel"
	_label.text = player_name
	_label.position = Vector3(0.0, 2.2, 0.0)
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.font_size = 64
	_label.modulate = Color.WHITE
	_label.outline_size = 12
	_label.outline_modulate = Color.BLACK
	add_child(_label)

## Called by the owning peer every physics tick (throttled to 20 Hz by
## NetManager). Clients send to the server; the server relays to all.
func broadcast_state(pos: Vector3, yaw: float, pitch: float) -> void:
	if net_manager == null or not net_manager.is_in_match():
		return
	if net_manager.is_server():
		rpc("_rpc_state", peer_id, pos, yaw, pitch)
	else:
		rpc_id(1, "_rpc_state_to_server", pos, yaw, pitch)

## Snap to a state immediately (tests + first sighting of a remote player).
func set_state_direct(pos: Vector3, yaw: float, pitch: float) -> void:
	global_position = pos
	rotation.y = yaw
	_target_position = pos
	_target_yaw = yaw
	_target_pitch = pitch
	_has_target = true

## The hitscan interface (player_combat.gd calls collider.apply_damage).
## In a match the damage goes to the server; standalone it applies here.
func apply_damage(amount: float, _headshot: bool, _from_pos: Vector3 = Vector3.ZERO) -> bool:
	if net_manager != null and net_manager.is_in_match():
		if net_manager.is_server():
			return net_manager._apply_damage_authoritative(peer_id, amount, _headshot, net_manager.local_peer_id())
		net_manager.report_hit(peer_id, amount, _headshot)
		return false # kill (if any) is confirmed async via _rpc_health
	health = maxf(health - amount, 0.0)
	health_changed.emit(health)
	if health <= 0.0:
		died.emit()
		return true
	return false

## Apply a server health update (mirror into the local combat when this
## node is the local player; hide/disable dead remote puppets).
func apply_remote_health(new_health: float, killed: bool, _shooter_peer_id: int) -> void:
	health = new_health
	if is_local and net_manager != null and net_manager._combat != null:
		var combat: PlayerCombat = net_manager._combat
		_applying_server_health = true
		combat.health = new_health
		combat.health_changed.emit(new_health)
		if killed and not combat.is_dead:
			# Name the killer BEFORE driving the death flow: the
			# MatchController credits the kill to the last attacker
			# recorded via record_damage, and died fires synchronously
			# inside apply_damage(0.0) below.
			killed_by.emit(_shooter_peer_id)
			# Drive the standard death/respawn flow (deaths+1, respawn timer).
			combat.apply_damage(0.0, false, Vector3.ZERO)
		_applying_server_health = false
	visible = new_health > 0.0
	if _shape != null:
		_shape.disabled = new_health <= 0.0
	if net_manager != null:
		net_manager.player_health_updated.emit(peer_id, new_health)

# ---------------------------------------------------------------- RPCs
# Client -> server calls are "any_peer" (the caller is not the node's
# authority); server -> all calls are "any_peer" too, and their handlers
# only accept the server (sender id 1) — or 0 for direct test calls.

## Client -> server: my new state. Server applies it locally and relays.
@rpc("any_peer", "unreliable")
func _rpc_state_to_server(pos: Vector3, yaw: float, pitch: float) -> void:
	if net_manager == null or not net_manager.is_server():
		return
	var sender := multiplayer.get_remote_sender_id()
	if sender <= 0:
		sender = peer_id
	_target_position = pos
	_target_yaw = yaw
	_target_pitch = pitch
	_has_target = true
	net_manager._update_registry_state(sender, pos, yaw, pitch)
	rpc("_rpc_state", sender, pos, yaw, pitch)

## Server relay -> all: peer <peer_id> is at (pos, yaw, pitch).
@rpc("any_peer", "unreliable")
func _rpc_state(relayed_peer_id: int, pos: Vector3, yaw: float, pitch: float) -> void:
	var sender := multiplayer.get_remote_sender_id()
	if sender != 0 and sender != 1:
		return # only the server relays state
	if net_manager == null or relayed_peer_id == net_manager.local_peer_id():
		return # our own echo; the local player is driven by input, not net
	_target_position = pos
	_target_yaw = yaw
	_target_pitch = pitch
	_has_target = true
	net_manager._update_registry_state(relayed_peer_id, pos, yaw, pitch)

## Server -> all: peer <peer_id>'s health is now new_health.
@rpc("any_peer", "reliable")
func _rpc_health(new_health: float, killed: bool, shooter_peer_id: int) -> void:
	var sender := multiplayer.get_remote_sender_id()
	if sender != 0 and sender != 1:
		return
	apply_remote_health(new_health, killed, shooter_peer_id)

## Server -> all: peer <peer_id> has <new_kills> kills.
@rpc("any_peer", "reliable")
func _rpc_score(scored_peer_id: int, new_kills: int) -> void:
	var sender := multiplayer.get_remote_sender_id()
	if sender != 0 and sender != 1:
		return
	kills = new_kills
	if net_manager != null:
		net_manager._update_registry_kills(scored_peer_id, new_kills)
		net_manager.score_updated.emit(scored_peer_id, new_kills)

## Any peer -> server: shooter hit target for <damage>.
@rpc("any_peer", "reliable")
func _rpc_damage_request(target_peer_id: int, damage: float, headshot: bool, shooter_peer_id: int) -> void:
	if net_manager == null or not net_manager.is_server():
		return
	var sender := multiplayer.get_remote_sender_id()
	var shooter := sender if sender > 0 else shooter_peer_id
	net_manager._apply_damage_authoritative(target_peer_id, damage, headshot, shooter)

## Server -> shooter only: your shot landed (hitmarker + score feed).
## victim_peer_id names the player the shot killed (0 when it did not
## kill) — the client records the kill from this id.
@rpc("any_peer", "reliable")
func _rpc_hit_confirmed(damage: float, headshot: bool, killed: bool, victim_peer_id: int) -> void:
	if net_manager == null or peer_id != net_manager.local_peer_id():
		return
	net_manager.remote_hit_confirmed.emit(damage, headshot, killed, victim_peer_id)

## Client -> server: my health changed locally (grenade self-damage).
@rpc("any_peer", "reliable")
func _rpc_report_health(new_health: float) -> void:
	if net_manager == null or not net_manager.is_server():
		return
	var sender := multiplayer.get_remote_sender_id()
	if sender <= 0:
		sender = peer_id
	net_manager._server_set_health(sender, new_health)

## Client -> server: I respawned, reset my health.
@rpc("any_peer", "reliable")
func _rpc_respawned() -> void:
	if net_manager == null or not net_manager.is_server():
		return
	var sender := multiplayer.get_remote_sender_id()
	if sender <= 0:
		sender = peer_id
	net_manager._server_set_health(sender, GameConfig.MAX_HEALTH)
