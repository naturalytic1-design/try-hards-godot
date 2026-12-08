## PlayerMovement — port of Unity Assets/Scripts/Player/PlayerMovement.cs
## (which ported wz-rust/src/player/movement.rs, Bevy + bevy_ahoy).
## One MoveInput, two frontends: keyboard/mouse and the touch joystick
## both feed the same fields (see touch_ui.gd).
##
## Rules carried over:
## - BO6 OMNIMOVEMENT: sprint / tac sprint / slide / dive in ANY direction,
##   same speed, no penalty. Slide direction = velocity/input direction, NOT
##   where the camera faces. Pull the stick DOWN = sprint backwards.
## - Walk ~4.8 (87% stick), sprint 5.5 (full deflection), tac 7.0 (past edge).
## - Slide: sprinting > 5.0 m/s + Crouch. Starts at 120% of sprint (6.6 m/s),
##   1.2 s, near-zero friction, hipfire allowed, ADS allowed (BO6 core).
##   Downhill slides gain speed, steep uphill ends the slide.
## - Slide-cancel: jump mid-slide keeps momentum into a bunny hop (and
##   stands the player up, explicitly); sprint again cancels back to
##   full sprint (STAND, speed kept); ADS engages mid-slide and survives
##   the cancel (BO6 core).
## - Tac sprint + slide share ONE stamina pool (3 s tac, slide costs 0.25,
##   lockout until pool refills past half, knife out = unlimited).
## - Bunny hop: hold Jump = auto re-jump on landing. Landing from a real
##   jump clamps speed to sprint and holds off re-jump for 0.35 s.
## - Dive: sprint + hold Crouch 0.25 s, or jump then hold Crouch in the air.
## - G-slide: jump, hold Crouch through the landing = +38% slide boost.
## - Mantle: hold Jump near a ledge up to 1.4 m (low <= 1.1 m, med above).
##   Mantle takes priority over the jump when a ledge is in reach, and
##   the climb is SCRIPTED (Pose.MANTLE persists ~0.5-0.65 s, body
##   interpolated pull-up then swing-over) — never a teleport.
## - Drop shot: fire + Crouch drops straight to prone while still shooting.
## - Low poses (Phase 2): hold Crouch on the ground to crouch; hold it
##   0.25 s while crouched to drop to prone; release Crouch to stand
##   back up (prone -> crouch -> stand); sprint + move input stands the
##   player up from crouch or prone. Prone entered by firing (drop-shot)
##   or a dive landing is STICKY — release does not stand you up; a fresh
##   Crouch tap, sprint or jump exits. Prone ADS recoil mult 0.6
##   (prone_ads_recoil_mult; combat reads it, movement only exposes it).
## - Eye heights: stand 1.7, crouch 1.2, slide 0.7, prone 0.5; eased over
##   0.15 s. FOV kick: +5 sprint, +8 tac, +10 slide, eased at 8/s.
##   Camera rolls into slides.
class_name PlayerMovement
extends CharacterBody3D

enum Pose { STAND, CROUCH, SLIDE, PRONE, DIVE, MANTLE }

signal stepped # Combat stream: a footstep (audio hook) — emitted every 2.2 m of ground travel.

## References (wired by main.gd).
@export var view_rig: Node3D # yaw/pitch; the camera is its child
@export var viewmodel: Node3D # first-person gun, lowered on tac sprint
@export var character_anim: Node # CharacterAnimation driver (optional for the player)

## Input (one MoveInput, two frontends).
var move_input := Vector2.ZERO # -1..1, direction = movement dir, magnitude = speed
var jump_held := false
var crouch_held := false
var crouch_pressed := false # edge: set true for one frame by the frontend
var sprint_held := false # tac sprint: Shift / stick past edge / Sprint btn
var knife_out := false

