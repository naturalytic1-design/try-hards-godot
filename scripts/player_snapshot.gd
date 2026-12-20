## PlayerSnapshot — ENGINE-SPEC §6/§8 replicated player state, one
## struct for every consumer: remote players (Step 7 netcode feeds
## these from the wire), offline bots (feed locally now), replay and
## the WorldModel drive path. Position/yaw/pitch plus the state the
## AnimationTree needs (movement state, weapon id/state, stance,
## speed) so a remote body animates from replicated state, never
## from the sender's input.
##
## PlayerSnapshot.Buffer is the §6 smoothing: render 100 ms behind
## the newest snapshot, interpolate between the bracketing pair,
## extrapolate at most 150 ms on packet loss, then freeze. It never
## snaps inside a stream; a respawn/teleport is an explicit reset()
## by the caller (the one documented exception — interpolating a
## respawn across the map would drag the body through walls).
class_name PlayerSnapshot
extends RefCounted

## Stance values (hitbox scale + anim branch). Kept separate from
## movement_state: a sliding player is stance SLIDE, a crouch-walk
## is CROUCH, prone/downed/dead lying is PRONE.
enum Stance { STAND, CROUCH, PRONE, SLIDE }

var time := 0.0 # sender clock, seconds (monotonic per stream)
var tick := 0 # authoritative sim tick this snapshot describes (§8)
var position := Vector3.ZERO
var yaw := 0.0 # body yaw, radians
var pitch := 0.0 # aim pitch, radians (+ = looking up)
var movement_state := 0 # CharacterAnimation.RemoteState
var weapon_id := "" # GunData.gun_id ("" = unknown/none)
var weapon_state := 0 # PlayerCombat.WeaponState
var stance: int = Stance.STAND
var speed := 0.0 # horizontal m/s
var move_dir := Vector2(0.0, 1.0) # body-local (strafe, forward)
var ads := false
var lean := 0.0 # -1..1
var ladder_dir := 0 # -1 down, 0 idle/none, +1 up
var outfit_id := "default"
var alive := true
var ammo := 0 # rounds in magazine (§8 replicated set)
var health := 100
var armor := 0
var downed := false # Phase 4: bleeding out, revivable

func duplicate_snapshot() -> PlayerSnapshot:
	var s := PlayerSnapshot.new()
	s.time = time
	s.tick = tick
	s.position = position
	s.yaw = yaw
	s.pitch = pitch
	s.movement_state = movement_state
	s.weapon_id = weapon_id
	s.weapon_state = weapon_state
	s.stance = stance
	s.speed = speed
	s.move_dir = move_dir
	s.ads = ads
	s.lean = lean
	s.ladder_dir = ladder_dir
	s.outfit_id = outfit_id
	s.alive = alive
	s.ammo = ammo
	s.health = health
	s.armor = armor
	s.downed = downed
	return s

## Interpolated copy between a (older) and b (newer) at t in 0..1.
## Discrete fields (states, ids, alive) come from b once t >= 0.5,
## else a — a state change lands mid-interval, never smeared.
static func lerp_snapshot(a: PlayerSnapshot, b: PlayerSnapshot, t: float) -> PlayerSnapshot:
	var s := (b if t >= 0.5 else a).duplicate_snapshot()
	s.time = lerpf(a.time, b.time, t)
	s.position = a.position.lerp(b.position, t)
	s.yaw = lerp_angle(a.yaw, b.yaw, t)
	s.pitch = lerpf(a.pitch, b.pitch, t)
	s.speed = lerpf(a.speed, b.speed, t)
	s.move_dir = a.move_dir.lerp(b.move_dir, t)
	s.lean = lerpf(a.lean, b.lean, t)
	return s

## Wire/dict form (Step 7 transport + tests). Keys are the field
## names; missing keys keep defaults so an older sender still parses.
func to_dict() -> Dictionary:
	return {
		"time": time, "tick": tick, "position": position, "yaw": yaw, "pitch": pitch,
		"movement_state": movement_state, "weapon_id": weapon_id,
		"weapon_state": weapon_state, "stance": stance, "speed": speed,
		"move_dir": move_dir,
		"ads": ads, "lean": lean, "ladder_dir": ladder_dir,
		"outfit_id": outfit_id, "alive": alive,
		"ammo": ammo, "health": health, "armor": armor, "downed": downed,
	}

