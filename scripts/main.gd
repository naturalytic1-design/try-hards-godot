## Main — the root script (main.tscn). Wires the whole game in code:
## arena (built behind the menu) + player (movement + body rig + combat
## + camera + viewmodel) + bot spawner + touch HUD + menu controller.
## No scene files to keep in sync: everything is built here, so a missing
## node is a loud error at startup, not a silent empty scene.
##
## (The old third-person demo harness scripts/demo_main.gd +
## scenes/demo_main.tscn was deleted in Stage 6, round-1 F8.)
##
## Flags (after --): --demo (auto-play + auto-walk + screenshot),
## --shot (save .100x/shots/core.png then quit), --quit-secs N (quit
## after N seconds), --tick (print a status line every 2 s).
## No sound is ever played while testing.
extends Node3D
const GraphicsAAA := preload("res://scripts/graphics_aaa.gd")
const PerfProbeScript := preload("res://scripts/perf_probe.gd")
const SharedAnimLibraries := preload("res://scripts/shared_anim_libraries.gd")
const HardpointZoneScript := preload("res://scripts/hardpoint_zone.gd")
const KillTagScript := preload("res://scripts/kill_tag.gd")

signal boot_progress(frac: float, label: String)
signal boot_complete

## UAL rig (BUILD 11): single-skeleton switch to the 65-joint UAL rig.
## The rig is UAL1 (locomotion base); the merged UAL1+UAL2 library
## (87 clips) is the "extra" library. weapon_library.tres is
## Cinevva-skeleton and still cannot play on UAL — but Step 2
## retargeted its clips (plus climb/dive) onto UAL as
## the shared container's "rifle" library, which CharacterAnimation
## loads itself as the "rifle" library (Layer B rifle ADS/fire/
## reload/swap/knife/grenade + tac-sprint/ladder/dive). So
## WEAPON_LIBRARY_PATH stays "" and _weapon_library() stays null.
const RIG_PATH := "res://assets/characters/character-ual-standard.glb"
const WEAPON_LIBRARY_PATH := ""
const FEEL_PATH := "res://resources/feel_arcade.tres"
const VIEWMODEL_SCRIPT_PATH := "res://scripts/cod_vm_variant.gd" # CoD VM variant
## Player start spawn: ArenaNeon east-base centre spawn (SPAWNS[6]),
## lifted 1.2 m to drop in like the old spawn did, facing the arena
## centre. The previous start (0, 1.2, 27) was the OLD ArenaPvP south
## spawn — 16 m outside the neon slab (z half-extent 11) with no floor
## under it, so Patrick's 2026-12-12 phone playtest opened falling
## into the void looking at the slab edge as a blue band over the sky
## ground colour. Every start placement (menu backdrop, demo, PLAY /
## PLAY AGAIN) goes through _place_player_at_spawn().
const PLAYER_SPAWN := Vector3(25.5, 1.2, 0.0)
const PLAYER_SPAWN_YAW := 1.571 # face west, down the centre lane

var _movement: PlayerMovement
var _combat: PlayerCombat
var _viewmodel: Node
var _menu: MenuController
var _touch_ui: TouchUI
var _spawner: BotSpawner
var _match_controller: MatchController # Play stream: match rules (timer, score, respawn, win, kill feed, bot filler).
var _rewards: RewardLayer # Wave 3: medals / killstreaks / UAV / announcer for the local player.
var _pending_reward_kill: Dictionary = {} # kill_attributed stash; hit_confirmed (same call stack) adds headshot
var _uav_forwarded := "" # last UAV state pushed to HUD/minimap (uav_changed fires per-frame while live)
var _effects: EffectsManager # Effects stream: world-space muzzle flash, hit sparks, death bursts, smoke.
var _net_manager: TryHardsNetManager # Net stream: ENet host/join, player sync, server-authoritative damage.
var _net_adapter: TryHardsNetAdapter # NetUI stream: translates the NetManager API into the menu's contract.
var _killed_by_sync: PlayerSync = null # the local sync whose killed_by is connected (re-created on every host/join, so track the instance, not a bool).
var _bot_footsteps_connected: Dictionary = {}
var _minimap_fired_connected: Dictionary = {} # instance id -> true; bot/remote fired -> minimap reveal, connect once # instance id -> true; bots spawn dynamically, each connects once.
var _killcam: Killcam # Phase 7: InputFrame recorder + killer-POV replay
var _settings: TryHardsSettings
var _settings_panel: SettingsPanel
var _adaptive := FeelAdaptiveQuality.new() # frame-time p95/p99 scaler
var _adaptive_applying := false # true while a scaler step re-applies
var _graphics_ceiling := 1 # player's saved level; scaler never exceeds it
var _last_frame_usec := 0
var _demo := false
var _demo_t := 0.0
var _demo_shot := false
var _demo_fire_t := 0.0
var _demo_played := false # Auto-PLAY once only: without this the demo
# re-PLAYs after every match end (state returns to MENU) and strands
# the results screen over the game.
var _tick_t := 0.0
var _elapsed := 0.0
var _tracer_pool: TracerPool
var _perf_probe: CanvasLayer
var _vm_viewport: SubViewport
var _minimap_sync_acc := 0.0
var _hardpoint_zone: Node3D # HardpointZone (preloaded; new class_name may not be in a stale class cache)
## Selected map (BO6 wave 3 second map): MapCatalog id + def, the
## built arena node, and the pickup root (rebuilt per map).
var _map_id: int = MapCatalog.MapId.CONTAINER_YARD
var _map_def: Dictionary = {}
var _arena: ArenaNeon
var _pickups_root: Node3D
var _dom_zones: Array[Node3D] = [] # Domination A/B/C zone visuals (same script).
var _tag_pool: Array[Node3D] = [] # Kill Confirmed tag visuals (pooled).
var _gg_local_level_applied := -1 # last ladder rung equipped locally.
var _objective_acc := 0.0
var _objective_broadcast_acc := 0.0
var _last_hill_index := -1
## B2: cmdline args never change at runtime — resolve once, not
## per _process frame (get_cmdline_user_args allocates an Array).
var _tick_debug := "--tick" in OS.get_cmdline_user_args()
var _footstep_connect_acc := 1.0 # first scan immediate
var _refresh_rate_cache := 60.0 # DisplayServer query cached (perf-cpu-dec23)
var _refresh_rate_acc := 1.0 # re-read at 1 Hz: panel rate can change
var _boot_args: PackedStringArray = []

func _ready() -> void:
	# low_processor_usage_mode REJECTED for gameplay (perf pass):
	# it sleeps low_processor_usage_mode_sleep_usec (default
	# 6900 us, ~41% of a 60 fps frame budget) between frames —
	# input-latency + frame-pacing jitter in a twitch FPS, for a
	# battery saving the frame cap + adaptive quality already
	# bound. It was also silently inert here (project setting true,
	# OS reported false on desktop), so nothing measurable is lost.
	# project.godot now says false; this pins it at runtime too.
	OS.low_processor_usage_mode = false
	# Phase 9: local telemetry/crash log session (user:// only,
	# never uploaded; Settings -> LOG reads/clears it).
	TelemetryLog.start_session()
	# Physics spiral guard (Patrick 2026-12-19, 12-15 fps; tightened
	# perf-cpu-dec23, FPS8 flagship / 20-bot physics 37 ms): catch-up
	# steps multiply ALL sim cost (movement+combat+brain+anim drive
	# per body) inside one rendered frame, so a slow frame makes the
	# next frame slower. Cap at 2 (was 3): at 8 fps that is 16 sim
	# ticks/s rendered instead of 24 — slow-motion under load, but
	# the frame budget recovers instead of spiralling. 60 Hz tick
	# itself is unchanged (movement/netcode contract).
	Engine.max_physics_steps_per_frame = 2
	_boot_args = OS.get_cmdline_user_args()
	_demo = "--demo" in _boot_args
	# BootLoader sets staged_boot: build across frames behind the
	# loading screen (Patrick 2026-12-17). Direct instantiation
	# (tests/tools) stays synchronous, exactly as before.
	if get_meta("staged_boot", false):
		_build_staged()
	else:
		for stage in _boot_stages():
			(stage[2] as Callable).call()
		boot_complete.emit()

func _boot_stages() -> Array:
	return [
		[0.05, "Building arena…", _stage_arena],
		[0.35, "Loading player…", _stage_player],
		[0.55, "Loading match…", _stage_match],
		[0.75, "Loading bots…", _stage_bots],
		[0.9, "Loading menu…", _stage_menu],
		[1.0, "Ready", _stage_finish],
	]

func _build_staged() -> void:
	for entry in _boot_stages():
		boot_progress.emit(entry[0], entry[1])
		await get_tree().process_frame
		await get_tree().process_frame
		entry[2].call()
	boot_complete.emit()

func _stage_arena() -> void:
	_build_environment()

	# Arena first: built behind the menu so PLAY has nothing to load.
	# Map 1 Container Yard at boot; the lobby MAP selector rebuilds
	# in place on selection (and once at menu stage if the persisted
	# selection differs), so DEPLOY never hitches. The old ArenaPvP
	# procedural arena is kept in the repo as fallback only.
	_apply_map(MapCatalog.MapId.CONTAINER_YARD)

## Build (or rebuild) the selected map and push its data into every
## consumer: match objectives/spawns, bot spawns, minimap, pickups,
## player spawn. Menu-time only (lobby selection, boot, LAN client
## applying the host snapshot before match start) — never mid-match.
func _apply_map(map_id: int) -> void:
	map_id = clampi(map_id, 0, MapCatalog.map_count() - 1)
	if _arena != null and map_id == _map_id and not _map_def.is_empty():
		return
	_map_id = map_id
	_map_def = MapCatalog.def(map_id)
	if _arena != null:
		remove_child(_arena)
		_arena.free()
		_arena = null
	_arena = ArenaNeon.build_arena(self, _map_def)
	if _match_controller != null:
		_match_controller.set_map(_map_id, _map_def["hills"],
			_map_def["dom_points"], _map_def["spawns"], _map_def["ffa_spawns"])
	if _spawner != null:
		_spawner.set_map_spawns(_map_def)
	if _touch_ui != null and _touch_ui.minimap != null:
		_touch_ui.minimap.set_map(_map_def)
	if _touch_ui != null:
		_touch_ui.set_map_name(MapCatalog.display_name(_map_id))
	_rebuild_pickups()
	if _movement != null:
		_place_player_at_spawn(_movement)
	print("[Main] map applied: %s" % MapCatalog.display_name(_map_id))

func _rebuild_pickups() -> void:
	if _pickups_root != null:
		remove_child(_pickups_root)
		_pickups_root.free()
	_pickups_root = Node3D.new()
	_pickups_root.name = "Pickups"
	add_child(_pickups_root)
	_build_plate_pickups()
	_build_equipment_pickups()

func _stage_player() -> void:
	# Player.
	_movement = _build_player()
	_combat = _movement.get_node("PlayerCombat") as PlayerCombat