var current_pose: int = Pose.STAND
var speed := 0.0
var stamina := 1.0 # 0..1 shared tac+slide pool
var is_tac_sprinting := false
# ADS state, fed every physics frame by TouchUI from combat.is_ads.
# The sprint/tac camera tilt is zeroed while ADS is active so the tilt
# never fights the ADS camera.
var ads_active := false
# Prone ADS recoil multiplier (GameConfig.PRONE_ADS_RECOIL_MULT): the
# steadiest ADS pose. Movement only EXPOSES it — combat/viewmodel apply
# it (player_combat.gd / viewmodel.gd touch, left for the lead).
var prone_ads_recoil_mult: float = GameConfig.PRONE_ADS_RECOIL_MULT

var is_sliding: bool:
	get:
		return current_pose == Pose.SLIDE

## Slide progress 0..1 for the viewmodel (Stream D weapon cant hooks
## onto this — it only READS it). 0 = not sliding / slide just
## started, 1 = slide about to end. Driven by _slide_timer counting
## SLIDE_SECS down to 0; G-slide restarts the same timer.
var slide_progress: float:
	get:
		if current_pose != Pose.SLIDE or GameConfig.SLIDE_SECS <= 0.0:
			return 0.0
		return clampf(1.0 - _slide_timer / GameConfig.SLIDE_SECS, 0.0, 1.0)

var _vertical_speed := 0.0
var _slide_timer := 0.0
var _slide_cooldown := 0.0
var _dive_cooldown := 0.0
var _land_slow_timer := 0.0
var _crouch_hold_timer := 0.0
var _air_time := 0.0
var _stamina_locked_out := false
var _prev_sprint_held := false # edge memory for the slide-cancel: a sprint
	# already held when the slide starts must NOT cancel it in the same
	# frame — only a FRESH sprint press after the slide starts cancels.
var _just_jumped := false # set on the frame the jump fires: the landing branch must not eat it (floor snap still reads grounded that frame)
var _prone_hold_timer := 0.0 # Crouch held while CROUCHED: 0.25 s drops to prone
var _prone_hold_exit := false # PRONE entered by HOLDING Crouch exits on release; PRONE entered by drop-shot / dive landing is sticky (needs a Crouch tap, sprint or jump)
var _mantle_timer := 0.0 # scripted climb progress (seconds)
var _mantle_duration := GameConfig.MANTLE_CLIMB_SECS
var _mantle_from := Vector3.ZERO # climb start (feet at the ledge base)
var _mantle_to := Vector3.ZERO # climb end (feet on the ledge top)
var _eye_height := GameConfig.STAND_VIEW_HEIGHT
var _fov_kick := 0.0
var _camera_roll := 0.0
var _slide_dir := Vector3.FORWARD
var _was_grounded := true
var _camera: Camera3D
var _step_accum := 0.0 # metres travelled since the last stepped emit.

func _ready() -> void:
	floor_snap_length = 0.5
	floor_max_angle = deg_to_rad(50.0)
	if view_rig != null:
		_camera = view_rig.get_node_or_null("Camera3D") as Camera3D
		view_rig.position = Vector3(0.0, _eye_height, 0.0)

