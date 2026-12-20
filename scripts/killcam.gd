## Killcam — Phase 7 (Patrick 2026-12-20): InputFrame replay lite.
##
## Recording: every tracked combatant (local player + bots) is
## sampled at 20 Hz into a 4.5 s ring: eye position, view yaw/
## pitch, the InputFrame buttons/move the sim consumed that tick,
## weapon kind, alive. 20 Hz x 4.5 s x ~21 bodies is ~1900 small
## dictionaries worst case — phone-safe, and sampling is one
## dictionary write per body per sample, no per-frame cost.
##
## Replay (lite, honest): the world is NOT re-simulated and no
## body is moved — the live match keeps running under the respawn
## timer. A dedicated camera retraces the killer's recorded eye
## path/aim for the last seconds before the kill, so you see the
## shot from the killer's POV, with a KILLCAM banner + SKIP button.
## It ends on skip, on replay end, or on respawn, whichever first;
## respawn timing is never delayed by the killcam.
##
## Killer identification is exact where the sim knows it: every
## tracked combat's damage_dealt names the victim, so the last
## attacker of the local player is recorded as it happens. LAN
## remote killers are tracked from the replicated state packets
## themselves (register_remote + ingest_remote_sample, fed by
## NetManager's 20 Hz relay: eye pos/yaw/pitch/weapon params only,
## no bone transforms, no invented input buttons) and named by
## the server death event (note_attacker), so a remote killer's
## run-up replays from their real replicated aim path.
class_name Killcam
extends Node

signal replay_finished # skip / end / respawn: main restores the camera

const SAMPLE_HZ := 20.0
const WINDOW_SECS := 4.5 # ring depth kept
const REPLAY_SECS := 3.0 # shown: the run-up to the kill
const MIN_REPLAY_SECS := 0.6 # less history than this = no replay

var _tracked: Dictionary = {} # id -> {movement, combat, name}
var _ring: Array = [] # [{t, id, pos, yaw, pitch, buttons, move, weapon, alive}]
var _time := 0.0
var _sample_acc := 0.0
var _last_attacker_id := ""
var _last_attack_at := -99.0
var _last_attack_weapon := -1

var _camera: Camera3D = null
var _overlay: CanvasLayer = null
var _banner: Label = null
var _skip_button: Button = null
var _replaying := false
var _replay_samples: Array = []
var _replay_t := 0.0
var _replay_from := 0.0 # ring-time the replay starts at
var killer_name := "" # diagnostics/tests
var _hidden_killer_body: Node3D = null # hidden during replay
var replay_count := 0

func _ready() -> void:
	_camera = Camera3D.new()
	_camera.name = "KillcamCamera"
	_camera.fov = GameConfig.DEFAULT_FOV
	_camera.near = 0.05
	_camera.far = 170.0
	_camera.current = false
	# Own-legs layer (3) culled: the victim's legs are for their
	# own camera only, never the killer's replay.
	_camera.cull_mask = 0xFFFFF & ~(1 << 2)
	add_child(_camera)
	_build_overlay()
	set_process(true)

## Track a combatant. Idempotent per id; bots register as they
## spawn, the local player once at match wiring.
func register(id: String, movement: PlayerMovement,
		combat: PlayerCombat, display_name: String) -> void:
	if id == "" or movement == null or _tracked.has(id):
		return
	_tracked[id] = {"movement": movement, "combat": combat,
		"name": display_name, "remote": false, "body": null}
	if combat != null:
		combat.damage_dealt.connect(_on_damage_dealt.bind(id))

## Track a LAN remote player. There is no local movement/combat
## sim for them — samples arrive from the replicated state relay
## (ingest_remote_sample). `body` is their PlayerSync puppet,
## hidden during their replay so it does not fill the eye camera.
## Re-registering updates name/body (puppet respawns per match).
func register_remote(id: String, display_name: String,
		body: Node3D = null) -> void:
	if id == "" or id == "local":
		return
	if _tracked.has(id):
		var entry: Dictionary = _tracked[id]
		if bool(entry.get("remote", false)):
			entry["name"] = display_name
			if body != null:
				entry["body"] = body
		return
	_tracked[id] = {"movement": null, "combat": null,
		"name": display_name, "remote": true, "body": body}

## Stop tracking (peer left / bot despawned). Ring samples stay
## but can no longer replay — the killer is gone.
func unregister(id: String) -> void:
	_tracked.erase(id)
	if _last_attacker_id == id:
		_last_attacker_id = ""
		_last_attack_weapon = -1

func is_tracked(id: String) -> bool:
	return _tracked.has(id)