func _stage_match() -> void:
	# One shared tracer pool (player + all bots draw fake tracers from it).
	_tracer_pool = TracerPool.new()
	_tracer_pool.name = "TracerPool"
	add_child(_tracer_pool)
	_combat.tracer_pool = _tracer_pool

	# World-space effects (Effects stream): muzzle flash, hit sparks,
	# death bursts, smoke. The local muzzle flash stays in the viewmodel.
	_effects = EffectsManager.new()
	_effects.name = "EffectsManager"
	add_child(_effects)
	_effects.tracer_pool = _tracer_pool
	_combat.effects = _effects

	# Match rules (Play stream): timer, score, death/respawn, win,
	# kill feed, bot filler. The single source of truth for kills.
	_match_controller = MatchController.new()
	_match_controller.name = "MatchController"
	add_child(_match_controller)
	_match_controller.set_map(_map_id, _map_def["hills"],
		_map_def["dom_points"], _map_def["spawns"], _map_def["ffa_spawns"])
	_match_controller.add_local_player("YOU")
	_combat.match_controller = _match_controller
	_combat.respawn_delay_secs = MatchController.RESPAWN_DELAY_SECS
	# Reward layer (Wave 3): medals/streaks/UAV/announcer. Signals
	# forward to TouchUI (created in _stage_menu; guards cover order).
	_rewards = RewardLayer.new()
	_rewards.name = "RewardLayer"
	add_child(_rewards)
	_rewards.medal_earned.connect(func(id: String, title: String, sub: String, pts: int, tier: int) -> void:
		AudioManager.play_medal(tier)
		if _touch_ui != null:
			_touch_ui.reward_medal(id, title, sub, pts, tier))
	_rewards.announcer.connect(func(text: String, sub: String) -> void:
		if _touch_ui != null:
			_touch_ui.reward_announcer(text, sub))
	_rewards.score_popup.connect(func(pts: int, label: String) -> void:
		if _touch_ui != null:
			_touch_ui.reward_popup(pts, label))
	_rewards.streak_ready.connect(func(_kind: String) -> void:
		if _touch_ui != null:
			_touch_ui.reward_set_banked(_rewards.next_banked()))
	_rewards.streak_changed.connect(func(streak: int, next_kind: String, to_next: int) -> void:
		if _touch_ui != null:
			_touch_ui.reward_set_streak(streak, next_kind, to_next))
	_rewards.uav_changed.connect(_on_rewards_uav_changed)
	# Phase 4 health: local team 1; downed only while a reviver
	# exists (bots in match / LAN), synced in _process.
	_combat.team_id = 1
	# Phase 7: death cam on the local body only; killcam recorder
	# tracks the local player now, bots as they spawn.
	_movement.death_cam_enabled = true
	_killcam = Killcam.new()
	_killcam.name = "Killcam"
	add_child(_killcam)
	_killcam.register("local", _movement, _combat, "YOU")
	# Hardpoint hill visual (hidden outside the mode).
	_hardpoint_zone = HardpointZoneScript.new()
	_hardpoint_zone.name = "HardpointZone"
	add_child(_hardpoint_zone)
	for i in range(3):
		var zone: Node3D = HardpointZoneScript.new()
		zone.name = "DominationZone%s" % "ABC"[i]
		add_child(zone)
		_dom_zones.append(zone)
	for i in range(24):
		var tag: Node3D = KillTagScript.new()
		tag.name = "KillTag%d" % i
		add_child(tag)
		_tag_pool.append(tag)
	_killcam.replay_finished.connect(_on_killcam_finished)
	_rebuild_pickups()

func _stage_bots() -> void:
	# Bots: one template PackedScene, spawned one per frame after PLAY.
	_spawner = BotSpawner.new()
	_spawner.name = "BotSpawner"
	add_child(_spawner)
	_spawner.bot_scene = _build_bot_template()
	_spawner.target_player = _movement
	_spawner.target_combat = _combat
	_spawner.tracer_pool = _tracer_pool
	_spawner.match_controller = _match_controller
	_spawner.effects = _effects
	_spawner.set_map_spawns(_map_def)

func _stage_menu() -> void:
	# Touch HUD (hidden until PLAY) + menu (built in code, overlays all).
	_touch_ui = TouchUI.new()
	_touch_ui.name = "TouchUI"
	_touch_ui.visible = false
	add_child(_touch_ui)
	_touch_ui.wire_player(_movement, _combat, _viewmodel)
	_touch_ui.effects = _effects # kill-confirm banner on a confirmed kill.

	_menu = MenuController.new()
	_menu.name = "MenuController"
	_menu.setup(_spawner, _touch_ui)
	add_child(_menu)
	# Round-3 F2: the HUD pause button ("II") asks the menu to pause.
	_touch_ui.pause_pressed.connect(_menu.pause_game)
	_touch_ui.ping_pressed.connect(_on_ping_pressed)

	# Settings (Depth 2): loaded from user://settings.cfg, applied now,
	# edited from the menu's SETTINGS button.
	_settings = TryHardsSettings.load_settings()
	_graphics_ceiling = _settings.graphics
	_adaptive.reset_adaptive(_graphics_ceiling)
	_settings_panel = SettingsPanel.new()
	_settings_panel.name = "SettingsPanel"
	add_child(_settings_panel)
	_settings_panel.setup(_settings, _apply_settings)
	_menu.settings_panel = _settings_panel
	_menu.settings = _settings # lobby bot-count stepper reads/persists through the shared settings
	if _touch_ui.minimap != null:
		_touch_ui.minimap.set_map(_map_def)
	# Persisted MAP selection differs from the boot map: rebuild now,
	# behind the menu, not at DEPLOY.
	if _menu.selected_map != _map_id:
		_apply_map(_menu.selected_map)
	_perf_probe = PerfProbeScript.new()
	_perf_probe.name = "PerfProbe"
	add_child(_perf_probe)
	_apply_settings()

	# Progress (Depth 3): best kills + matches played, shown on the menu
	# and the match-end screen.
	_menu.progress = TryHardsProgress.load_progress()

func _stage_finish() -> void:
	var args := _boot_args
	# Integration wiring (after everything exists): the menu owns the
	# match flow (PLAY / PLAY AGAIN / HOME / pause); the MatchController
	# owns the rules; the combat reports kills/deaths into it.
	_wire_match()
	_wire_audio()
	_wire_net()

	if "--quit-secs" in args:
		var i := args.find("--quit-secs")
		var secs := float(args[i + 1]) if i + 1 < args.size() else 10.0
		get_tree().create_timer(secs).timeout.connect(get_tree().quit)
	# --match-secs N (Pass 3): shorten the match for testing/screenshots
	# so the match-end screen can be reached in a short demo run.
	if "--match-secs" in args:
		var mi := args.find("--match-secs")
		if mi + 1 < args.size():
			_menu.match_length_secs = float(args[mi + 1])
	if "--shot" in args:
		_schedule_shot()

	print("[TryHards] Main ready: arena built, player at %s, demo=%s" % [_movement.global_position, _demo])

## Match wiring (integration): the menu owns the flow, the controller
## owns the rules, the combat reports into it. The controller is the
## single source of truth for kills — the HUD feed, the score and the
## win condition all read from it, never from combat directly.
func _wire_match() -> void:
	_menu.play_started.connect(_on_play_started)
	_menu.map_selected.connect(_apply_map)
	_menu.match_abandoned.connect(_on_match_abandoned)
	_menu.match_controller_owns_match = true
	_combat.kill_attributed.connect(_on_local_kill_attributed)
	_combat.weapon_changed.connect(_apply_tps_camo)
	_combat.died.connect(_on_local_died)
	_combat.respawned.connect(_on_local_respawned)
	_match_controller.kill_feed.connect(_on_kill_feed)
	_match_controller.time_changed.connect(_on_match_time_changed)
	_match_controller.match_started.connect(_on_match_started)
	_match_controller.match_ended.connect(_on_match_ended)
	_match_controller.respawn_ready.connect(_on_respawn_ready)
	_match_controller.bots_needed_changed.connect(_on_bots_needed_changed)
	_match_controller.team_score_changed.connect(_on_team_score_changed)
	_match_controller.hill_changed.connect(_on_hill_changed)
	_match_controller.point_owner_changed.connect(_on_point_owner_changed)
	_match_controller.tag_dropped.connect(_on_tag_dropped)
	_match_controller.tag_collected.connect(_on_tag_collected)
	_match_controller.gg_level_changed.connect(_on_gg_level_changed)
	_match_controller.player_died.connect(_on_roster_player_died)
	_match_controller.score_changed.connect(_on_score_changed_refresh_board)
	# hit_confirmed lands right after kill_attributed in the same call
	# stack and carries the headshot flag the medal layer needs.
	_combat.hit_confirmed.connect(_on_hit_confirmed_rewards)
	if _touch_ui != null:
		_touch_ui.scoreboard_pressed.connect(_on_scoreboard_pressed)
		_touch_ui.streak_pill_pressed.connect(_on_streak_pill_pressed)

func _on_play_started() -> void:
	# Solo/host: the lobby MAP selection is authoritative (clients
	# get the host's map via snapshot and never emit play_started).
	if _menu.selected_map != _map_id:
		_apply_map(_menu.selected_map)
	# Adaptive quality: fresh grace window per match (bot-spawn
	# stagger + first-render hitches must not step the level down).
	_adaptive.reset_adaptive(_graphics_ceiling)
	# Gunsmith (BUILD 10): the equipped loadout's tuned resources reach
	# combat and the viewmodel at match start — the loadout's primary is
	# the starting weapon, and a tuned mag/reload/damage is what fires.
	_apply_loadout()
	# PLAY AGAIN must restart from the south spawn: _end_match resets
	# the spawner but never moves the player, so a rematch opened
	# wherever the last match ended (verified on the emulator: matches
	# 3+4 opened mid-arena at the keep instead of the south spawn).
	# This also runs on the first PLAY, where it is a no-op (the player
	# is built at the spawn). Solo/demo path only — net spawns are
	# placed by the net flow, which never emits play_started.
	if _movement != null:
		_place_player_at_spawn(_movement)
	# The roster was cleared by quit_to_home; rebuild it for the new match.
	if not _match_controller.has_player("local"):
		_match_controller.add_local_player("YOU")
	# Game mode (FFA / team modes) from the lobby selector. LAN
	# clients never tick scoring or spawn filler bots: the host
	# is authoritative and its snapshot carries score + hill.
	_match_controller.set_game_mode(_menu.selected_game_mode)
	var lan_client := _net_manager != null and _net_manager.is_in_match() \
		and not _net_manager.is_server()
	_match_controller.objective_authoritative = not lan_client
	if _match_controller.is_team_mode():
		# Solo/host: bots fill to 5v5. Client: host's bots + snapshot.
		_match_controller.set_bot_count_override(0 if lan_client else -1)
	else:
		# Training Ground: the lobby stepper pins the bot count
		# (Patrick 2026-12-19); LAN keeps the filler rule (-1).
		_match_controller.set_bot_count_override(
			_menu.selected_bot_count if _menu.selected_mode == MenuController.LobbyMode.TRAINING else -1)
	_match_controller.start_match(_menu.match_length_secs)
	if _match_controller.uses_objective_sync():
		_combat.team_id = maxi(_match_controller.get_team("local"), 1)
		_last_hill_index = _match_controller.hill_index
		if _match_controller.is_gun_game():
			# Ladder owns the weapon: loadout/gunsmith sit this
			# mode out, swap + pickup locked (BO6/CODM identity).
			_combat.weapon_locked = true
			_gg_local_level_applied = _match_controller.gg_level_of("local")
			_combat.force_equip(_match_controller.gg_weapon_of("local"))
		else:
			_combat.weapon_locked = false
		if _spawner != null:
			_spawner.refresh_objectives()
		_sync_objective_visuals()
	else:
		_combat.team_id = 1
		_combat.weapon_locked = false
		_hide_objective_zones()
		if _touch_ui != null:
			_touch_ui.hide_objective()