func _physics_process(delta: float) -> void:
	# ROUND 2 D2: _camera was never resolved. _ready() runs when
	# main.gd add_child()s the player (main.gd:659), BEFORE view_rig
	# is assigned (main.gd:681) and BEFORE the Camera3D is created
	# (main.gd:674-680), so the `if view_rig != null` guard in
	# _ready() always fails and _camera stays null for the whole
	# match — the FOV kick in _update_fov_and_roll (guarded by
	# `if _camera != null`) never runs. Resolve lazily here, once
	# view_rig exists. (Does NOT fix the jump render — the viewport's
	# camera was already correct; this only revives the FOV kick.)
	if _camera == null and view_rig != null:
		_camera = view_rig.get_node_or_null("Camera3D") as Camera3D
	# Sprint rising edge, sampled FIRST (before the MANTLE early
	# return, so the memory stays in step on every frame): the
	# slide-cancel below fires on this edge only. A tac sprint held
	# through the slide start is not a fresh press.
	var sprint_pressed: bool = sprint_held and not _prev_sprint_held
	_prev_sprint_held = sprint_held
	# NOTE: Godot forward is -Z. move_input.y = +1 means forward (stick up),
	# so the basis maps (x, 0, -y) to world space.
	# wish_dir is a DIRECTION (normalised): the stick magnitude lives in
	# wish_mag only. Normalising only when length > 1 applied the magnitude
	# twice (0.87 stick walked at 4.16 instead of 4.8) — caught by the
	# GUT walk-speed test, 2026-12-03.
	var wish_dir: Vector3 = (transform.basis * Vector3(move_input.x, 0.0, -move_input.y))
	if wish_dir.length_squared() > 0.0001:
		wish_dir = wish_dir.normalized()
	var wish_mag: float = clampf(move_input.length(), 0.0, 1.0)

	# --- Mantle climb: the pose persists across frames while the body is
	# interpolated up and over the ledge. No gravity, no jump, no slide
	# while climbing; the shared tail (timers / pose height / FOV / anim)
	# still runs, then this frame returns.
	if current_pose == Pose.MANTLE:
		_update_mantle(delta)
		_slide_cooldown -= delta
		_dive_cooldown -= delta
		_land_slow_timer -= delta
		crouch_pressed = false
		_update_pose_height(delta)
		_update_fov_and_roll(delta)
		if character_anim != null and character_anim.has_method("drive"):
			character_anim.drive(self)
		return

	# --- Stamina pool (tac sprint + slide share it) ---
	var want_tac: bool = sprint_held and wish_mag > 0.9 and current_pose != Pose.SLIDE \
		and current_pose != Pose.PRONE and not _stamina_locked_out
	if want_tac:
		is_tac_sprinting = true
		if not knife_out:
			stamina -= delta / GameConfig.TAC_STAMINA_SECS
		if stamina <= 0.0:
			stamina = 0.0
			_stamina_locked_out = true
			is_tac_sprinting = false
	else:
		is_tac_sprinting = false
		if not want_tac:
			stamina = minf(1.0, stamina + delta / GameConfig.TAC_STAMINA_REGEN_SECS)
		if stamina >= GameConfig.TAC_STAMINA_LOCKOUT_RELEASE:
			_stamina_locked_out = false

	# --- Target speed: walk 4.8 at ~87% deflection, sprint 5.5 full, tac 7.0 ---
	var target_speed: float = GameConfig.TAC_SPRINT_SPEED if is_tac_sprinting else lerpf(0.0, GameConfig.RUN_SPEED, wish_mag)
	if current_pose == Pose.CROUCH:
		target_speed = GameConfig.CROUCH_WALK_SPEED
	if current_pose == Pose.PRONE:
		target_speed = GameConfig.PRONE_SPEED

	# --- Slide start: sprinting (> 5.0) + Crouch tap, any direction ---
	if crouch_pressed and speed > GameConfig.SLIDE_MIN_SPEED and _slide_cooldown <= 0.0 \
		and current_pose != Pose.SLIDE and current_pose != Pose.PRONE:
		_start_slide(wish_dir)

	# --- Low poses: hold Crouch to crouch, hold it longer to go prone,
	# release (or sprint) to stand back up. The missing edges from the
	# Phase 1 audit — without these the low poses were a dead end: the
	# only way out of CROUCH/PRONE was jumping, and crouch-walk was only
	# reachable by sliding first.
	if is_on_floor() and current_pose != Pose.SLIDE and current_pose != Pose.DIVE:
		if current_pose == Pose.STAND:
			if crouch_held and not sprint_held and speed <= GameConfig.SLIDE_MIN_SPEED:
				current_pose = Pose.CROUCH
				_prone_hold_timer = 0.0
		elif current_pose == Pose.CROUCH:
			if sprint_held and wish_mag > 0.5:
				_stand_up() # sprinting stands the player up (fixes stuck-crouch after a slide ends on its timer)
				_prone_hold_timer = 0.0
			elif crouch_held:
				_prone_hold_timer += delta
				if _prone_hold_timer >= GameConfig.CROUCH_TO_PRONE_SECS:
					current_pose = Pose.PRONE
					_prone_hold_exit = true # entered by holding Crouch: release exits
					_prone_hold_timer = 0.0
			else:
				_stand_up() # release Crouch: back on feet
				_prone_hold_timer = 0.0
		elif current_pose == Pose.PRONE:
			if sprint_held and wish_mag > 0.5:
				_stand_up() # sprinting from prone stands the player up
				_prone_hold_timer = 0.0
			elif crouch_pressed:
				current_pose = Pose.CROUCH # fresh Crouch tap exits sticky prone
				_prone_hold_timer = 0.0
			elif _prone_hold_exit and not crouch_held:
				current_pose = Pose.CROUCH # release Crouch exits hold-entered prone
				_prone_hold_timer = 0.0

	# --- Slide update ---
	# Edge-triggered cancel: only a FRESH sprint press after the slide
	# started cancels it. Sprint already held when the slide starts
	# (the tac sprint that got you INTO the slide) must not cancel it
	# in the same frame — the old level-triggered check did exactly
	# that (Stream C Phase 1: stamina charged, pose never SLIDE).
	if current_pose == Pose.SLIDE and sprint_pressed and wish_mag > 0.5:
		# Slide-cancel into sprint: back on feet, slide speed kept
		# (tac sprint engages from here if sprint is still held).
		_end_slide()
		_stand_up()
	if current_pose == Pose.SLIDE:
		_slide_timer -= delta
		var grade: float = _downhill_grade()
		if grade < -GameConfig.SLIDE_MAX_UPHILL_GRADE:
			_slide_timer = 0.0
		var steer: Vector3 = wish_dir * GameConfig.SLIDE_STEER
		var horizontal: Vector3 = Vector3(velocity.x, 0.0, velocity.z)
		horizontal = horizontal.lerp(_slide_dir * speed + steer * speed, delta * 2.0)
		velocity.x = horizontal.x
		velocity.z = horizontal.z
		if _slide_timer <= 0.0:
			_end_slide()
		# Hold Crouch 0.25 s mid-slide = dive
		if crouch_held:
			_crouch_hold_timer += delta
			if _crouch_hold_timer >= GameConfig.DIVE_HOLD_SECS:
				_start_dive()
		else:
			_crouch_hold_timer = 0.0
	else:
		# Quake-style movement (BUILD 11, Stream A — port of the COD
		# Movement in Godot 4 doMove(), Movement.cs): ground friction
		# first (a speed-dependent drop), then accelerate along the
		# wish direction with an addspeed clamp. The clamp is what
		# keeps every state's speed cap exact — accel can never push
		# past target_speed, and excess speed (bhop momentum) is only
		# bled off by friction, never yanked down. In the air there is
		# no friction and accel is 30% of ground, so air control
		# exists but cannot steer like ground movement.
		var horizontal: Vector3 = Vector3(velocity.x, 0.0, velocity.z)
		if is_on_floor():
			horizontal = _apply_ground_friction(horizontal, delta)
		var accel_mult: float = GameConfig.MOVE_AIR_ACCEL_MULT if not is_on_floor() \
			else GameConfig.MOVE_TAC_ACCEL_MULT if is_tac_sprinting \
			else GameConfig.MOVE_SPRINT_ACCEL_MULT if (current_pose == Pose.STAND and wish_mag > 0.9) else 1.0
		# NOTE: the sprint mult keys off actually sprinting (standing
		# + full stick), not raw stick deflection — a crouch-walk at
		# full stick is not a sprint and must ramp at the full rate
		# (caught by the BUILD 11 crouch-walk cap test: with the mult
		# on deflection alone it took 20+ frames to reach 2.5).
		horizontal = _accelerate(horizontal, wish_dir, target_speed, accel_mult, delta)
		# Air strafing: in air, clamp to bhop max speed (Source-style, little air accel)
		if not is_on_floor():
			horizontal = horizontal.limit_length(GameConfig.BHOP_MAX_SPEED)
		velocity.x = horizontal.x
		velocity.z = horizontal.z

	# --- Jump / bunny hop: hold Jump = re-jump the instant you land.
	# Mantle takes priority over the jump when a ledge is in reach
	# (BO6): try the climb first, only jump if no mantle started.
	if jump_held and is_on_floor() and _land_slow_timer <= 0.0:
		if _try_mantle():
			pass # climbing — the MANTLE branch drives the next frames
		else:
			_vertical_speed = _jump_speed(GameConfig.JUMP_HEIGHT)
			_was_grounded = false
			_just_jumped = true # the landing branch must not eat this jump on its own first frame (floor snap still reads grounded)
			if current_pose == Pose.SLIDE:
				_end_slide()
				_stand_up() # slide-cancel into a bunny hop: explicit, no fall-through
			elif current_pose == Pose.PRONE or current_pose == Pose.CROUCH:
				_stand_up()

	# --- Gravity + landing ---
	_vertical_speed -= GameConfig.GRAVITY * delta
	velocity.y = _vertical_speed
	move_and_slide()
	# Godot's move_and_slide already applies velocity; keep our vertical in sync.
	_vertical_speed = velocity.y
	speed = Vector2(velocity.x, velocity.z).length()

	if is_on_floor() and not _just_jumped:
		if not _was_grounded:
			# Landed: Warzone landing slowdown — clamp to sprint, hold off re-jump.
			if _air_time > GameConfig.GSLIDE_MIN_AIR_SECS and crouch_held:
				_start_gslide() # G-slide: Crouch held through a real landing
			else:
				var horizontal: Vector3 = Vector3(velocity.x, 0.0, velocity.z).limit_length(GameConfig.RUN_SPEED)
				velocity.x = horizontal.x
				velocity.z = horizontal.z
				_land_slow_timer = GameConfig.BHOP_LAND_SLOW_SECS
			_air_time = 0.0
			if current_pose == Pose.DIVE:
				_land_prone()
		_vertical_speed = -0.5 # ground snap
	elif not is_on_floor():
		_air_time += delta
	_just_jumped = false
	_was_grounded = is_on_floor()

	# --- Footsteps: every 2.2 m of ground travel while moving ---
	if is_on_floor() and speed > 0.5:
		_step_accum += speed * delta
		if _step_accum >= 2.2:
			_step_accum = 0.0
			stepped.emit()

	# --- Timers ---
	_slide_cooldown -= delta
	_dive_cooldown -= delta
	_land_slow_timer -= delta
	crouch_pressed = false

	_update_pose_height(delta)
	_update_fov_and_roll(delta)
	if character_anim != null and character_anim.has_method("drive"):
		character_anim.drive(self)

	# --- Arena bounds (invariant: the player never leaves the arena) ---
	global_position.x = clampf(global_position.x, -GameConfig.ARENA_HALF, GameConfig.ARENA_HALF)
	global_position.z = clampf(global_position.z, -GameConfig.ARENA_HALF, GameConfig.ARENA_HALF)
	if global_position.y < GameConfig.KILL_HEIGHT:
		global_position = Vector3(0.0, 1.2, -27.0)
		velocity = Vector3.ZERO