## One replicated state sample for a remote player (20 Hz relay).
## `pos` is the body origin from the state packet; the eye rides
## 1.55 m up, matching the local sampler's fallback. Buttons/move
## are honestly unknown over LAN (0/ZERO — the replay camera only
## needs pos/yaw/pitch, and inventing input would be a fake).
func ingest_remote_sample(id: String, pos: Vector3, yaw: float,
		pitch: float, weapon_kind: int = -1,
		alive: bool = true) -> void:
	if not _tracked.has(id) or not pos.is_finite() \
			or is_nan(yaw) or is_nan(pitch):
		return
	_ring.append({
		"t": _time, "id": id, "pos": pos + Vector3.UP * 1.55,
		"yaw": yaw, "pitch": pitch, "buttons": 0,
		"move": Vector2.ZERO, "weapon": weapon_kind,
		"alive": alive,
	})
	_prune_ring()

## The server named our attacker (LAN death event / killed_by):
## attribution for a killer whose damage never ran through a
## local combat. weapon_kind -1 keeps any weapon already noted
## for the same attacker (killed_by carries no weapon).
func note_attacker(id: String, weapon_kind: int = -1) -> void:
	if id == "" or id == "local":
		return
	if _last_attacker_id != id or weapon_kind >= 0:
		_last_attack_weapon = weapon_kind
	_last_attacker_id = id
	_last_attack_at = _time

func tracked_count() -> int:
	return _tracked.size()

func sample_count() -> int:
	return _ring.size()

func is_replaying() -> bool:
	return _replaying

func last_attacker_id() -> String:
	return _last_attacker_id

func _on_damage_dealt(victim_id: String, _damage: float,
		_zone: String, _killed: bool, attacker_id: String) -> void:
	if victim_id == "local" and attacker_id != "local":
		_last_attacker_id = attacker_id
		_last_attack_at = _time
		var entry: Dictionary = _tracked.get(attacker_id, {})
		var combat := entry.get("combat") as PlayerCombat
		_last_attack_weapon = combat.current_weapon if combat != null else -1

func _process(delta: float) -> void:
	_time += delta
	_sample_acc += delta
	if _sample_acc >= 1.0 / SAMPLE_HZ:
		_sample_acc = 0.0
		_sample_all()
	if _replaying:
		_advance_replay(delta)

func _prune_ring() -> void:
	var cutoff := _time - WINDOW_SECS
	while not _ring.is_empty() and float(_ring[0]["t"]) < cutoff:
		_ring.pop_front()

func _sample_all() -> void:
	for id in _tracked:
		var entry: Dictionary = _tracked[id]
		if bool(entry.get("remote", false)):
			continue # fed by ingest_remote_sample, not the local sim
		var movement := entry["movement"] as PlayerMovement
		if movement == null or not is_instance_valid(movement):
			continue
		var combat := entry["combat"] as PlayerCombat
		var eye := movement.global_position + Vector3.UP * 1.55
		var yaw := 0.0
		var pitch := 0.0
		if movement.view_rig != null:
			eye = movement.view_rig.global_position
			yaw = movement.view_rig.rotation.y
			pitch = movement.view_rig.rotation.x
		var frame: InputFrame = movement.current_frame
		_ring.append({
			"t": _time, "id": id, "pos": eye, "yaw": yaw, "pitch": pitch,
			"buttons": frame.buttons if frame != null else 0,
			"move": frame.move if frame != null else Vector2.ZERO,
			"weapon": combat.current_weapon if combat != null else -1,
			"alive": combat == null or not combat.is_dead,
		})
	_prune_ring()

## Samples for one id inside [from_t, to_t], time-ordered.
func samples_for(id: String, from_t: float, to_t: float) -> Array:
	var out: Array = []
	for s in _ring:
		if s["id"] == id and float(s["t"]) >= from_t \
				and float(s["t"]) <= to_t:
			out.append(s)
	return out