## Gunsmith (BUILD 10): hand the menu's current loadout to combat
## (tuned stats + starting weapons) and to the viewmodel (tuned gun
## shape/recoil, and tuned resources for later swaps). Match start
## only — the loadout screen is menu-only, never mid-match.
func _apply_loadout() -> void:
	if _menu == null or _combat == null:
		return
	var loadout: Loadout = _menu.current_loadout()
	if loadout == null:
		return
	_combat.apply_loadout(loadout)
	if _movement != null and _movement.world_model != null:
		_movement.world_model.apply_outfit_by_id(loadout.outfit_id)
	# Weapon camos (BO6 wave 3): per-kind finishes, unlock-gated
	# against real weapon levels — a locked selection (tampered
	# save, reset progress) falls back to matte, never dresses free.
	_camo_loadout = loadout
	if _viewmodel != null:
		_viewmodel.camo_by_kind = _unlocked_camo_map(loadout)
	_apply_tps_camo(_combat.current_weapon)
	if _viewmodel != null:
		_viewmodel.tuned_resources = _combat.tuned_resources.duplicate()
		var res: WeaponResource = _combat.tuned_resources.get(_combat.current_weapon, null)
		if res != null:
			_viewmodel.set_weapon(res)

var _camo_loadout: Loadout # last applied loadout (camo lookup on swap)

## kind -> camo id for every camo the player has actually unlocked
## on that weapon (progress is the menu's TryHardsProgress).
func _unlocked_camo_map(loadout: Loadout) -> Dictionary:
	var out := {}
	var progress: TryHardsProgress = _menu.progress if _menu != null else null
	for kind in loadout.camos:
		var camo_id := String(loadout.camos[kind])
		var lvl := progress.weapon_level(int(kind)) if progress != null else 1
		if WeaponCamo.is_unlocked_for_level(lvl, camo_id):
			out[int(kind)] = camo_id
	return out

func _apply_tps_camo(kind: int) -> void:
	if _movement == null or _movement.world_model == null \
			or _camo_loadout == null:
		return
	var camo_id := String(_unlocked_camo_map(_camo_loadout).get(
		kind, WeaponCamo.DEFAULT_ID))
	_movement.world_model.set_weapon_camo(camo_id)

func _on_match_abandoned() -> void:
	if _combat != null:
		_combat.weapon_locked = false
	_match_controller.quit_to_home()
	_hide_objective_zones()
	if _touch_ui != null:
		_touch_ui.hide_objective()
	if _spawner != null:
		_spawner.set_objective_for_all(Vector3.ZERO, false)
	_bot_footsteps_connected.clear()
	AudioManager.stop_ambient()
	# Leave the Net match too (host or client): the ENet peer closes
	# and the lobby state clears. Safe when offline (stop_match no-ops).
	if _net_adapter != null:
		_net_adapter.leave_match()

func _on_local_kill_attributed(victim_id: String, weapon_kind: int) -> void:
	if _match_controller.record_kill("local", victim_id, weapon_kind):
		# Stash for the medal layer; _on_hit_confirmed_rewards flushes
		# it with the headshot flag moments later in the same stack.
		var dist := -1.0
		if _spawner != null and _movement != null:
			var bot := _spawner.get_bot(victim_id)
			if bot != null:
				dist = _movement.global_position.distance_to(bot.global_position)
		_pending_reward_kill = {"victim_id": victim_id, "distance_m": dist}

func _on_hit_confirmed_rewards(_dmg: float, head: bool, killed: bool) -> void:
	if not killed or _pending_reward_kill.is_empty():
		return
	var ctx := _pending_reward_kill
	_pending_reward_kill = {}
	ctx["headshot"] = head
	_rewards.on_local_kill(ctx)

func _on_rewards_uav_changed(active: bool, advanced: bool, secs_left: float) -> void:
	var state := "%s/%s" % [active, advanced]
	if state == _uav_forwarded:
		return # per-frame tick; HUD counts down its own copy
	_uav_forwarded = state
	if _touch_ui != null:
		_touch_ui.reward_set_uav(active, advanced, secs_left)

func _on_streak_pill_pressed() -> void:
	if _rewards.call_in_streak() != "" and _touch_ui != null:
		_touch_ui.reward_set_banked(_rewards.next_banked())

func _scoreboard_timer_text() -> String:
	var total := int(ceil(_match_controller.time_left))
	return "%d:%02d" % [total / 60, total % 60]

## Scoreboard header per mode (team modes race team points to
## their target, not 10 personal kills).
func _scoreboard_mode() -> Array:
	if _match_controller.is_gun_game():
		return ["GUN GAME", MatchController.gg_ladder_size()]
	if _match_controller.is_team_mode():
		return [MatchController.mode_display_name(_match_controller.game_mode),
			_match_controller.score_to_win()]
	return ["FREE FOR ALL", MatchController.KILLS_TO_WIN]

func _on_scoreboard_pressed() -> void:
	if _touch_ui != null:
		var mode := _scoreboard_mode()
		_touch_ui.toggle_scoreboard(_match_controller.get_standings(),
			_scoreboard_timer_text(), int(mode[1]), _rewards.streak,
			String(mode[0]))

func _on_score_changed_refresh_board(_player_id: String, _kills: int, _deaths: int) -> void:
	if _touch_ui != null:
		var mode := _scoreboard_mode()
		_touch_ui.refresh_scoreboard(_match_controller.get_standings(),
			_scoreboard_timer_text(), int(mode[1]), _rewards.streak,
			String(mode[0]))

func _on_local_died() -> void:
	AudioManager.register_local_death()
	var killer_id := _match_controller.last_attacker_of("local")
	_match_controller.record_death("local", WeaponDefs.WeaponKind.AK)
	_rewards.on_local_death(killer_id)
	# Phase 7: killer-POV replay inside the respawn wait (skip
	# returns to the death cam; respawn is never delayed).
	if _killcam != null and (_settings == null or _settings.killcam_enabled):
		_killcam.start_replay()

## Killcam ended (skip/end/respawn): the local camera (death cam
## or live) is current again.
func _on_killcam_finished() -> void:
	if _combat != null and _combat.fps_camera != null:
		_combat.fps_camera.current = true

func _on_local_respawned() -> void:
	if _killcam != null:
		_killcam.stop_replay()
	# Combat respawn resets to the loadout primary; Gun Game
	# re-equips the current rung instead.
	if _match_controller != null and _match_controller.is_gun_game() \
			and _combat != null:
		_gg_local_level_applied = _match_controller.gg_level_of("local")
		_combat.force_equip(_match_controller.gg_weapon_of("local"))
	# Spread-out respawn: the controller picks the point farthest from
	# live enemies. The combat's own _respawn already teleported to a
	# random PvP spawn — this overrides it with the spread-out pick,
	# facing the arena centre.
	if _movement == null:
		return
	var pos := _match_controller.pick_spawn_point(_live_enemy_positions(),
		_match_controller.get_team("local"))
	_movement.global_position = pos
	_movement.rotation = Vector3.ZERO
	if _movement.view_rig != null:
		_movement.view_rig.rotation.y = atan2(pos.x, pos.z)
		_movement.snap_look()

func _on_kill_feed(killer_name: String, victim_name: String, weapon_name: String, _killer_is_bot: bool, _victim_is_bot: bool) -> void:
	if _touch_ui != null:
		_touch_ui.kill_feed_add(killer_name, victim_name, false, weapon_name)
	# First Blood tracking for non-local kills (local kills report
	# through on_local_kill with full context).
	if killer_name != "YOU":
		_rewards.on_any_kill(killer_name)

func _on_match_time_changed(secs_left: float) -> void:
	if _touch_ui != null:
		_touch_ui.set_timer(secs_left)
	AudioManager.play_countdown_tick(secs_left)

func _on_match_started() -> void:
	if _touch_ui != null:
		_touch_ui.reward_clear()
	_uav_forwarded = ""
	_rewards.reset_match()
	AudioManager.play_match_start()
	TelemetryLog.log_event("MATCH", "started")

func _on_match_ended(winner_id: String, winner_name: String, _reason: String) -> void:
	# Rewards announcer text + audio motif; team modes can DRAW and
	# its winner is a team, so local-won checks the local team too
	# (merge coherence: modes x rewards x meta progression).
	var local_won := winner_id == "local" or winner_id == \
		"team%d" % _match_controller.get_team("local")
	if _touch_ui != null:
		_touch_ui.reward_announcer(
			"VICTORY" if local_won else \
				"DRAW" if winner_name == "DRAW" else "DEFEAT",
			"Honours even" if winner_name == "DRAW" \
				else "%s takes the match" % winner_name)
	AudioManager.play_match_end()
	if winner_name != "DRAW":
		AudioManager.play_announcer(
			"victory" if local_won else "defeat")
	TelemetryLog.log_event("MATCH", "ended winner=%s" % winner_name)
	# Host only: the clients' matches end from this broadcast, not
	# from their own timers/kills — send the full snapshot (state
	# ENDED + winner + standings) so every peer ends together and
	# shows the same match-end screen.
	if _net_manager != null and _net_manager.is_server() and _net_manager.is_in_match():
		_net_manager.broadcast_match_snapshot(_match_controller.get_snapshot())
	if _menu == null:
		return
	if _combat != null:
		_combat.weapon_locked = false
	_hide_objective_zones()
	var rows: Array = []
	for s in _match_controller.get_standings():
		var row_name := String(s["name"])
		if _match_controller.is_team_mode():
			row_name = "[T%d] %s" % [int(s.get("team", 0)), row_name]
		if _match_controller.is_kill_confirmed():
			row_name += " · CONF %d" % int(s.get("confirms", 0))
		elif _match_controller.is_gun_game():
			row_name += " · LV %d" % (int(s.get("gg_level", 0)) + 1)
		rows.append({"name": row_name, "kills": s["kills"], "deaths": s["deaths"]})
	_hide_objective_zones()
	_menu.show_pvp_match_end(winner_name, rows, 1 if local_won else 0)

func _on_respawn_ready(player_id: String, spawn_point: Vector3) -> void:
	# Bots only — the local player is teleported by _on_local_respawned.
	if player_id == "local":
		return
	var bot := _spawner.get_bot(player_id)
	if bot != null:
		bot.global_position = spawn_point