func drop_shot() -> void:
	# Drop shot: fire + Crouch drops straight to prone while still shooting.
	if current_pose == Pose.STAND or current_pose == Pose.CROUCH:
		current_pose = Pose.PRONE
		_prone_hold_exit = false # sticky prone: entered by firing, not by holding Crouch — release does not stand you up (a fresh Crouch tap, sprint or jump exits)
		velocity *= 0.3

func _start_slide(dir: Vector3) -> void:
	current_pose = Pose.SLIDE
	_slide_dir = dir.normalized() if dir.length_squared() > 0.01 else -transform.basis.z
	# 120% of sprint, along the slide direction (NOT camera forward)
	var horizontal: Vector3 = _slide_dir * (GameConfig.RUN_SPEED * GameConfig.SLIDE_SPEED_BOOST + 1.1)
	velocity.x = horizontal.x
	velocity.z = horizontal.z
	_slide_timer = GameConfig.SLIDE_SECS
	stamina = maxf(0.0, stamina - GameConfig.SLIDE_STAMINA_COST)
	if stamina <= 0.0:
		_stamina_locked_out = true
	_crouch_hold_timer = 0.0

func _end_slide() -> void:
	if current_pose != Pose.SLIDE:
		return
	current_pose = Pose.CROUCH
	_slide_cooldown = GameConfig.SLIDE_COOLDOWN_SECS
	_slide_timer = 0.0