## Start the replay for a local death at ring-time now. Returns
## false (death cam only) when the killer is unknown, untracked,
## or there is not enough recorded run-up.
func start_replay() -> bool:
	if _replaying or _last_attacker_id == "":
		return false
	if _time - _last_attack_at > 6.0:
		return false # stale attribution (suicide/fall after a fight)
	var entry: Dictionary = _tracked.get(_last_attacker_id, {})
	if entry.is_empty():
		return false
	_replay_from = _time - REPLAY_SECS
	_replay_samples = samples_for(_last_attacker_id, _replay_from, _time)
	if _replay_samples.size() < int(MIN_REPLAY_SECS * SAMPLE_HZ):
		return false
	killer_name = String(entry.get("name", _last_attacker_id))
	# The killer's own TPS body would fill its eye camera
	# (frame-checked); hide it for the replay, restore after.
	# Remote killers hide their PlayerSync puppet the same way.
	var killer_movement := entry.get("movement") as PlayerMovement
	if killer_movement != null and killer_movement.world_model != null:
		_hidden_killer_body = killer_movement.world_model
	elif entry.get("body") is Node3D \
			and is_instance_valid(entry["body"]):
		_hidden_killer_body = entry["body"]
	if _hidden_killer_body != null:
		_hidden_killer_body.visible = false
	# Weapon for the banner: noted at the kill, else the last
	# replicated sample's weapon kind.
	if _last_attack_weapon < 0 and not _replay_samples.is_empty():
		_last_attack_weapon = int(
			_replay_samples[_replay_samples.size() - 1].get("weapon", -1))
	_replaying = true
	_replay_t = 0.0
	replay_count += 1
	_camera.current = true
	_overlay.visible = true
	var weapon_name := ""
	if _last_attack_weapon >= 0:
		weapon_name = "  •  " + String(
			WeaponDefs.for_kind(_last_attack_weapon).get("name", ""))
	_banner.text = "KILLCAM — killed by %s%s" % [killer_name, weapon_name]
	_apply_replay_pose(0.0)
	return true

## Interpolated killer eye pose at replay offset `dt` seconds.
## Pure over the recorded samples: tests read it directly.
func replay_pose_at(dt: float) -> Dictionary:
	if _replay_samples.is_empty():
		return {}
	var target_t := _replay_from + clampf(dt, 0.0, REPLAY_SECS)
	var prev: Dictionary = _replay_samples[0]
	for s in _replay_samples:
		if float(s["t"]) >= target_t:
			var span := float(s["t"]) - float(prev["t"])
			var f := 0.0 if span <= 0.0 else clampf(
				(target_t - float(prev["t"])) / span, 0.0, 1.0)
			return {
				"pos": (prev["pos"] as Vector3).lerp(s["pos"], f),
				"yaw": lerp_angle(float(prev["yaw"]), float(s["yaw"]), f),
				"pitch": lerpf(float(prev["pitch"]), float(s["pitch"]), f),
				"buttons": int(s["buttons"]),
			}
		prev = s
	var last: Dictionary = _replay_samples[_replay_samples.size() - 1]
	return {"pos": last["pos"], "yaw": last["yaw"],
		"pitch": last["pitch"], "buttons": int(last["buttons"])}

func _advance_replay(delta: float) -> void:
	_replay_t += delta
	if _replay_t >= REPLAY_SECS:
		stop_replay()
		return
	_apply_replay_pose(_replay_t)

func _apply_replay_pose(dt: float) -> void:
	var pose := replay_pose_at(dt)
	if pose.is_empty():
		return
	_camera.global_position = pose["pos"]
	_camera.rotation = Vector3(float(pose["pitch"]), float(pose["yaw"]), 0.0)

## Skip button / respawn / replay end all land here. Safe to call
## when not replaying (respawn always calls it).
func stop_replay() -> void:
	if not _replaying:
		return
	_replaying = false
	_camera.current = false
	_overlay.visible = false
	if _hidden_killer_body != null and is_instance_valid(_hidden_killer_body):
		_hidden_killer_body.visible = true
	_hidden_killer_body = null
	replay_finished.emit()

func _build_overlay() -> void:
	_overlay = CanvasLayer.new()
	_overlay.name = "KillcamOverlay"
	_overlay.layer = 25 # above HUD (10), below settings (30)
	_overlay.visible = false
	add_child(_overlay)
	var font: Font = preload("res://fonts/JetBrainsMono-Bold.ttf")
	_banner = Label.new()
	_banner.name = "KillcamBanner"
	_banner.add_theme_font_override("font", font)
	_banner.add_theme_font_size_override("font_size", 34)
	_banner.add_theme_color_override("font_color", Color(1, 1, 1, 0.95))
	_banner.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	_banner.add_theme_constant_override("outline_size", 8)
	_banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner.set_anchors_preset(Control.PRESET_CENTER_TOP)
	# Below the health/stamina bars (frame-checked: y=36 overlapped them).
	_banner.position = Vector2(-500, 150)
	_banner.size = Vector2(1000, 48)
	_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay.add_child(_banner)
	_skip_button = Button.new()
	_skip_button.name = "KillcamSkip"
	_skip_button.text = "SKIP"
	_skip_button.add_theme_font_override("font", font)
	_skip_button.add_theme_font_size_override("font_size", 30)
	_skip_button.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	# Above the ammo counter (frame-checked overlap at -120).
	_skip_button.position = Vector2(-470, -150)
	_skip_button.size = Vector2(220, 72)
	_skip_button.pressed.connect(stop_replay)
	_overlay.add_child(_skip_button)