func _on_bots_needed_changed(count: int) -> void:
	_spawner.set_target_count(count)

func _live_enemy_positions() -> Array[Vector3]:
	var out: Array[Vector3] = []
	var local_team := _match_controller.get_team("local") if _match_controller != null else 0
	if _spawner != null:
		for b in _spawner.spawned_bots:
			if b != null and b.health > 0.0:
				if _match_controller != null and _match_controller.is_team_mode() \
						and b.team_id == local_team:
					continue # teammates do not push the respawn away.
				out.append(b.global_position)
	return out

# --- Team-mode objective sync --------------------------------------
## Host/solo: feed live positions into the controller (its objective
## tick scores from them), push hill changes to bots, render zone
## + HUD. Client: render from the host snapshot state only.
## Throttled to 10 Hz — scoring is 1 pt/s, nothing needs 60 Hz.
func _sync_objective(delta: float) -> void:
	if _match_controller == null or not _match_controller.uses_objective_sync():
		return
	if _match_controller.state != MatchController.MatchState.PLAYING:
		return
	_objective_acc += delta
	if _objective_acc < 0.1:
		return
	_objective_acc = 0.0
	if _match_controller.objective_authoritative:
		if _movement != null:
			_match_controller.set_player_position("local", _movement.global_position)
		if _spawner != null:
			for b in _spawner.spawned_bots:
				if b != null and b.roster_id != "":
					_match_controller.set_player_position(b.roster_id, b.global_position)
		if _net_manager != null and _net_manager._players_root != null:
			for child in _net_manager._players_root.get_children():
				var sync := child as PlayerSync
				if sync != null and not sync.is_local:
					_match_controller.set_player_position(str(sync.peer_id),
						sync.global_position)
		if _match_controller.hill_index != _last_hill_index:
			_last_hill_index = _match_controller.hill_index
			if _spawner != null:
				_spawner.refresh_objectives()
		# Host: 1 Hz snapshot so client countdowns/scores/capture
		# meters stay true even while nothing scores; bot objective
		# assignments refresh on the same tick (Domination flips).
		_objective_broadcast_acc += 0.1
		if _objective_broadcast_acc >= 1.0:
			_objective_broadcast_acc = 0.0
			if _spawner != null:
				_spawner.refresh_objectives()
			if _net_manager != null and _net_manager.is_server() and _net_manager.is_in_match():
				_net_manager.broadcast_match_snapshot(_match_controller.get_snapshot())
	_sync_objective_visuals()

func _hide_objective_zones() -> void:
	if _hardpoint_zone != null:
		_hardpoint_zone.hide_zone()
	for zone in _dom_zones:
		zone.hide_zone()
	for tag in _tag_pool:
		tag.hide_tag()

func _sync_objective_visuals() -> void:
	if _match_controller == null or not _match_controller.uses_objective_sync():
		return
	var state := _match_controller.get_objective_state()
	# Kill Confirmed tags from the authoritative state (host tick
	# or client snapshot — same render path). Pool shows the
	# newest 24; older tags still collect by the rules.
	if _match_controller.is_kill_confirmed():
		var tags: Array = state.get("tags", [])
		var local_team := maxi(_match_controller.get_team("local"), 1)
		var first := maxi(0, tags.size() - _tag_pool.size())
		for i in range(_tag_pool.size()):
			if first + i < tags.size():
				_tag_pool[i].set_tag(tags[first + i], local_team)
			else:
				_tag_pool[i].hide_tag()
	else:
		for tag in _tag_pool:
			tag.hide_tag()
	# Gun Game client: the snapshot rung is truth — equip on change
	# (host/solo equip in _on_gg_level_changed the moment it moves).
	if _match_controller.is_gun_game() and _combat != null \
			and not _match_controller.objective_authoritative:
		var lvl := _match_controller.gg_level_of("local")
		if lvl != _gg_local_level_applied:
			var demoted := _gg_local_level_applied >= 0 and lvl < _gg_local_level_applied
			_gg_local_level_applied = lvl
			_combat.weapon_locked = true
			_combat.force_equip(_match_controller.gg_weapon_of("local"))
			_rewards.on_gg_level_changed(lvl, MatchController.gg_ladder_size(),
				MatchController.gg_weapon_name(_match_controller.gg_weapon_of("local")),
				demoted)
	if _match_controller.is_hardpoint():
		if _hardpoint_zone != null:
			_hardpoint_zone.set_state(state)
	elif _hardpoint_zone != null:
		_hardpoint_zone.hide_zone()
	if _match_controller.is_domination():
		var points: Array = state.get("points", [])
		for i in range(mini(points.size(), _dom_zones.size())):
			_dom_zones[i].set_point_state(points[i])
	else:
		for zone in _dom_zones:
			zone.hide_zone()
	if _touch_ui != null:
		_touch_ui.set_objective(state, maxi(_match_controller.get_team("local"), 1))

## Domination flip: re-task bots at once + host re-broadcasts so
## client chips/zones flip with the capture, not a second later.
func _on_point_owner_changed(_point_index: int, _owner: int) -> void:
	if _spawner != null:
		_spawner.refresh_objectives()
	_sync_objective_visuals()
	if _net_manager != null and _net_manager.is_server() and _net_manager.is_in_match():
		_net_manager.broadcast_match_snapshot(_match_controller.get_snapshot())

## Respawn-wave sync: the roster clock (wave tick) drives the
## body timer, so local + bots revive together on the wave.
func _on_roster_player_died(player_id: String) -> void:
	if _match_controller == null or not _match_controller.uses_respawn_waves():
		return
	var wait := _match_controller.respawn_wait_for(player_id)
	if player_id == "local":
		if _combat != null:
			_combat.override_respawn_wait(wait)
	elif _spawner != null:
		var bot := _spawner.get_bot(player_id)
		if bot != null and bot.combat != null:
			bot.combat.override_respawn_wait(wait)

func _on_team_score_changed(_team: int, _score: int) -> void:
	_sync_objective_visuals()
	if _net_manager != null and _net_manager.is_server() and _net_manager.is_in_match():
		_net_manager.broadcast_match_snapshot(_match_controller.get_snapshot())

func _on_hill_changed(_hill_index: int) -> void:
	_last_hill_index = _match_controller.hill_index
	if _spawner != null:
		_spawner.refresh_objectives()
	_sync_objective_visuals()
	if _net_manager != null and _net_manager.is_server() and _net_manager.is_in_match():
		_net_manager.broadcast_match_snapshot(_match_controller.get_snapshot())

## Kill Confirmed tag dropped: bots re-task onto it at once, host
## re-broadcasts so client tag visuals appear with the death.
func _on_tag_dropped(_tag: Dictionary) -> void:
	if _spawner != null:
		_spawner.refresh_objectives()
	_sync_objective_visuals()
	if _net_manager != null and _net_manager.is_server() and _net_manager.is_in_match():
		_net_manager.broadcast_match_snapshot(_match_controller.get_snapshot())

## Tag collected: local medal/popup + motif, bots re-task, host
## re-broadcasts the score + remaining tags.
func _on_tag_collected(_tag_id: int, collector_id: String, confirmed: bool) -> void:
	if collector_id == "local":
		_rewards.on_tag_collected(confirmed)
		AudioManager.play_announcer("kill_confirmed" if confirmed else "tag_denied")
	if _spawner != null:
		_spawner.refresh_objectives()
	_sync_objective_visuals()
	if _net_manager != null and _net_manager.is_server() and _net_manager.is_in_match():
		_net_manager.broadcast_match_snapshot(_match_controller.get_snapshot())

## Gun Game rung change (host/solo): re-equip the body that moved —
## local viewmodel via force_equip, bot via set_gun — banner for
## the local player, host re-broadcasts the ladder.
func _on_gg_level_changed(player_id: String, level: int, weapon_kind: int) -> void:
	if player_id == "local" and _combat != null:
		var demoted := _gg_local_level_applied >= 0 and level < _gg_local_level_applied
		_gg_local_level_applied = level
		_combat.force_equip(weapon_kind)
		_rewards.on_gg_level_changed(level, MatchController.gg_ladder_size(),
			MatchController.gg_weapon_name(weapon_kind), demoted)
		AudioManager.play_announcer("demoted" if demoted else "level_up")
	elif _spawner != null:
		var bot := _spawner.get_bot(player_id)
		if bot != null:
			bot.set_gun(weapon_kind)
	_sync_objective_visuals()
	if _net_manager != null and _net_manager.is_server() and _net_manager.is_in_match():
		_net_manager.broadcast_match_snapshot(_match_controller.get_snapshot())

## Audio wiring (Sound stream): hit sound on every confirmed hit,
## footsteps (local 2D, bots 3D positional), ambience under the game.
func _wire_audio() -> void:
	_combat.hit_confirmed.connect(func(_dmg: float, head: bool, killed: bool) -> void:
		AudioManager.play_hit_variant(head, killed, _combat.last_hit_zone,
			_combat.last_hit_armored, _combat.last_hit_armour_broken)
		if killed:
			AudioManager.register_local_kill())
	_movement.stepped_detail.connect(func(kind: String, surface: String, left_foot: bool) -> void:
		AudioManager.play_footstep_local(kind, surface, left_foot)
		# Dust at the raycast contact point, tinted by surface.
		if _effects != null and _movement.last_step_hit:
			_effects.footstep_puff(_movement.last_step_position, surface,
				0.6 if kind == "footstep_crouch" else
				1.3 if kind == "footstep_sprint" else 1.0)
		# Enemies hear the gait radius (§6); local step stays 2D.
		AudioManager.emit_sound_event(kind, _movement.global_position))
	_movement.action_sound.connect(func(kind: String) -> void:
		AudioManager.play_action(kind, -8.0)
		AudioManager.emit_sound_event(kind, _movement.global_position))
	AudioManager.start_ambient_for("dry_dock" if _map_id == 1 else "container_yard")

## Net wiring (Slice 2): the NetManager owns the ENet connection, the
## adapter translates it into the menu's contract, and this lead wires
## the game consequences (roster, hit confirmation, kill attribution)
## into the MatchController. The host is the authority for score; each
## peer keeps a LOCAL controller for its own HUD/feed/timer.
func _wire_net() -> void:
	_net_manager = TryHardsNetManager.new()
	_net_manager.name = "NetManager"
	add_child(_net_manager)
	_net_adapter = TryHardsNetAdapter.new(_net_manager)
	_net_adapter.name = "NetAdapter"
	add_child(_net_adapter)
	_menu.set_net(_net_adapter)
	_net_manager.register_local_player(_movement, _combat)
	# The host's controller is the score/protection authority — the
	# NetManager needs it for the server-side spawn-protection check.
	_net_manager.match_controller = _match_controller
	_net_manager.match_snapshot_received.connect(_on_net_match_snapshot)
	_match_controller.score_changed.connect(_on_controller_score_changed)
	# Direct-IP join (the JoinUI IP field + JOIN button) — the menu
	# connects the discovered-host rows itself; this field needs the
	# adapter, which only the lead has.
	var join_ui := _menu.get_node_or_null("JoinUI")
	if join_ui != null and join_ui.has_signal("join_ip_requested"):
		join_ui.join_ip_requested.connect(_net_adapter.join_ip)
	_net_manager.peer_joined.connect(_on_net_peer_joined)
	_net_manager.peer_left.connect(_on_net_peer_left)
	_net_manager.remote_hit_confirmed.connect(_on_remote_hit_confirmed)
	# Equipment effects (Phase 6): server-validated flash/stun
	# for the local player + smoke clouds from other peers.
	_net_manager.equipment_effect.connect(_on_equipment_effect)
	_net_manager.smoke_cloud.connect(_on_smoke_cloud)
	# LAN replication events (params only): remote shots render
	# tracer/muzzle/sound (suppression already applied by net),
	# state samples feed killcam remote tracking, death events
	# name the killer for the killcam before the health mirror.
	_net_manager.remote_shot.connect(_on_remote_shot)
	_net_manager.remote_player_sample.connect(_on_remote_player_sample)
	_net_manager.player_death_event.connect(_on_player_death_event)
	_net_manager.pvp_kill.connect(_on_pvp_kill)
	_net_manager.match_ended.connect(_on_net_match_ended)