func _start_dive() -> void:
	if _dive_cooldown > 0.0:
		return
	current_pose = Pose.DIVE
	_dive_cooldown = GameConfig.DIVE_COOLDOWN_SECS
	var horizontal: Vector3 = Vector3(velocity.x, 0.0, velocity.z) + _slide_dir * GameConfig.DIVE_FORWARD_BOOST
	velocity.x = horizontal.x
	velocity.z = horizontal.z
	_vertical_speed = GameConfig.DIVE_UP_SPEED # horizontal superman, not a hop

func _land_prone() -> void:
	current_pose = Pose.PRONE
	_prone_hold_exit = false # sticky prone, same as a drop-shot: release does not stand you up

func _start_gslide() -> void:
	# Landing momentum converts to a +38% slide boost instead of a flat landing.
	current_pose = Pose.SLIDE
	_slide_dir = Vector3(velocity.x, 0.0, velocity.z).normalized()
	var horizontal: Vector3 = _slide_dir * (speed * GameConfig.GSLIDE_BOOST)
	velocity.x = horizontal.x
	velocity.z = horizontal.z
	_slide_timer = GameConfig.SLIDE_SECS

func _stand_up() -> void:
	current_pose = Pose.STAND

func _try_mantle() -> bool:
	# Mantle: hold Jump near a ledge (documented window 0.7–1.4 m above
	# feet). Two forward rays — the low one (feet + 0.55 m) sees ledges
	# the old chest ray (feet + 1.2 m) passed clean over, so the window
	# is really 0.7–1.4 m now, not 1.2–1.4 m; the high ray is the
	# fallback for a low obstacle in front of a taller face. The
	# downward ray starts above the max mantle height, 0.35 m past the
	# face, so it lands on the ledge top (or the floor, which the height
	# check rejects). On success this STARTS a scripted climb
	# (Pose.MANTLE, driven by _update_mantle) and returns true — the
	# player is never teleported onto the ledge.
	if current_pose == Pose.MANTLE or current_pose == Pose.DIVE or current_pose == Pose.SLIDE:
		return false
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	var forward: Vector3 = -transform.basis.z
	for ray_height in [0.55, 1.2]:
		var origin: Vector3 = global_position + Vector3.UP * ray_height
		var query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(origin, origin + forward * GameConfig.MANTLE_REACH)
		query.exclude = [get_rid()]
		var wall: Dictionary = space.intersect_ray(query)
		if wall.is_empty():
			continue
		var face: Vector3 = wall["position"]
		var top_origin: Vector3 = face + forward * 0.35 + Vector3.UP * (GameConfig.MANTLE_MAX_HEIGHT + 0.3)
		var query2: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(top_origin, top_origin + Vector3.DOWN * 2.5)
		query2.exclude = [get_rid()]
		var ledge: Dictionary = space.intersect_ray(query2)
		if ledge.is_empty():
			continue
		var ledge_height: float = (ledge["position"] as Vector3).y - global_position.y
		if ledge_height < GameConfig.MANTLE_MIN_HEIGHT or ledge_height > GameConfig.MANTLE_MAX_HEIGHT:
			continue
		_mantle_from = global_position
		_mantle_to = (ledge["position"] as Vector3) + forward * 0.4
		_mantle_timer = 0.0
		var tall: bool = ledge_height > GameConfig.MANTLE_MED_HEIGHT
		_mantle_duration = GameConfig.MANTLE_CLIMB_SECS_TALL if tall else GameConfig.MANTLE_CLIMB_SECS
		current_pose = Pose.MANTLE
		velocity = Vector3.ZERO
		_vertical_speed = 0.0
		if character_anim != null and character_anim.has_method("play_mantle"):
			character_anim.play_mantle(tall)
		return true
	return false

