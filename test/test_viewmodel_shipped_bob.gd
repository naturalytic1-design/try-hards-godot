## Stream D1 (ROUND 2, fpv-feel-20261208-0105) — bob through the SHIPPED wiring.
## Round-1 test_viewmodel_fpv_feel.gd builds the viewmodel + movement
## by hand and passes, yet the shipped MP4 showed a screen-locked gun
## (WALK <= 1 px, RUN 4 px creep). This test instances the real
## main.tscn — Main._ready builds arena + player + combat + viewmodel
## + TouchUI exactly as the shipped game does — drives the walk
## through TouchUI's demo_stick (the shipped MoveInput feed:
## TouchUI._physics_process overwrites movement.move_input every
## physics frame, so setting move_input directly would be erased on
## the next frame), and measures the bob on the PROJECTED grip marker
## in pixels, against the same 8 px floor as round 1.
## It FAILS on the round-1 wiring if any link in the shipped chain is
## dead: setup() never called with the live PlayerMovement, _movement
## null, speed reading ~0, _process not running on the shipped
## instance, a second/shadowing viewmodel, or a competing writer of
## _gun_root.position.
## Run headless:
##   godot --headless -d -s addons/gut/gut_cmdln.gd -gdir=res://test \
##     -gtest=res://test/test_viewmodel_shipped_bob.gd \
##     -gjunit_xml_file=res://test/junit-shipped-bob.xml -gexit
extends GutTest

const BOB_PX_FLOOR := 8.0
const AMP_FLOOR_WALK := 0.015

var _main: Node
var _movement: PlayerMovement
var _vm: TryHardsViewmodel
var _touch_ui: TouchUI
var _camera: Camera3D


func before_each() -> void:
	var scene: PackedScene = load("res://main.tscn")
	_main = scene.instantiate()
	add_child_autofree(_main)
	# Let Main._ready build the arena + player + viewmodel, then let
	# the player land on the arena floor at the south spawn.
	await _await_frames(10)
	_movement = _main.get("_movement")
	_vm = _main.get("_viewmodel")
	_touch_ui = _main.get("_touch_ui")
	if _movement != null and _movement.view_rig != null:
		_camera = _movement.view_rig.get_node_or_null("Camera3D")
	await _await_landed()
	await _await_frames(30)


func after_each() -> void:
	if _touch_ui != null:
		_touch_ui.demo_mode = false
		_touch_ui.demo_stick = Vector2.ZERO
	_main = null
	_movement = null
	_vm = null
	_touch_ui = null
	_camera = null


func _await_landed() -> void:
	for i in range(180):
		if _movement != null and _movement.is_on_floor():
			return
		await get_tree().physics_frame


func _await_frames(n: int) -> void:
	for i in range(n):
		await get_tree().physics_frame


func _drive_walk() -> void:
	_touch_ui.demo_mode = true
	_touch_ui.demo_stick = Vector2(0.0, 0.87)


func _drive_run() -> void:
	_touch_ui.demo_mode = true
	_touch_ui.demo_stick = Vector2(0.0, 1.0)


func _drive_stop() -> void:
	_touch_ui.demo_stick = Vector2.ZERO


## Sample the grip marker's (index 4) screen-Y range in PIXELS over
## `frames` physics frames: the visible bob on a 720p frame.
func _sample_bob_px(frames: int) -> float:
	var h: float = _camera.get_viewport().get_visible_rect().size.y
	var lo := INF
	var hi := -INF
	for i in range(frames):
		var fracs: Array[Vector2] = _vm.hand_screen_fracs(_camera)
		if fracs.size() > 4:
			lo = minf(lo, fracs[4].y)
			hi = maxf(hi, fracs[4].y)
		await get_tree().physics_frame
	return (hi - lo) * h


## Sample the vertical bob amplitude over `frames` physics frames.
func _sample_bob_amp_y(frames: int) -> float:
	var lo := INF
	var hi := -INF
	for i in range(frames):
		var y: float = _vm._bob_offset.y
		lo = minf(lo, y)
		hi = maxf(hi, y)
		await get_tree().physics_frame
	return 0.5 * (hi - lo)


# --- 0. The shipped wiring is live (setup actually ran) ---

func test_shipped_viewmodel_wired_to_live_player() -> void:
	assert_not_null(_movement, "Main built the player")
	assert_not_null(_vm, "Main built the viewmodel")
	assert_not_null(_touch_ui, "Main built the TouchUI")
	assert_not_null(_camera, "player has the FPS camera")
	assert_true(_vm.is_inside_tree(), "shipped viewmodel is in the tree")
	assert_eq(_vm.get_parent(), _camera,
		"shipped viewmodel is a child of the FPS camera (CAMERA_CHILD path)")
	assert_eq(_vm._movement, _movement,
		"setup() wired the LIVE PlayerMovement (not null, not a stale copy)")
	assert_eq(_vm._camera, _camera,
		"setup() wired the live FPS camera")
	assert_eq(_movement.viewmodel, _vm,
		"player.viewmodel points back at the same instance (no shadow copy)")


# --- 1. Walk bob is VISIBLE through the shipped chain ---

func test_shipped_walk_bob_visible_in_pixels() -> void:
	_drive_walk()
	await _await_frames(60)
	assert_true(_movement.speed > 0.5,
		"the shipped walk actually moves the player (speed %.2f)" % _movement.speed)
	var px: float = await _sample_bob_px(120)
	print("[shipped-bob] WALK grip travel %.1f px (floor %.1f)" % [px, BOB_PX_FLOOR])
	assert_true(px >= BOB_PX_FLOOR,
		"shipped walk bob reads on screen (grip travel %.1f px >= floor %.1f px)" % [px, BOB_PX_FLOOR])


# --- 1b. Walk bob amplitude is the tuned anchor, through the chain ---

func test_shipped_walk_bob_amplitude() -> void:
	_drive_walk()
	await _await_frames(60)
	var amp: float = await _sample_bob_amp_y(120)
	print("[shipped-bob] WALK bob amplitude %.4f m (floor %.3f)" % [amp, AMP_FLOOR_WALK])
	assert_true(amp >= AMP_FLOOR_WALK,
		"shipped walk bob amplitude %.4f m >= floor %.3f m" % [amp, AMP_FLOOR_WALK])


# --- 1c. Run bobs harder than walk, through the chain ---

func test_shipped_run_bobs_harder_than_walk() -> void:
	_drive_walk()
	await _await_frames(60)
	var amp_walk: float = await _sample_bob_amp_y(120)
	_drive_run()
	await _await_frames(60)
	var amp_run: float = await _sample_bob_amp_y(120)
	print("[shipped-bob] WALK amp %.4f m, RUN amp %.4f m" % [amp_walk, amp_run])
	assert_true(amp_run > amp_walk + 0.001,
		"shipped run bobs harder than walk (%.4f > %.4f)" % [amp_run, amp_walk])


# --- 2. Bob snaps back to EXACTLY 0 at rest, through the chain ---

func test_shipped_bob_snaps_back_to_zero_at_rest() -> void:
	_drive_walk()
	await _await_frames(90)
	assert_true(_vm._bob_offset != Vector3.ZERO,
		"bob is live while walking (precondition)")
	_drive_stop()
	await _await_frames(120)
	assert_eq(_vm._bob_offset, Vector3.ZERO,
		"shipped bob offset is exactly 0 at rest (no phantom bob)")