func _on_net_peer_joined(peer_id: int, player_name: String) -> void:
	# A human joined (host or client, lobby or mid-match): roster them
	# and shrink the bot filler. The controller id is str(peer_id);
	# the local player stays "local".
	_match_controller.on_human_joined(str(peer_id), player_name)
	# Host only: the newcomer needs the full match state (scores,
	# standings, timer) — the roster RPC names the players, this
	# snapshot gives them the scores. Harmless for existing clients
	# (applying the same state emits nothing).
	if _net_manager != null and _net_manager.is_server():
		_net_manager.broadcast_match_snapshot(_match_controller.get_snapshot())

func _on_net_peer_left(peer_id: int) -> void:
	_match_controller.on_human_left(str(peer_id))
	if _killcam != null:
		_killcam.unregister(str(peer_id))

## Relayed remote shot: tracer + muzzle flash + world gunshot.
## Suppression (near-miss) was already applied by NetManager
## from the server-computed distance; this is presentation only.
func _on_remote_shot(_shooter_peer_id: int, origin: Vector3,
		end: Vector3, weapon_kind: int, _near_miss_dist: float) -> void:
	if _tracer_pool != null:
		_tracer_pool.fire(origin, end)
	var dir := (end - origin).normalized() \
		if end.distance_squared_to(origin) > 0.01 else Vector3.FORWARD
	if _effects != null:
		_effects.muzzle_flash(origin, dir, 1.0, GunData.load_for_kind(weapon_kind).gun_id if GunData.load_for_kind(weapon_kind) != null else "")
	var gun := GunData.load_for_kind(weapon_kind)
	if gun != null:
		AudioManager.play_world_event("gunshot_" + gun.gun_id, origin)

## Replicated state sample -> killcam ring for that remote peer,
## so a LAN killer's run-up replays from their real aim path.
## Registers on first sample (puppet node as the hide-body).
func _on_remote_player_sample(peer_id: int, pos: Vector3,
		yaw: float, pitch: float, weapon_kind: int,
		alive: bool) -> void:
	if _killcam == null or _net_manager == null:
		return
	var id := str(peer_id)
	# Register/refresh every sample: the registry name arrives
	# after the placeholder, and the puppet node is recreated
	# per match — register_remote updates both in place.
	var info := _net_manager.get_player_info(peer_id)
	var body: Node3D = null
	if _net_manager._players_root != null:
		body = _net_manager._players_root.get_node_or_null(id) \
			as Node3D
	_killcam.register_remote(id,
		String(info.get("name", "Player %d" % peer_id)), body)
	_killcam.ingest_remote_sample(id, pos, yaw, pitch,
		weapon_kind, alive)

## Server death event: if WE died, name the killer (+weapon) for
## the killcam replay that _on_local_died starts right after.
func _on_player_death_event(victim_peer_id: int,
		killer_peer_id: int, _from_pos: Vector3, _headshot: bool,
		weapon_kind: int, _impulse: Vector3) -> void:
	if _killcam == null or _net_manager == null:
		return
	if victim_peer_id == _net_manager.local_peer_id() \
			and killer_peer_id != victim_peer_id:
		_killcam.note_attacker(str(killer_peer_id), weapon_kind)

func _on_remote_hit_confirmed(damage: float, headshot: bool, killed: bool, victim_peer_id: int) -> void:
	# Local predicted feedback already fired same-frame when the shot
	# was claimed (hitmarker/number/sound in player_combat), so the
	# server confirmation must NOT repeat it (double number/sound).
	# It only upgrades to the kill confirm the prediction could not
	# know, for client and host alike.
	if _net_manager == null or not killed:
		return
	if _touch_ui != null:
		_touch_ui.show_hitmarker(0.0, headshot, true)
	AudioManager.play_hit_variant(headshot, true,
		_combat.last_hit_zone if _combat != null else "",
		_combat.last_hit_armored if _combat != null else false,
		_combat.last_hit_armour_broken if _combat != null else false)
	AudioManager.register_local_kill()
	if _combat != null:
		var victim_id := str(victim_peer_id) if victim_peer_id != 0 else _combat.last_hit_victim_id
		if victim_id != "":
			_match_controller.record_kill("local", victim_id, _combat.current_weapon)
			_combat.kills += 1 # the HUD score reads combat.kills
			_rewards.on_local_kill({"victim_id": victim_id, "headshot": headshot})

## Host only: any score change re-broadcasts the full snapshot, so
## clients learn remote-vs-remote kills and the standings stay true.
func _on_controller_score_changed(_player_id: String, _kills: int, _deaths: int) -> void:
	if _net_manager != null and _net_manager.is_server() and _net_manager.is_in_match():
		_net_manager.broadcast_match_snapshot(_match_controller.get_snapshot())

## Client only: the host's snapshot arrived — remap identities, then
## apply it. The remap keeps "local" = us (the host's snapshot calls
## the host "local" and us str(peer_id); applying it raw would make
## our own kills/deaths credit the host). The controller emits
## match_started / match_ended on the transitions, so a mid-match
## joiner starts and every peer ends together.
func _on_net_match_snapshot(snapshot: Dictionary) -> void:
	if _net_manager == null or _net_manager.is_server() or _match_controller == null:
		return
	# Host's map first: rebuild arena/objectives before the snapshot
	# flips us to PLAYING (set_map is ignored mid-match by design).
	var snap_map := int(snapshot.get("map_id", _map_id))
	if snap_map != _map_id:
		_apply_map(snap_map)
	var remapped := MatchController.remap_snapshot_for_client(
		snapshot, _net_manager.local_peer_id(), _match_controller.get_player_name("local"))
	_match_controller.apply_snapshot(remapped)
	if _match_controller.is_team_mode():
		_combat.team_id = maxi(_match_controller.get_team("local"), 1)
		_sync_objective_visuals()

func _on_pvp_kill(shooter_peer_id: int, victim_peer_id: int) -> void:
	# HOST ONLY (only the server runs the damage authority). Records a
	# remote player killing another remote player. Skips the two cases
	# the local paths already cover, or the kill would double-record:
	# shooter is us -> kill_attributed; victim is us -> killed_by + died.
	if _net_manager == null:
		return
	var local_id := _net_manager.local_peer_id()
	if shooter_peer_id == local_id or victim_peer_id == local_id:
		return
	# pvp_kill carries no weapon kind (the feed does not show weapons).
	_match_controller.record_kill(str(shooter_peer_id), str(victim_peer_id), WeaponDefs.WeaponKind.AK)

func _on_local_killed_by(shooter_peer_id: int) -> void:
	# The server named our killer BEFORE driving our death flow, so
	# record the damage now — died fires synchronously inside the
	# death flow and record_death credits the last attacker.
	if _match_controller == null or _net_manager == null:
		return
	var shooter_id := "local" if shooter_peer_id == _net_manager.local_peer_id() else str(shooter_peer_id)
	_match_controller.record_damage("local", shooter_id, 0.0, WeaponDefs.WeaponKind.AK)
	# Killcam attribution fallback (death event normally notes
	# first, with the weapon; this keeps it if that was missed).
	if _killcam != null and shooter_id != "local":
		_killcam.note_attacker(shooter_id)

func _on_net_match_ended(_reason: String) -> void:
	# The server left (or we left): stop the local match too. The menu
	# stays where it is — the player pauses out to home from there.
	# Guarded: _on_match_abandoned calls leave_match, which would emit
	# match_ended again, but stop_match early-returns once offline.
	if _match_controller != null and _match_controller.state == MatchController.MatchState.PLAYING:
		_on_match_abandoned()

func _connect_local_sync() -> void:
	# The local PlayerSync is created lazily by host/join, and
	# re-created on every rejoin — connect killed_by to the live one.
	if _net_manager == null:
		return
	var sync: PlayerSync = _net_manager._local_sync
	if sync == null:
		return
	if is_instance_valid(_killed_by_sync) and _killed_by_sync == sync:
		return
	_killed_by_sync = sync
	sync.killed_by.connect(_on_local_killed_by)


## Minimap/radar (Patrick 2026-12-17 #2): self arrow + teammates
## always, enemies only while revealed by firing (2.5 s). Bots and
## remote players are enemies (FFA; teammate kind ready for TDM).
func _sync_minimap() -> void:
	if _touch_ui == null or _touch_ui.minimap == null or _movement == null:
		return
	var mm := _touch_ui.minimap
	var alive := 1
	if _spawner != null:
		for b in _spawner.spawned_bots:
			if b != null and b.combat != null and not b.combat.is_dead:
				alive += 1
	_touch_ui.set_alive_count(alive)
	mm.set_actor("local", _movement, Minimap.Kind.SELF)
	if _movement.view_rig != null:
		mm.set_self_yaw(_movement.view_rig.rotation.y)
	if _spawner != null:
		for b in _spawner.spawned_bots:
			if b == null:
				continue
			var id := "bot_%d" % b.get_instance_id()
			var kind := Minimap.Kind.ENEMY
			if _match_controller != null and _match_controller.is_team_mode() \
					and b.team_id != 0 and b.team_id == _match_controller.get_team("local"):
				kind = Minimap.Kind.TEAMMATE
			mm.set_actor(id, b, kind)
			if b.combat != null and not _minimap_fired_connected.has(id):
				_minimap_fired_connected[id] = true
				b.combat.fired.connect(func() -> void:
					# Suppressor: firing does not reveal on minimap.
					if _touch_ui != null and _touch_ui.minimap != null \
							and (b.combat == null or b.combat.current_gun() == null \
							or b.combat.current_gun().reveal_on_fire):
						_touch_ui.minimap.reveal(id))
	if _net_manager != null and _net_manager._players_root != null:
		for child in _net_manager._players_root.get_children():
			var sync := child as PlayerSync
			if sync == null or sync.is_local:
				continue
			var id := "peer_%d" % sync.peer_id
			var kind := Minimap.Kind.ENEMY
			if _match_controller != null and _match_controller.is_team_mode() \
					and _match_controller.get_team(str(sync.peer_id)) != 0 \
					and _match_controller.get_team(str(sync.peer_id)) == _match_controller.get_team("local"):
				kind = Minimap.Kind.TEAMMATE
			mm.set_actor(id, sync, kind)
			if not _minimap_fired_connected.has(id):
				_minimap_fired_connected[id] = true
				sync.fired.connect(func() -> void:
					if _touch_ui != null and _touch_ui.minimap != null:
						_touch_ui.minimap.reveal(id))