func _update_mantle(delta: float) -> void:
	# Scripted climb: the MANTLE pose persists across frames while the
	# body is interpolated from the ledge base to the ledge top.
	# Two-phase so the body never sweeps through the ledge: rise first
	# (pull up against the face), then swing forward over the top.
	_mantle_timer += delta
	var s: float = clampf(_mantle_timer / _mantle_duration, 0.0, 1.0)
	var rise: float = smoothstep(0.0, 0.5, s) # 0..1 over the first half
	var over: float = smoothstep(0.5, 1.0, s) # 0..1 over the second half
	var pos: Vector3 = _mantle_from
	pos.y = lerpf(_mantle_from.y, _mantle_to.y, rise)
	pos.x = lerpf(_mantle_from.x, _mantle_to.x, over)
	pos.z = lerpf(_mantle_from.z, _mantle_to.z, over)
	global_position = pos
	velocity = Vector3.ZERO
	_vertical_speed = 0.0
	if s >= 1.0:
		global_position = _mantle_to
		current_pose = Pose.STAND

func _downhill_grade() -> float:
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	var query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(global_position + Vector3.UP * 0.5, global_position + Vector3.DOWN * 1.5)
	query.exclude = [get_rid()]
	var hit: Dictionary = space.intersect_ray(query)
	if hit.is_empty():
		return 0.0
	var normal: Vector3 = hit["normal"]
	var downhill: Vector3 = Vector3.DOWN - normal * Vector3.DOWN.dot(normal)
	if downhill.length_squared() < 0.0001:
		return 0.0
	return downhill.normalized().dot(_slide_dir)