static func from_dict(d: Dictionary) -> PlayerSnapshot:
	var s := PlayerSnapshot.new()
	s.time = float(d.get("time", 0.0))
	s.tick = int(d.get("tick", 0))
	s.position = d.get("position", Vector3.ZERO)
	s.yaw = float(d.get("yaw", 0.0))
	s.pitch = float(d.get("pitch", 0.0))
	s.movement_state = int(d.get("movement_state", 0))
	s.weapon_id = String(d.get("weapon_id", ""))
	s.weapon_state = int(d.get("weapon_state", 0))
	s.stance = int(d.get("stance", Stance.STAND))
	s.speed = float(d.get("speed", 0.0))
	s.move_dir = d.get("move_dir", Vector2(0.0, 1.0))
	s.ads = bool(d.get("ads", false))
	s.lean = float(d.get("lean", 0.0))
	s.ladder_dir = int(d.get("ladder_dir", 0))
	s.outfit_id = String(d.get("outfit_id", "default"))
	s.alive = bool(d.get("alive", true))
	s.ammo = int(d.get("ammo", 0))
	s.health = int(d.get("health", 100))
	s.armor = int(d.get("armor", 0))
	s.downed = bool(d.get("downed", false))
	return s

## §6 interpolation buffer. Feed push() as snapshots arrive (any
## rate; 20-30 Hz per §8), read sample(now) once per render frame.
## `now` is the same clock the snapshot times use.
class Buffer:
	extends RefCounted

	const INTERP_DELAY_SECS := 0.100 # render 100 ms behind (§6)
	const EXTRAP_MAX_SECS := 0.150 # extrapolate at most 150 ms, then freeze
	const MAX_SNAPSHOTS := 64 # ~2-3 s at 20-30 Hz; older are dropped

	var _snaps: Array[PlayerSnapshot] = []

	func push(snap: PlayerSnapshot) -> void:
		if snap == null:
			return
		# Out-of-order / duplicate times cannot bracket; drop them
		# (unreliable transport reorders — Step 7).
		if not _snaps.is_empty() and snap.time <= _snaps[-1].time:
			return
		_snaps.append(snap.duplicate_snapshot())
		while _snaps.size() > MAX_SNAPSHOTS:
			_snaps.pop_front()

	## Teleport/respawn: drop history so the next sample is the new
	## spot, not a 100 ms drag across the map. The ONLY snap.
	func reset(snap: PlayerSnapshot = null) -> void:
		_snaps.clear()
		if snap != null:
			_snaps.append(snap.duplicate_snapshot())

	func count() -> int:
		return _snaps.size()

	func newest() -> PlayerSnapshot:
		return _snaps[-1] if not _snaps.is_empty() else null

	## The snapshot to render at clock `now`, or null if none yet.
	func sample(now: float) -> PlayerSnapshot:
		if _snaps.is_empty():
			return null
		var render_time := now - INTERP_DELAY_SECS
		if render_time <= _snaps[0].time:
			return _snaps[0].duplicate_snapshot()
		for i in range(1, _snaps.size()):
			if render_time <= _snaps[i].time:
				var a := _snaps[i - 1]
				var b := _snaps[i]
				var span := b.time - a.time
				var t := 1.0 if span <= 0.0 else clampf((render_time - a.time) / span, 0.0, 1.0)
				return PlayerSnapshot.lerp_snapshot(a, b, t)
		# Past the newest snapshot: packet loss. Extrapolate with the
		# last measured velocity for at most EXTRAP_MAX_SECS, then
		# freeze exactly where extrapolation stopped.
		var last := _snaps[-1]
		var out := last.duplicate_snapshot()
		if _snaps.size() >= 2:
			var prev := _snaps[-2]
			var span := last.time - prev.time
			# Only extrapolate from a plausible packet interval: a
			# sub-30 ms step is a teleport/poke, and its implied
			# velocity (e.g. 72 rad/s yaw) would fling the body.
			if span >= 0.03:
				var extra := clampf(render_time - last.time, 0.0, EXTRAP_MAX_SECS)
				var velocity := (last.position - prev.position) / span
				if velocity.length() > 9.0:
					velocity = velocity.normalized() * 9.0
				out.position = last.position + velocity * extra
				var yaw_rate := clampf(wrapf(last.yaw - prev.yaw, -PI, PI) / span, -4.0, 4.0)
				out.yaw = last.yaw + yaw_rate * extra
				out.time = last.time + extra
		return out