## Ping: marker where the crosshair points (raycast 60 m), else
## 15 m ahead. Shows on minimap + a world diamond label, 5 s.
func _on_ping_pressed() -> void:
	if _movement == null or _touch_ui == null or _touch_ui.minimap == null:
		return
	var cam := get_viewport().get_camera_3d()
	var target := _movement.global_position + Vector3(0, 1, 0)
	if cam != null:
		var from := cam.global_position
		var dir := -cam.global_transform.basis.z
		target = from + dir * 15.0
		var space := get_world_3d().direct_space_state
		var query := PhysicsRayQueryParameters3D.create(from, from + dir * 60.0)
		query.exclude = [_movement.get_rid()]
		var hit := space.intersect_ray(query)
		if not hit.is_empty():
			target = hit["position"]
	_touch_ui.minimap.add_ping(target)
	var to_ping := target - _movement.global_position
	_touch_ui.set_compass_marker(rad_to_deg(atan2(to_ping.x, -to_ping.z)))
	var marker := Label3D.new()
	marker.text = "◆ PING"
	marker.font_size = 64
	marker.modulate = Color(0.0, 0.90, 1.0)
	marker.outline_size = 12
	marker.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	marker.no_depth_test = true
	marker.global_position = target + Vector3(0, 1.2, 0)
	add_child(marker)
	get_tree().create_timer(Minimap.PING_SECS).timeout.connect(marker.queue_free)

func _connect_bot_footsteps() -> void:
	# Bots spawn dynamically; connect each one's stepped signal once.
	if _spawner == null:
		return
	for b in _spawner.spawned_bots:
		if b == null:
			continue
		var id := b.get_instance_id()
		if _bot_footsteps_connected.has(id):
			continue
		_bot_footsteps_connected[id] = true
		if _killcam != null and b.roster_id != "":
			_killcam.register(b.roster_id, b, b.combat,
				b.roster_id.to_upper())
		b.bot_stepped.connect(func(pos: Vector3, kind: String,
				surface: String, left_foot: bool, contact: Vector3) -> void:
			AudioManager.play_footstep_kind(pos, kind, surface, left_foot)
			# Surface dust only where it can be seen (phone budget).
			if _effects != null and _movement != null \
					and pos.distance_to(_movement.global_position) < 25.0:
				_effects.footstep_puff(contact, surface,
					0.6 if kind == "footstep_crouch" else
					1.3 if kind == "footstep_sprint" else 1.0))
		b.action_sound.connect(func(kind: String) -> void:
			AudioManager.play_world_event(kind, b.global_position))

## Settings apply (Depth 2): graphics level + frame cap + the touch
## sensitivity + the viewmodel hip FOV. The level's full rendering
## profile (MSAA, 3D render scale, sun shadows on/off, cascade splits,
## shadow distance, shadow atlas size, soft-shadow quality) is applied
## live by FeelAdaptiveQuality.apply_level — including the atlas, which
## RenderingServer can resize at runtime. The manual shadow-distance
## slider rules only while adaptive quality is off; while adaptive is
## on, the level's distance rules (session-only step-downs included).
func _apply_settings() -> void:
	if _settings == null:
		return
	# FPS cap logic: player frame-rate setting clamped to panel
	# refresh (120 on a 60 Hz screen must not run uncapped into
	# thermal throttling). Vsync on for the same reason; the
	# adaptive budget uses the identical clamp.
	Engine.max_fps = FeelAdaptiveQuality.fps_cap_for(
		_settings.frame_rate, DisplayServer.screen_get_refresh_rate())
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED)
	if not _adaptive_applying:
		# A settings-panel change is the player's saved choice: it
		# becomes the ceiling adaptation may recover toward.
		_graphics_ceiling = _settings.graphics
		_settings.graphics_persist = _settings.graphics
		_adaptive.set_ceiling(_graphics_ceiling)
	var sun := find_child("Sun", true, false) as DirectionalLight3D
	var shadow_override := -1.0 if _settings.adaptive_quality \
		else _settings.shadow_distance
	# FPV SubViewport found generically (the viewmodel owns its
	# tree; perf only sets MSAA + 3D scale on its viewport).
	var vm_viewport: Viewport = null
	if _viewmodel != null:
		var vps := _viewmodel.find_children("*", "SubViewport", true, false)
		if not vps.is_empty():
			vm_viewport = vps[0] as Viewport
			_vm_viewport = vps[0] as SubViewport
	FeelAdaptiveQuality.apply_level(_settings.graphics, sun, get_viewport(),
		shadow_override, vm_viewport, _effects,
		_settings.render_scale_override)
	# Phase 8: effects quality + audio split live-apply.
	if _effects != null:
		_effects.set_effects_quality(_settings.effects_quality)
	_settings.apply_volume()
	AudioManager.set_footstep_boost(_settings.footstep_boost)
	# Per-tier costs (TPS IK quality, far shadow casting) follow
	# the new level on bodies already in the world.
	if _movement != null and _movement.world_model != null:
		_movement.world_model.refresh_perf_quality()
	if _spawner != null:
		for b in _spawner.spawned_bots:
			if b != null and b.world_model != null:
				b.world_model.refresh_perf_quality()
	if _touch_ui != null:
		_touch_ui.look_sensitivity = _settings.look_sensitivity
		# FeelWire (BUILD 10): damage numbers, per-scope sens, gyro,
		# aim assist, HUD layout — applied here, not just stored.
		_touch_ui.apply_feel_settings(_settings)
	if _viewmodel != null and "hip_fov_override" in _viewmodel:
		_viewmodel.hip_fov_override = _settings.hip_fov
	if _viewmodel != null and "ads_fov_sync" in _viewmodel:
		_viewmodel.ads_fov_sync = _settings.ads_fov_sync
	if _viewmodel != null and "weapon_fov_override" in _viewmodel:
		_viewmodel.weapon_fov_override = _settings.weapon_fov
	# Intelligent Movement assists + corner slice (Patrick 2026-12-19).
	if _movement != null:
		_movement.sprint_assist = _settings.sprint_assist
		_movement.mantle_assist = _settings.mantle_assist
		_movement.crouch_assist = _settings.crouch_assist
		_movement.crouch_tap_mode = _settings.crouch_mode == TryHardsSettings.BTN_TAP
		_movement.prone_button_enabled = not _settings.hide_prone
	if _combat != null:
		# Health mode (Phase 4): shared default for new bots +
		# live apply to local and spawned bots.
		PlayerCombat.shared_health_mode = _settings.health_mode
		if _net_manager != null:
			_net_manager.health_mode = _settings.health_mode
		_combat.set_health_mode(_settings.health_mode)
		if _spawner != null:
			for b in _spawner.spawned_bots:
				if b != null and b.combat != null:
					b.combat.set_health_mode(_settings.health_mode)
		# Suppression + shake (Phase 5): slider values live-apply.
		PlayerCombat.shared_suppression_intensity = _settings.suppression_intensity
		_combat.suppression_intensity = _settings.suppression_intensity
		if _spawner != null:
			for b in _spawner.spawned_bots:
				if b != null and b.combat != null:
					b.combat.suppression_intensity = _settings.suppression_intensity
		if _movement != null:
			_movement.shake_intensity = _settings.shake_intensity
		# Equipment (Phase 6): CTRL cycle switches live with a
		# refill; arc preview toggle. Loadout still sets the
		# spawn kind at match start (_apply_loadout).
		if _combat.equipment_kind != _settings.equipment_type:
			_combat.set_equipment(_settings.equipment_type, true)
		_combat.arc_preview_enabled = _settings.arc_preview
		_combat.fast_throw = _settings.fast_throw
		_combat.quick_switch = _settings.quick_switch
		_combat.reload_interrupts_ads = _settings.reload_interrupts_ads
	if _viewmodel != null and "corner_slice_enabled" in _viewmodel:
		_viewmodel.corner_slice_enabled = _settings.corner_slice
	if _perf_probe != null:
		_perf_probe.visible = _settings.perf_overlay
		var tier_names := ["LOW", "MED", "HIGH"]
		_perf_probe.info_text = "tier %s  scale %.2f  target %d fps  bots %d  %s" % [
			tier_names[clampi(_settings.graphics, 0, 2)],
			FeelAdaptiveQuality.render_scale_for(_settings.graphics,
				_settings.render_scale_override),
			_settings.frame_rate,
			_spawner.spawned_bots.size() if _spawner != null else 0,
			RenderingServer.get_video_adapter_name()]

## Armour plate pickups (Phase 4): fixed spawns near both bases
## + centre lanes, respawning. Visible in every mode; pickup only
## works in PLATES/BOTH (combat.pickup_plate gates it).
func _build_plate_pickups() -> void:
	for spot in _map_def.get("plate_spots", []):
		var pickup := ArmourPlatePickup.new()
		pickup.name = "PlatePickup"
		_pickups_root.add_child(pickup)
		pickup.global_position = spot

## Equipment pickups (Phase 6): one fixed spawn per kind on the
## side lanes, respawning. Combat gates the take (same kind
## tops up, different kind only with empty hands).
func _build_equipment_pickups() -> void:
	var spots: Dictionary = _map_def.get("equipment_spots", {})
	for kind in spots:
		var pickup := EquipmentPickup.new()
		pickup.kind = kind
		pickup.name = "EquipmentPickup%s" % Grenade.name_for_kind(kind)
		_pickups_root.add_child(pickup)
		pickup.global_position = spots[kind]

func _notification(what: int) -> void:
	# Phase 9: clean-shutdown marker so the next launch can tell a
	# quit from a crash (TelemetryLog running flag).
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		TelemetryLog.end_session("window_close")