func _jump_speed(height: float) -> float:
	return sqrt(2.0 * GameConfig.GRAVITY * height)

func _apply_ground_friction(horizontal: Vector3, delta: float) -> Vector3:
	# Quake friction (COD Movement.cs doMove): the drop scales with
	# speed, floored at MOVE_DEACCEL so a slow walk still stops
	# instead of gliding forever. The old move_toward step scaled
	# with target_speed, so with zero stick input (target 0) it
	# never decelerated at all — a sprinting player glided at
	# 5.5 m/s forever. Friction runs every grounded frame, input or
	# not, which is what makes the stop feel weighty.
	var hor_speed: float = horizontal.length()
	if hor_speed <= 0.0:
		return horizontal
	var control: float = maxf(hor_speed, GameConfig.MOVE_DEACCEL)
	var drop: float = control * GameConfig.MOVE_FRICTION * delta
	var new_speed: float = maxf(0.0, hor_speed - drop)
	return horizontal * (new_speed / hor_speed)

func _accelerate(horizontal: Vector3, wish_dir: Vector3, target_speed: float, accel_mult: float, delta: float) -> Vector3:
	# Quake accelerate (COD Movement.cs doMove): only the speed ALONG
	# the wish direction counts, and the push is clamped to what is
	# still missing (addspeed) — so this can never exceed the target
	# speed, in any state. The rate scales with target_speed, which
	# is why tac sprint (7.0) ramps harder than a walk (4.8), and the
	# sprint/tac multipliers (0.7 / 0.5) make the faster states ramp
	# slower, like the COD reference.
	if wish_dir.length_squared() < 0.0001 or target_speed <= 0.0:
		return horizontal
	var current_speed: float = horizontal.dot(wish_dir)
	var add_speed: float = target_speed - current_speed
	if add_speed <= 0.0:
		return horizontal
	var accel_speed: float = minf(GameConfig.MOVE_ACCEL * accel_mult * delta * target_speed, add_speed)
	return horizontal + wish_dir * accel_speed