func _process(delta: float) -> void:
	_elapsed += delta
	TelemetryLog.feed_frame(delta) # Phase 9: 5 s FPS log lines
	if _combat != null:
		# Downed only when someone can revive: bots present (medic)
		# or a LAN match (teammate). Solo with 0 bots = instant
		# death as before, never a 20 s bleed with no rescue.
		# Team modes (CODM MP): no downed/revive for anyone.
		var team_mode := _match_controller != null and _match_controller.is_team_mode() \
			and _match_controller.state == MatchController.MatchState.PLAYING
		_combat.can_be_downed = not team_mode and \
			((_spawner != null and not _spawner.spawned_bots.is_empty()) \
			or (_net_manager != null and _net_manager.is_in_match()))
	# Breathing loop follows local state (dead>downed>ADS>sprint);
	# set_breath no-ops on unchanged kind, so per-frame is safe.
	if _movement != null and _combat != null:
		AudioManager.update_breath_from_state(
			_movement.state in [PlayerMovement.State.SPRINT,
				PlayerMovement.State.TAC_SPRINT],
			_combat.is_ads, _combat.is_dead, _combat.is_downed)
	# B2: bot footstep wiring scan at 4 Hz, not every frame (bots
	# spawn at most every SPAWN_INTERVAL; <=0.25 s connect delay).
	_footstep_connect_acc += delta
	if _footstep_connect_acc >= 0.25:
		_footstep_connect_acc = 0.0
		_connect_bot_footsteps()
	_sync_objective(delta)
	_minimap_sync_acc += delta
	if _minimap_sync_acc >= 1.0 / 15.0: # minimap redraws at 15 Hz; sync no faster
		_minimap_sync_acc = 0.0
		_sync_minimap()
	# §5/§6 own body: legs visible only slide/mantle/prone; hitbox
	# stance follows the movement state.
	if _movement != null and _movement.world_model != null:
		var pose: int = _movement.current_pose
		_movement.world_model.set_own_legs_visible(
			pose in [PlayerMovement.Pose.SLIDE, PlayerMovement.Pose.MANTLE,
				PlayerMovement.Pose.PRONE])
		var stance := PlayerSnapshot.Stance.STAND
		match _movement.state:
			PlayerMovement.State.CROUCH_IDLE, PlayerMovement.State.CROUCH_WALK:
				stance = PlayerSnapshot.Stance.CROUCH
			PlayerMovement.State.SLIDE:
				stance = PlayerSnapshot.Stance.SLIDE
			PlayerMovement.State.PRONE, PlayerMovement.State.DOWNED, PlayerMovement.State.DEAD:
				stance = PlayerSnapshot.Stance.PRONE
		# Dive is AIR state with Pose.DIVE: prone stance, matching
		# PlayerSync.stance_for_state, so the host's own recorded
		# lag-comp capsules shrink like a remote diver's (audit G1).
		if pose == PlayerMovement.Pose.DIVE:
			stance = PlayerSnapshot.Stance.PRONE
		if _movement.world_model.stance() != stance:
			_movement.world_model.set_stance(stance)
		if _movement.world_model.hitboxes != null:
			_movement.world_model.hitboxes.set_active(
				_combat == null or not _combat.is_dead)
	_connect_local_sync()
	if _tick_debug:
		_tick_t += delta
		if _tick_t >= 2.0:
			_tick_t = 0.0
			var spd := 0.0
			var tree_state := "no-anim"
			var blend := -1.0
			if _movement != null:
				spd = _movement.speed
				if _movement.character_anim != null:
					tree_state = _movement.character_anim.current_tree_state()
					blend = _movement.character_anim.current_blend()
			print("TICK t=%.1f player=%s speed=%.2f tree=%s blend=%.2f fps=%d health=%.0f kills=%d ammo=%d" % [
				_elapsed, _movement.global_position if _movement != null else Vector3.ZERO,
				spd, tree_state, blend, Engine.get_frames_per_second(),
				_combat.health if _combat != null else -1.0,
				_combat.kills if _combat != null else -1,
				_combat.ammo_in_mag if _combat != null else -1])
			if _spawner != null and not _spawner.spawned_bots.is_empty():
				var parts: Array[String] = []
				for b in _spawner.spawned_bots:
					parts.append("%s(%.1f,%.1f,%.1f)" % [b.name, b.global_position.x, b.global_position.y, b.global_position.z]) # Review F10: Y included, so the log proves bots stay on the ground.
				print("  BOTS: " + " ".join(parts))
	# Adaptive quality: frame-time p95/p99 windows (FeelAdaptive-
	# Quality.feed_frame) while PLAYING and in MENU/lobby (perf
	# emergency 2026-12-23: menu-only slideshow at auto-High never
	# stepped down because feeding was PLAYING-only; PAUSED still
	# excluded — frozen frames are not a GPU verdict). Steps are SESSION-ONLY —
	# _settings.graphics moves but is never saved, and the scaler
	# never steps above the player's saved level (ceiling), so one
	# bad window cannot ratchet the game down forever and recovery
	# cannot override the player's choice. Hysteresis + cooldowns
	# in the scaler stop oscillation.
	var now_usec := Time.get_ticks_usec()
	var frame_ms := float(now_usec - _last_frame_usec) / 1000.0 \
		if _last_frame_usec > 0 else 16.7
	_last_frame_usec = now_usec
	_refresh_rate_acc += delta
	if _refresh_rate_acc >= 1.0:
		_refresh_rate_acc = 0.0
		_refresh_rate_cache = DisplayServer.screen_get_refresh_rate()
	if _menu != null and _menu.state != MenuController.GameState.PAUSED \
			and _settings != null and _settings.adaptive_quality:
		var next_level := _adaptive.feed_frame(frame_ms,
			_settings.graphics, FeelAdaptiveQuality.effective_target_fps(
				_settings.frame_rate, _refresh_rate_cache))
		if next_level != _settings.graphics:
			print("[TryHards] Adaptive quality: p95 %.1f ms p99 %.1f ms (target %d fps), graphics %d -> %d (session only, ceiling %d)" % [
				_adaptive.last_p95_ms, _adaptive.last_p99_ms,
				_settings.frame_rate, _settings.graphics, next_level,
				_graphics_ceiling])
			_settings.graphics = next_level
			_adaptive_applying = true
			_apply_settings()
			_adaptive_applying = false
	# Pass 1 answer (menu backdrop): the viewmodel gun is hidden while
	# the menu is up, so the arena shows through the translucent menu
	# bg without the gun silhouette bleeding through (the Pass 1 fix
	# that made the bg opaque). The gun returns on PLAY. Hiding the
	# node only stops rendering — its _process (ADS FOV) keeps running.
	if _viewmodel != null:
		var playing := _menu != null and _menu.state == MenuController.GameState.PLAYING
		# Phase 7: no gun in the death cam / killcam.
		var dead := _combat != null and _combat.is_dead
		_viewmodel.visible = playing and not dead
		# Transparent full-screen VM viewport must not render
		# behind the menu/lobby (second full-screen pass).
		if _vm_viewport != null:
			var want := SubViewport.UPDATE_ALWAYS if playing else SubViewport.UPDATE_DISABLED
			if _vm_viewport.render_target_update_mode != want:
				_vm_viewport.render_target_update_mode = want
	# Round-5 F5: in MENU the camera pitches down further (-0.20 rad,
	# was -0.12) — at 1280x720 the first screen was still ~35% empty
	# sky and ~55% flat dark ground, with the arena a thin band at the
	# horizon. The pitch only applies in MENU — in PLAYING the player's
	# look input owns it, starting from wherever the menu left it.
	if _menu != null and _menu.state == MenuController.GameState.MENU and _movement != null and _movement.view_rig != null:
		var rig := _movement.view_rig
		var e: Vector3 = rig.rotation
		rig.rotation = Vector3(-0.20, e.y, e.z)
	if not _demo:
		return
	_demo_t += delta
	if _demo_t > 0.5 and not _demo_played and _menu != null and _menu.state == MenuController.GameState.MENU:
		_demo_played = true
		_menu.on_play_pressed()
	if _menu != null and _menu.state == MenuController.GameState.PLAYING:
		# No walk: the demo stands at the start spawn (PLAYER_SPAWN)
		# and looks at the bots across the arena. Walking 1 s put the player
		# 2 m behind the bots (z 21-22) and the screenshot was two bot
		# backs filling the frame. Movement is proven by the GUT suite
		# + the run1 walk-to-wall log, not by this screenshot.
		if _touch_ui != null:
			_touch_ui.demo_mode = true
			_touch_ui.demo_stick = Vector2.ZERO
		if _movement != null and _movement.view_rig != null:
			# Review F6: aim at the nearest live bot, so the demo
			# actually shoots one. The old sway (0.2*sin) fired at
			# empty courtyard and every run ended KILLS 0 — the
			# "shoot a bot" half of the must-not-break was proven
			# only by a unit test, never by a run of the game.
			var target: Node3D = _nearest_bot()
			if target != null:
				var d: Vector3 = target.global_position - _movement.global_position
				_movement.view_rig.rotation.y = atan2(-d.x, -d.z)
				_movement.view_rig.rotation.x = 0.0
			else:
				_movement.view_rig.rotation.y = 0.2 * sin(_demo_t * 0.6)
		# Demo fires twice a second (was once): with 34 damage a bot
		# needs 3 hits, and at 1/s the run ended before a kill landed.
		_demo_fire_t += delta
		if _demo_fire_t >= 0.5 and _combat != null:
			_demo_fire_t = 0.0
			_combat.try_fire(true, true)
	if _demo_t > 2.0 and not _demo_shot:
		_demo_shot = true
		_save_screenshot()

func _nearest_bot() -> Node3D:
	# Review F6: the closest live bot to the player, or null.
	if _spawner == null or _movement == null:
		return null
	var best: Node3D = null
	var best_d := INF
	for b in _spawner.spawned_bots:
		if b.health <= 0.0:
			continue
		var d: float = _movement.global_position.distance_squared_to(b.global_position)
		if d < best_d:
			best_d = d
			best = b
	return best

func _schedule_shot() -> void:
	# --shot-at N (Pass 3): screenshot at N seconds instead of 3.0, so
	# a late moment (the match-end screen) can be captured.
	var delay := 3.0
	var args := OS.get_cmdline_user_args()
	if "--shot-at" in args:
		var i := args.find("--shot-at")
		if i + 1 < args.size():
			delay = float(args[i + 1])
	await get_tree().create_timer(delay).timeout
	_save_screenshot()
	get_tree().quit()

func _save_screenshot() -> void:
	# Q-01: the headless dummy renderer returns a null texture, so
	# get_image() on it is null and save_png on null errors (and with -d
	# the debugger breaks and the process hangs). Guard it.
	var tex: Texture2D = get_viewport().get_texture()
	if tex == null:
		print("[TryHards] Screenshot skipped: no viewport texture (headless)")
		return
	var img: Image = tex.get_image()
	if img == null:
		print("[TryHards] Screenshot skipped: no viewport image (headless)")
		return
	var path := "res://out/screenshot.png"
	var err: Error = img.save_png(path)
	if err == OK:
		print("[TryHards] Screenshot saved: %s (%dx%d)" % [path, img.get_width(), img.get_height()])
	else:
		push_error("[TryHards] Screenshot failed: %s" % err)

func _build_environment() -> void:
	add_child(GraphicsAAA.make_world_environment())

func _extra_library() -> AnimationLibrary:
	var lib := SharedAnimLibraries.shared_library("extra")
	if lib == null:
		push_warning("[TryHards] No shared UAL animation library yet (build_shared_anim_libraries tool has not run) — rig clips only.")
	return lib

func _weapon_library() -> AnimationLibrary:
	# Cinevva-skeleton weapon clips cannot play on UAL; the retargeted
	# rifle library is loaded by CharacterAnimation itself (Step 2).
	return null

func _build_player() -> PlayerMovement:
	var player := PlayerMovement.new()
	player.name = "Player"
	# Layer 2 = character capsules (bots too): shots resolve on
	# §6 hitboxes (layer 6), never the movement capsule — on
	# layer 1 the capsule ate bot shots in front of the hitboxes
	# and did no damage (Step 5 find). Mask 1 = collide world.
	player.collision_layer = 2
	player.collision_mask = 1
	add_child(player)

	var shape := CollisionShape3D.new()
	shape.name = "CollisionShape3D"
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.4
	capsule.height = 1.8
	shape.shape = capsule
	shape.position = Vector3(0.0, 0.9, 0.0)
	player.add_child(shape)

	# View rig (yaw/pitch) + FPS camera.
	var view_rig := Node3D.new()
	view_rig.name = "ViewRig"
	player.add_child(view_rig)
	var camera := Camera3D.new()
	camera.name = "Camera3D"
	camera.fov = GameConfig.DEFAULT_FOV
	camera.near = 0.05
	camera.far = 170.0 # map diagonal ~65 m + skyline; 500 only widened depth range
	camera.current = true
	view_rig.add_child(camera)
	player.view_rig = view_rig
	player.smooth_look = true # buttery render-rate camera (Patrick 2026-12-17)

	# Body rig + animation driver.
	var anim := CharacterAnimation.new()
	anim.name = "CharacterAnimation"
	player.add_child(anim)
	var rig_scene: PackedScene = load(RIG_PATH)
	if rig_scene == null:
		push_error("[TryHards] Main: could not load rig: %s" % RIG_PATH)
	else:
		anim.setup(rig_scene, _extra_library(), _weapon_library())
		# UAL rigs face +Z (toes point +Z, verified 2026-12-06); the body
		# faces -Z, so turn the mesh.
		var rig: Node = anim.get_child(0)
		if rig is Node3D:
			(rig as Node3D).rotation.y = PI
	player.character_anim = anim

	# Combat (created BEFORE the viewmodel: the viewmodel's setup
	# connects to combat's fired/weapon_changed signals and reads
	# movement for bob/sway/FOV kick — both must exist at setup time.
	# The old order built the viewmodel first, so setup got null
	# combat AND null movement and every one of those systems was
	# silently dead: no gun recoil/flash on fire, no gun swap visuals,
	# no viewmodel bob, no FOV kick, no sway.
	var combat := PlayerCombat.new()
	combat.name = "PlayerCombat"
	player.add_child(combat)
	combat.movement = player
	combat.character_anim = anim
	combat.fps_camera = camera
	# §6 own WorldModel: modular slots + hitboxes, shadow-only for
	# the owner (you see your shadow, not your body — replaces the
	# old visible=false body hiding), legs on the own-legs layer
	# for slide/mantle/prone. Camera culls nothing extra: it is the
	# only camera; a future kill-cam must cull the own-legs layer.
	var world_model := WorldModel.new()
	world_model.name = "WorldModel"
	player.add_child(world_model)
	world_model.setup(anim, player, combat, true)
	player.world_model = world_model
	combat.world_model = world_model
	AudioManager.listener_node = camera

	# Viewmodel (first-person gun) under the camera.
	_viewmodel = _build_viewmodel(camera, combat, player)
	if _viewmodel != null:
		player.viewmodel = _viewmodel
	if _viewmodel != null:
		combat.viewmodel = _viewmodel
	if _viewmodel != null and _viewmodel.get("muzzle") != null:
		combat.muzzle = _viewmodel.get("muzzle") as Node3D
	else:
		var muzzle := Node3D.new()
		muzzle.name = "Muzzle"
		muzzle.position = Vector3(0.0, -0.05, -0.6)
		camera.add_child(muzzle)
		combat.muzzle = muzzle

	# Fixed start spawn for menu backdrop, demo and PLAY alike:
	# ArenaNeon east-base centre, facing west down the centre lane (see
	# PLAYER_SPAWN). Fixed, not random, so the menu backdrop and the
	# demo screenshot are deterministic. (The old fixed spawn
	# (0,1.2,27) belonged to the retired ArenaPvP map and sat outside
	# the neon slab — see PLAYER_SPAWN.)
	_place_player_at_spawn(player)
	return player

## Place the player at the fixed start spawn, facing the arena
## centre, velocity zeroed. The yaw goes on the view rig (the look
## input owns it from there), matching _on_local_respawned.
func _place_player_at_spawn(player: PlayerMovement) -> void:
	player.global_position = _map_def.get("player_spawn", PLAYER_SPAWN)
	player.rotation = Vector3.ZERO
	player.velocity = Vector3.ZERO
	if player.view_rig != null:
		player.view_rig.rotation = Vector3(0.0,
			float(_map_def.get("player_yaw", PLAYER_SPAWN_YAW)), 0.0)

func _build_viewmodel(camera: Camera3D, combat: PlayerCombat, movement: PlayerMovement) -> Node:
	# The real viewmodel (COBRA/Jeh3no/BoomerShooter) if it exists; a
	# procedural placeholder gun if it does not, so the prototype always
	# has a gun + muzzle.
	if ResourceLoader.exists(VIEWMODEL_SCRIPT_PATH):
		var script: Script = load(VIEWMODEL_SCRIPT_PATH)
		var vm: Node = script.new()
		vm.name = "Viewmodel"
		camera.add_child(vm)
		var feel: Resource = null
		if ResourceLoader.exists(FEEL_PATH):
			feel = load(FEEL_PATH)
		if vm.has_method("setup"):
			vm.setup(combat, movement, feel, camera)
		return vm
	return _build_fallback_viewmodel(camera)

func _build_fallback_viewmodel(camera: Camera3D) -> Node:
	# Procedural gun from boxes (NO copied art): receiver, barrel, grip,
	# magazine, sight. Replaced by the real viewmodel when it lands.
	var vm := Node3D.new()
	vm.name = "ViewmodelFallback"
	vm.position = Vector3(0.25, -0.22, -0.5)
	camera.add_child(vm)
	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color(0.12, 0.12, 0.13)
	dark.roughness = 0.6
	var metal := StandardMaterial3D.new()
	metal.albedo_color = Color(0.25, 0.25, 0.27)
	metal.roughness = 0.35
	metal.metallic = 0.8
	_add_gun_box(vm, "Receiver", Vector3(0, 0, 0), Vector3(0.07, 0.09, 0.45), dark)
	_add_gun_box(vm, "Barrel", Vector3(0, 0.01, -0.32), Vector3(0.04, 0.04, 0.22), metal)
	_add_gun_box(vm, "Grip", Vector3(0, -0.08, 0.12), Vector3(0.06, 0.12, 0.07), dark)
	_add_gun_box(vm, "Magazine", Vector3(0, -0.1, -0.05), Vector3(0.05, 0.14, 0.08), dark)
	_add_gun_box(vm, "Sight", Vector3(0, 0.06, -0.1), Vector3(0.03, 0.04, 0.1), metal)
	var muzzle := Node3D.new()
	muzzle.name = "Muzzle"
	muzzle.position = Vector3(0, 0.01, -0.45)
	vm.add_child(muzzle)
	vm.set("muzzle", muzzle)
	return vm

func _add_gun_box(parent: Node3D, node_name: String, pos: Vector3, size: Vector3, mat: Material) -> void:
	var mesh := MeshInstance3D.new()
	mesh.name = node_name
	var box := BoxMesh.new()
	box.size = size
	mesh.mesh = box
	mesh.material_override = mat
	mesh.position = pos
	parent.add_child(mesh)

func _set_owner_recursive(node: Node, owner_root: Node) -> void:
	# BUILD 13 — rig-duplication fix: only nodes created in code have
	# owner == null and need owner_root to pack. Nodes that belong to
	# the instantiated rig sub-scene already have an owner (the rig
	# root); overwriting it to the bot made pack() inline a SECOND
	# copy of the whole rig alongside the instance reference, so the
	# spawned bot had two Armatures / two AnimationPlayers, the tree
	# drove the orphan set, the visible body stayed in the bind pose,
	# and every bot leaked 7 nodes on free. Leave owned nodes alone.
	for child in node.get_children():
		if child.owner == null:
			child.owner = owner_root
		_set_owner_recursive(child, owner_root)

func _build_bot_template() -> PackedScene:
	# The bot prefab: BotController + capsule + body rig + animation.
	# Packed once here; the spawner instantiates it one per frame.
	var bot := BotController.new()
	bot.name = "Bot"
	bot.collision_layer = 2
	bot.collision_mask = 1
	var shape := CollisionShape3D.new()
	shape.name = "CollisionShape3D"
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.4
	capsule.height = 1.8
	# Per-instance copy: _update_pose_height mutates height/radius
	# every tick, and a packed subresource is SHARED across every
	# instantiated bot — one prone bot shrank every bot's capsule
	# (audit B, probed 2026-12-24). Local-to-scene duplicates it.
	capsule.resource_local_to_scene = true
	shape.shape = capsule
	shape.position = Vector3(0.0, 0.9, 0.0)
	bot.add_child(shape)
	var anim := CharacterAnimation.new()
	anim.name = "CharacterAnimation"
	bot.add_child(anim)
	var rig_scene: PackedScene = load(RIG_PATH)
	if rig_scene != null:
		anim.setup(rig_scene, _extra_library(), _weapon_library())
		var rig: Node = anim.get_child(0)
		if rig is Node3D:
			(rig as Node3D).rotation.y = PI
	bot.character_anim = anim
	# PackedScene.pack() only keeps nodes whose owner is the packed root.
	# Nodes built in code have owner == null, so without this the packed
	# bot comes out as a bare root (probe proved it: no shape, no
	# animation, no rig — the bots moved but were invisible). Set the
	# owner on the whole subtree first.
	_set_owner_recursive(bot, bot)
	var packed := PackedScene.new()
	var err: Error = packed.pack(bot)
	if err != OK:
		push_error("[TryHards] Main: could not pack bot template: %s" % err)
		return null
	# The bot was never added to the tree, so queue_free() (which needs
	# the tree's deletion queue) never frees it — it leaked one Bot +
	# rig per Main instantiation and GUT reported it as orphans.
	# free() is immediate and correct for an out-of-tree node; the
	# packed scene already holds its own serialised copy.
	bot.free()
	return packed


## Server-validated equipment effect on the local player
## (Phase 6): flash whiteout+muffle or stun slow, duration
## computed by the host from the validated detonation.
func _on_equipment_effect(kind: int, pos: Vector3, duration: float) -> void:
	if _combat == null:
		return
	if kind == Grenade.Kind.FLASH:
		_combat.apply_flash(duration)
		if _effects != null:
			_effects.flash_burst(pos)
		AudioManager.play_equipment_detonation(kind, pos)
	elif kind == Grenade.Kind.STUN:
		_combat.apply_stun(duration)
		AudioManager.play_equipment_detonation(kind, pos)

## Another peer's smoke (Phase 6): register the LOS volume and
## spawn the cloud visual locally.
func _on_smoke_cloud(pos: Vector3) -> void:
	EffectsManager.register_smoke_volume(pos, Grenade.SMOKE_RADIUS_M, Grenade.SMOKE_SECS)
	if _effects != null:
		_effects.smoke_cloud(pos)
	AudioManager.play_equipment_detonation(Grenade.Kind.SMOKE, pos)