func _update_pose_height(delta: float) -> void:
	var target: float = GameConfig.STAND_VIEW_HEIGHT
	match current_pose:
		Pose.CROUCH:
			target = GameConfig.CROUCH_VIEW_HEIGHT
		Pose.SLIDE:
			target = GameConfig.SLIDE_VIEW_HEIGHT
		Pose.PRONE, Pose.DIVE:
			target = GameConfig.PRONE_VIEW_HEIGHT
	# Ease over POSE_HEIGHT_LERP_SECS (0.15 s) at most: a CONSTANT rate
	# covering the full stand<->prone span (1.2 m) in 0.15 s. The old
	# formula divided the target's distance from STAND, which made the
	# STAND target ease at ~0 m/s — the eye could go down to prone but
	# never came back up (caught by the Phase 2 prone-exit test). A
	# rate from the CURRENT height would decay exponentially and never
	# arrive in 0.15 s; the constant rate arrives linearly and
	# move_toward clamps at the target, so no overshoot.
	var rate: float = (GameConfig.STAND_VIEW_HEIGHT - GameConfig.PRONE_VIEW_HEIGHT) / GameConfig.POSE_HEIGHT_LERP_SECS
	_eye_height = move_toward(_eye_height, target, delta * rate)
	var collider_height: float = 1.8
	if current_pose == Pose.PRONE:
		collider_height = 0.68
	elif current_pose == Pose.CROUCH:
		collider_height = 1.34
	var shape: CollisionShape3D = get_node_or_null("CollisionShape3D") as CollisionShape3D
	if shape != null and shape.shape is CapsuleShape3D:
		var capsule: CapsuleShape3D = shape.shape as CapsuleShape3D
		capsule.height = move_toward(capsule.height, collider_height, delta * 4.0)
		shape.position.y = capsule.height / 2.0
	if view_rig != null:
		view_rig.position = Vector3(0.0, _eye_height, 0.0)

func _update_fov_and_roll(delta: float) -> void:
	var target_kick: float = 0.0
	if current_pose == Pose.SLIDE:
		target_kick = GameConfig.FOV_KICK_SLIDE_DEG
	elif is_tac_sprinting:
		target_kick = GameConfig.FOV_KICK_TAC_DEG
	elif speed > GameConfig.RUN_SPEED * 0.9:
		target_kick = GameConfig.FOV_KICK_SPRINT_DEG
	_fov_kick = move_toward(_fov_kick, target_kick, GameConfig.FOV_KICK_RATE * delta)
	if _camera != null:
		_camera.fov = GameConfig.DEFAULT_FOV + _fov_kick

	# Camera roll (BUILD 11, Stream A — COD reference camera tilt):
	# the slide roll is pre-existing; sprint leans 2 deg and tac
	# sprint 3.5 deg into the run, and the roll eases back to exactly
	# 0 when the sprint ends. ADS zeroes the sprint/tac tilt — the
	# tilt must never fight the ADS camera (ADS cannot be active
	# during a tac sprint anyway; this covers sprint + ADS). The
	# mantle guard keeps a stale sprint state from holding a tilt
	# through the scripted climb.
	var target_roll: float = 0.0
	if current_pose == Pose.SLIDE:
		target_roll = GameConfig.CAMERA_ROLL_SLIDE_DEG
	elif not ads_active and current_pose != Pose.MANTLE:
		if is_tac_sprinting:
			target_roll = GameConfig.CAMERA_TILT_TAC_DEG
		elif speed > GameConfig.RUN_SPEED * 0.9:
			target_roll = GameConfig.CAMERA_TILT_SPRINT_DEG
	_camera_roll = move_toward(_camera_roll, target_roll, GameConfig.CAMERA_ROLL_RATE * delta)
	if view_rig != null:
		# Keep yaw/pitch, add roll.
		var euler: Vector3 = view_rig.rotation
		view_rig.rotation = Vector3(euler.x, euler.y, deg_to_rad(_camera_roll))

	# Viewmodel drops on tac sprint and slides.
	if viewmodel != null:
		var lowered := Vector3(0.05, -0.12, -0.05)
		var target: Vector3 = lowered if (is_tac_sprinting or current_pose == Pose.SLIDE) else Vector3.ZERO
		viewmodel.position = viewmodel.position.move_toward(target, delta * 0.8)
