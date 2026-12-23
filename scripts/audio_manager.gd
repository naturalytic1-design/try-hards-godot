## TryHardsAudioManager — Sound stream (BUILD 8, PvP rebuild).
## Owns every sound in the game. No other stream edits this file.
##
## SETUP (rebuild lead, one step): add as an autoload named `AudioManager`
## in project.godot ([autoload] AudioManager="*res://scripts/audio_manager.gd").
## The class is TryHardsAudioManager so the name never collides with the
## autoload; call sites below use the autoload name `AudioManager`.
##
## INTEGRATION — one line per call site (the lead wires these in; this file
## only exposes the functions). Full table + per-file sources/licences:
## audio/README.md. SOURCES.md has the licence record.
##   Gunshot:      scripts/player_combat.gd, try_fire(), after fired.emit()
##                   -> AudioManager.play_shot()
##   Hitmarker:    scripts/player_combat.gd, _fire_hitscan(), after the
##                   hit_confirmed.emit(...) line (damageable hit only;
##                   dummy hits go through _register_dummy_hit, which also
##                   emits hit_confirmed — wire both or connect once to the
##                   signal) -> AudioManager.play_hit(killed)
##   Reload:       scripts/player_combat.gd, start_reload(), first line
##                   -> AudioManager.play_reload()
##   Footsteps:    ONE footfall notify (PlayerMovement stride, shared
##                   by local + bots) raycasts down at the landing foot
##                   (FootstepSurface.detect) and emits stepped_detail
##                   (kind, surface, left_foot) for every surface:
##                   local -> play_footstep_local(kind, surface, left)
##                   bot   -> play_footstep_kind(pos, kind, surface, left)
##                   Sample + pitch + particle look come from
##                   FootstepSurface.profile(surface) — no per-surface
##                   notifies or call-site branches.
##   UI click:     scripts/menu_controller.gd + scripts/touch_ui.gd, in
##                   each button's pressed handler (play/host/join/settings
##                   in menu; pause/reload/swap/knife in touch UI)
##                   -> AudioManager.play_ui_click()
##   Match start:  scripts/match_controller.gd, start_match(), after
##                   match_started.emit() -> AudioManager.play_match_start()
##   Match end:    scripts/match_controller.gd, _end_match(), after
##                   match_ended.emit(...) -> AudioManager.play_match_end()
##   Ambient:      scripts/main.gd, _ready(), after the arena is built
##                   -> AudioManager.start_ambient()
##                   scripts/match_controller.gd, quit_to_home()
##                   -> AudioManager.stop_ambient()
##   Volume/mute:  UI stream owns the settings screen; it already drives
##                   the Master bus through TryHardsSettings.apply_volume().
##                   set_master_volume(v) / set_muted(b) below do the same
##                   bus writes, so the panel can call either one.
##
## SILENCE RULE: no audio ever plays on the dev machine. Every play_*
## function returns immediately when running in the editor, headless, or
## on a dedicated server (see is_audio_disabled). Loading the .ogg
## resources is silent and is NOT skipped, so GUT tests can verify every
## sound loads even in headless runs.
##
## BUDGET (low-end 2019 phone): 9 OGGs, ~185 KB total, mono 22050 Hz.
## Max simultaneous voices: 4 shots + 4 footsteps + 8 hit-feedback
## (pool nodes; at 800 rpm at most ~5 overlap) + 1 each of reload /
## click / stinger / ambient, and in practice far fewer.
class_name TryHardsAudioManager
extends Node

const SHOT_PATH := "res://audio/shot.ogg"
const FOOTSTEP_A_PATH := "res://audio/footstep_a.ogg"
const FOOTSTEP_B_PATH := "res://audio/footstep_b.ogg"
const RELOAD_PATH := "res://audio/reload.ogg"
const HIT_PATH := "res://audio/hit.ogg"
const UI_CLICK_PATH := "res://audio/ui_click.ogg"
const MATCH_START_PATH := "res://audio/match_start.ogg"
const MATCH_END_PATH := "res://audio/match_end.ogg"
const AMBIENT_PATH := "res://audio/ambient.ogg"
## Patrick 2026-12-17: specific sound per gun/action. Real CC0 firearm
## recordings (Free Firearm Sound Library) + Kenney CC0 foley/interface.
## Sources/credits: audio/README.md + SOURCES.md.
const GUN_IDS: Array[String] = ["ak47", "mp5", "glock", "colt1911",
	"pump_shotgun", "mag_shotgun", "semi_shotgun", "sniper",
	"marksman", "lmg", "smg_bullpup"]
## Mega class guns share class audio (unique pitch is
## GunData.fire_pitch; fire streams ride the .tres): AR bases /
## snipers / marksman / GPMG -> ak47, SMGs -> mp5, service
## pistol -> glock. No per-gun audio files until recorded.
const GUN_STREAM_ALIAS := {
	"mega_ar": "ak47", "short_carbine": "ak47",
	"service_pistol": "glock",
	"chassis_sniper": "sniper", "wood_sniper": "sniper",
	"battle_marksman": "marksman", "gpmg": "lmg",
	"bullpup_smg": "smg_bullpup", "classic_smg": "mp5",
	"folding_smg": "mp5",
}
const ACTION_PATHS := {
	"slide": "res://audio/slide.ogg",
	"land_soft": "res://audio/land_soft.ogg",
	"land_hard": "res://audio/land_hard.ogg",
	"dive_land": "res://audio/dive_land.ogg",
	"mantle": "res://audio/mantle.ogg",
	"hit_body": "res://audio/hit_body.ogg",
	"hit_body_a": "res://audio/hit_body_a.ogg",
	"hit_body_b": "res://audio/hit_body_b.ogg",
	"hit_head": "res://audio/hit_head.ogg",
	"hit_head_a": "res://audio/hit_head_a.ogg",
	"hit_head_b": "res://audio/hit_head_b.ogg",
	"hit_armour_a": "res://audio/hit_armour_a.ogg",
	"hit_armour_b": "res://audio/hit_armour_b.ogg",
	"hit_tick": "res://audio/hit.ogg",
	"kill_confirm": "res://audio/kill_confirm.ogg",
	"damage_taken": "res://audio/damage_taken.ogg",
	"casing": "res://audio/casing.ogg",
	"pump_rack": "res://audio/pump_rack.ogg",
	"shell_insert": "res://audio/shell_insert.ogg",
	"dry_fire": "res://audio/dry_fire.ogg",
	"ui_select": "res://audio/ui_select.ogg",
	"ui_back": "res://audio/ui_back.ogg",
	"ui_confirm": "res://audio/ui_confirm.ogg",
	"ui_click": "res://audio/ui_click.ogg",
	"ui_hover": "res://audio/ui_hover.ogg",
	"ui_open": "res://audio/ui_open.ogg",
	"ui_close": "res://audio/ui_close.ogg",
	"ui_toggle": "res://audio/ui_toggle.ogg",
	"ui_deploy": "res://audio/ui_deploy.ogg",
	"ui_error": "res://audio/ui_error.ogg",
	"medal_stinger": "res://audio/medal_stinger.ogg",
	"medal_stinger_2": "res://audio/medal_stinger_2.ogg",
	"medal_stinger_3": "res://audio/medal_stinger_3.ogg",
	"medal_rare_stinger": "res://audio/medal_rare_stinger.ogg",
	"killfeed_tick": "res://audio/killfeed_tick.ogg",
	"score_tick": "res://audio/score_tick.ogg",
	"xp_tick": "res://audio/xp_tick.ogg",
	"unlock_stinger": "res://audio/unlock_stinger.ogg",
	"level_up": "res://audio/level_up.ogg",
	"objective_capture_tick": "res://audio/objective_capture_tick.ogg",
	"objective_capture_complete": "res://audio/objective_capture_complete.ogg",
	"streak_ready": "res://audio/streak_ready.ogg",
	"streak_callin": "res://audio/streak_callin.ogg",
	"uav_callin": "res://audio/uav_callin.ogg",
	"announcer_squelch": "res://audio/announcer_squelch.ogg",
	"hurt_feedback": "res://audio/hurt_feedback.ogg",
	"death_feedback": "res://audio/death_feedback.ogg",
	"revive_prompt": "res://audio/revive_prompt.ogg",
	"revive_complete": "res://audio/revive_complete.ogg",
	"revive_loop": "res://audio/revive_loop.ogg",
	"armour_plate_insert": "res://audio/armour_plate_insert.ogg",
	"armour_plate_break": "res://audio/armour_plate_break.ogg",
	"pickup_gun": "res://audio/pickup_gun.ogg",
	"pickup_ammo": "res://audio/pickup_ammo.ogg",
	"pickup_armour": "res://audio/pickup_armour.ogg",
	"pickup_equipment": "res://audio/pickup_equipment.ogg",
	"ads_in": "res://audio/ads_in.ogg",
	"ads_out": "res://audio/ads_out.ogg",
	"weapon_equip": "res://audio/weapon_equip.ogg",
	"weapon_swap": "res://audio/weapon_swap.ogg",
	"weapon_holster": "res://audio/weapon_holster.ogg",
	"inspect_mech": "res://audio/inspect_mech.ogg",
	"fire_mode_switch": "res://audio/fire_mode_switch.ogg",
	"bolt_cycle": "res://audio/bolt_cycle.ogg",
	"melee_swing": "res://audio/melee_swing.ogg",
	"melee_hit": "res://audio/melee_hit.ogg",
	"grenade_pin": "res://audio/grenade_pin.ogg",
	"grenade_throw": "res://audio/grenade_throw.ogg",
	"grenade_bounce": "res://audio/grenade_bounce.ogg",
	"explosion_frag": "res://audio/explosion_frag.ogg",
	"flash_pop": "res://audio/flash_pop.ogg",
	"smoke_hiss": "res://audio/smoke_hiss.ogg",
	"stun_thump": "res://audio/stun_thump.ogg",
	"heartbeat": "res://audio/heartbeat.ogg",
	"near_miss_crack": "res://audio/near_miss_crack.ogg",
	"suppressed_shot": "res://audio/suppressed_shot.ogg",
	"breath_hurt": "res://audio/breath_hurt.ogg",
	"death": "res://audio/death.ogg",
	"death_body_fall": "res://audio/death_body_fall.ogg",
	"hurt_gear_a": "res://audio/hurt_gear_a.ogg",
	"hurt_gear_b": "res://audio/hurt_gear_b.ogg",
	"landing_gear_rattle": "res://audio/landing_gear_rattle.ogg",
	"casing_a": "res://audio/casing_a.ogg",
	"casing_b": "res://audio/casing_b.ogg",
}
## Surfaces with their own step samples (step_<surface>_{a,b}.ogg).
## Concrete/grass/wood/carpet are Kenney CC0 recordings; metal/
## dirt/sand are original procedural synthesis (tools/
## gen_footstep_synth.py, licence in audio/README.md) so every
## canonical FootstepSurface surface has its own material read
## instead of pitch-shifted concrete (CODM parity, Dec 21 audit).
const SURFACES: Array[String] = ["concrete", "grass", "wood", "carpet",
	"metal", "dirt", "sand", "gravel"]
## Bullet impact by struck material (Patrick 2026-12-17). Original
## layered synthesis (crack + material resonance/debris), 2 variants
## each; ricochet is a descending metallic chirp on grazing hits.
const IMPACT_SURFACES: Array[String] = ["metal", "concrete", "wood", "dirt", "glass"]
const IMPACT_POOL_SIZE := 10
const SPEED_OF_SOUND_MPS := 343.0

## Every sound the manager expects to exist. Tests iterate this list.
const ALL_PATHS: Array[String] = [
	SHOT_PATH, FOOTSTEP_A_PATH, FOOTSTEP_B_PATH, RELOAD_PATH, HIT_PATH,
	UI_CLICK_PATH, MATCH_START_PATH, MATCH_END_PATH, AMBIENT_PATH,
]

const SHOT_POOL_SIZE := 4
const FOOTSTEP_POOL_SIZE := 4
## Beyond this distance a footstep is inaudible (3D attenuation).
const FOOTSTEP_MAX_DISTANCE := 30.0

## ENGINE-SPEC §6 audio visibility: how far each world sound carries
## (metres). Footstep radii are the spec's; gunshot/reload/mantle
## radii are own tuning (spec names the rule, not the numbers):
## unsuppressed fire carries across the arena and beyond, a
## suppressor (gunsmith muzzle attachment) cuts it to a third.
const SOUND_RADII := {
	"footstep_walk": 20.0,
	"footstep_sprint": 35.0,
	"footstep_crouch": 8.0,
	"footstep_slide": 25.0,
	"gunshot": 120.0,
	"gunshot_suppressed": 40.0,
	"reload": 15.0,
	"mantle": 12.0,
	"slide": 25.0,
	"land_soft": 10.0,
	"land_hard": 18.0,
	"dive_land": 18.0,
	"impact": 55.0,
	"ricochet": 70.0,
	"death_body_fall": 22.0, # body hitting ground: nearby only
}
## Low-pass behind walls (§6): occluded sources play through this
## cutoff instead of full bandwidth.
const OCCLUDED_CUTOFF_HZ := 800.0
const CLEAR_CUTOFF_HZ := 20500.0
const WORLD_POOL_SIZE := 8
## Graded occlusion: cutoff + volume trim by walls between listener
## and source (index = wall count, capped at 3). One container wall
## muffles; two-plus reads as "another room", still localisable.
const OCCLUSION_CUTOFFS_HZ: Array[float] = [20500.0, 800.0, 500.0, 320.0]
const OCCLUSION_TRIM_DB: Array[float] = [0.0, -3.0, -6.0, -9.0]
const OCCLUSION_MAX_WALLS := 3

## Ducking (sidechain): gunfire/explosions push Music down hard and
## Footsteps down a little (masking); the gunfire envelope never
## ducks Voice/SFX — UI and the shot itself stay intelligible,
## enemy steps stay readable (boost slider still wins: -5 dB duck
## vs +12 dB max boost). A second, brief envelope runs the other
## way for hit feedback: a confirmed hit dips SFX (gunfire) so the
## tick sits above the shot that caused it, while the tick itself
## plays on Voice and is never ducked by either envelope.
## Implemented as an AudioEffectAmplify gain stage on each ducked
## bus, NOT bus volume_db, so it composes with the settings sliders
## instead of fighting TryHardsSettings.apply_volume().
const DUCK_DEPTH_DB := {"Music": -12.0, "Footsteps": -5.0}
const DUCK_ATTACK_PER_S := 25.0 # ~40 ms to full duck on a shot
const DUCK_RELEASE_PER_S := 1.25 # ~0.8 s back to unity after hold

## Hit feedback (Patrick 2026-12-22): wet flesh 'possh' leads —
## low-mid thud + wet splat, NOT a tick click (correction: the
## click layer is buried/downplayed to a soft possh tap at
## -18 dB). Distinct CC0 composites + original possh layer for
## flesh/body, head crack and armour plate, two takes each
## alternating so a spray never machine-guns one sample; cracked
## plate break layers over the armour hit that empties the plate.
## Dedicated pool: possh tap + impact (+ kill/break) is 2-4 voices per
## hit, longest ~0.36 s; 16 voices cover 800 rpm overlap.
const HIT_POOL_SIZE := 16
const HIT_BODY_PITCH := 1.0
const HIT_HEAD_PITCH := 1.0
const HIT_ARMOUR_PITCH := 1.0
const HIT_KILL_PITCH := 1.0
const HIT_BODY_VOLUME_DB := -4.0 # wet possh foreground
const HIT_HEAD_VOLUME_DB := -3.0
const HIT_ARMOUR_VOLUME_DB := -2.5 # crack RMS sits ~5 dB under flesh; levelled up (WZ remix)
const HIT_TICK_VOLUME_DB := -18.0 # possh tap only, downplayed: wet flesh leads, NO tick click (Patrick)
const HIT_KILL_VOLUME_DB := -5.0
const HIT_BREAK_VOLUME_DB := -3.0
## Hit sidechain: SFX (gunfire) dips briefly under the tick.
## Faster attack/release than the music duck — the dip must land
## with the tick and be gone before the next shot reads weak.
const HIT_DUCK_DEPTH_DB := -3.5
const HIT_DUCK_HOLD_S := 0.09
const HIT_DUCK_ATTACK_PER_S := 60.0 # ~17 ms to full dip
const HIT_DUCK_RELEASE_PER_S := 4.0 # ~0.25 s back to unity

## Announcer (Dec 21 CODM audit: there was none — only a horn and
## a crowd cheer). No spoken lines exist and none are faked: each
## event is a distinct radio-squelch + tonal motif, original
## synthesis, on the Voice bus, so the ear learns the call the
## way it learns the head ding. Priority queue: a higher call
## preempts, an equal/lower call while one is sounding is
## dropped (CODM never talks over itself). While a call sounds,
## Music ducks -10 dB and SFX -4 dB under it (own gain stages,
## composing with the gunfire/hit ducks and the sliders).
const ANNOUNCER_DUCK_DB := {"Music": -10.0, "SFX": -4.0}
const ANNOUNCER_EVENTS := {
	"countdown_tick": {"priority": 1, "notes": [880.0], "note_s": 0.09},
	"countdown_final": {"priority": 3, "notes": [1318.5], "note_s": 0.22},
	"first_blood": {"priority": 4, "notes": [659.3, 987.8], "note_s": 0.13},
	"double_kill": {"priority": 5, "notes": [783.99, 1174.7], "note_s": 0.12},
	"triple_kill": {"priority": 6, "notes": [783.99, 1046.5, 1568.0], "note_s": 0.11},
	"quad_kill": {"priority": 7, "notes": [783.99, 1046.5, 1318.5, 1760.0], "note_s": 0.10},
	"rampage": {"priority": 6, "notes": [523.25, 783.99, 1046.5], "note_s": 0.14},
	"unstoppable": {"priority": 7, "notes": [523.25, 659.3, 783.99, 1046.5], "note_s": 0.13},
	"victory": {"priority": 9, "notes": [523.25, 659.3, 783.99, 1046.5], "note_s": 0.18},
	"defeat": {"priority": 9, "notes": [392.0, 329.63, 261.63], "note_s": 0.20},
	"kill_confirmed": {"priority": 3, "notes": [987.8, 1318.5], "note_s": 0.09},
	"tag_denied": {"priority": 2, "notes": [659.3, 523.25], "note_s": 0.09},
	"level_up": {"priority": 5, "notes": [659.3, 880.0, 1174.7], "note_s": 0.10},
	"demoted": {"priority": 5, "notes": [587.3, 440.0, 329.63], "note_s": 0.12},
}
const MULTI_KILL_WINDOW_S := 4.0 # chain window, CODM-style
const ANNOUNCER_ATTACK_PER_S := 20.0
const ANNOUNCER_RELEASE_PER_S := 2.0

## A world sound happened (Step 5 bot hearing + netcode consume this;
## radius is the §6 audibility range from `pos`).
signal sound_emitted(kind: String, pos: Vector3, radius_m: float)

## The local listener (main camera), set by main.gd. Occlusion and
## audibility are measured from here.
var listener_node: Node3D = null
var _world_players: Array[AudioStreamPlayer3D] = []
var _world_next := 0
## Last world event played (tests/diagnostics): kind, radius,
## occluded, cutoff_hz, audible.
var last_world_event: Dictionary = {}
## Last footstep resolved (tests/diagnostics, recorded even headless
## where playback is silent): kind, surface, sample, left_foot, pitch.
var last_footstep: Dictionary = {}
var _step_variant := 0

var _audio_disabled: bool = false
var _master_volume := 1.0
var _muted := false

var _shot_stream: AudioStream
var _footstep_streams: Array[AudioStream] = []
var _reload_stream: AudioStream
var _hit_stream: AudioStream
var _ui_click_stream: AudioStream
var _match_start_stream: AudioStream
var _match_end_stream: AudioStream
var _ambient_stream: AudioStream

var _shot_players: Array[AudioStreamPlayer] = []
var _shot_next := 0
var _footstep_players: Array[AudioStreamPlayer3D] = []
var _footstep_next := 0
var _reload_player: AudioStreamPlayer
var _hit_player: AudioStreamPlayer
var _ui_click_player: AudioStreamPlayer
var _match_start_player: AudioStreamPlayer
var _match_end_player: AudioStreamPlayer
var _ambient_player: AudioStreamPlayer
var _local_step_player: AudioStreamPlayer
var _action_streams: Dictionary = {} # kind -> AudioStream
var _gun_streams: Dictionary = {} # "fire_ak47"/"fire_ak47_far"/"reload_ak47"
var _surface_streams: Dictionary = {} # surface -> [a, b]
var _action_players: Array[AudioStreamPlayer] = []
var _action_next := 0
var _damage_player3d: AudioStreamPlayer3D
var _impact_streams: Dictionary = {} # surface -> [a, b]
var _ricochet_streams: Array[AudioStream] = []
var _impact_players: Array[AudioStreamPlayer3D] = []
var _impact_next := 0
var last_impact: Dictionary = {} # tests/diagnostics
var last_action: String = "" # tests/diagnostics
var near_miss_crack_count := 0 # tests/diagnostics (Phase 5)
var _duck_amount := 0.0 # current envelope 0..1
var _duck_target := 0.0
var _duck_hold_left := 0.0
var _duck_effects: Dictionary = {} # bus name -> AudioEffectAmplify
var _hit_players: Array[AudioStreamPlayer] = []
var _hit_next := 0
var _hit_duck_amount := 0.0 # hit sidechain envelope 0..1 (SFX)
var _hit_duck_target := 0.0
var _hit_duck_hold_left := 0.0
var _hit_duck_effect: AudioEffectAmplify = null # gain stage on SFX
var _muffle_amount := 0.0 # Phase 6 flash muffle 0..1
var _muffle_filter: AudioEffectLowPassFilter = null
var cook_tick_count := 0 # tests/diagnostics (Phase 6)
var _cook_tick_stream: AudioStreamWAV = null
var _equip_streams: Dictionary = {} # kind -> synth stream
var _crack_stream: AudioStreamWAV = null
var _crack_last_msec := -100000
var last_hit_variant: String = ""
## Last hit-feedback voice(s) resolved (tests/diagnostics, recorded
## even headless where playback is silent): variant, kind, pitch,
## volume_db, bus, voices, player_indices, duck depth/hold.
var last_hit_feedback: Dictionary = {}
var hit_feedback_count := 0 # tests/diagnostics
var _announcer_player: AudioStreamPlayer
var _announcer_streams: Dictionary = {} # event -> synth stream
var _announcer_busy_until_msec := 0
var _announcer_current_priority := 0
var last_announcer: Dictionary = {} # event/accepted/priority (tests)
var announcer_count := 0 # tests/diagnostics
var _ann_duck_amount := 0.0
var _ann_duck_target := 0.0
var _ann_duck_hold_left := 0.0
var _ann_duck_effects: Dictionary = {} # bus -> named Amplify stage
var _kill_chain := 0
var _kill_chain_last_s := -100.0
var _kill_streak := 0
var _match_first_kill_pending := true
var _countdown_last_second := -1
var _ui_players: Array[AudioStreamPlayer] = []
var _ui_next := 0
var _ui_error_stream: AudioStreamWAV = null
var last_ui: String = "" # tests/diagnostics
var _suppressed_stream: AudioStreamWAV = null
var _world_voice_kind: Array[String] = []
var _world_voice_dist: Array[float] = []


# Audio split (Patrick 2026-12-20 Phase 8): Music (ambient loop),
# SFX (gameplay), Voice (UI + announcer stingers + hit feedback —
# the never-ducked bus, so a hit tick stays above gunfire; no
# spoken lines exist yet), Footsteps (enemy steps, sends to SFX;
# its bus gain is the footstep-boost slider).
const BUS_MUSIC := "Music"
const BUS_SFX := "SFX"
const BUS_VOICE := "Voice"
const BUS_FOOTSTEPS := "Footsteps"
## Acoustic reverb (Patrick 2026-12-22 feel gaps): ONE shared
## interior reverb bus in the SFX chain (Footsteps sends into
## SFX, so steps reverberate too; Voice/Music stay dry so hit
## ticks and music never wash out). Wet is driven by where the
## LISTENER stands (Area3D zone volumes registered by the arena),
## NOT by source position and NOT by the occlusion low-pass —
## occlusion is loudness through walls, reverb is the character
## of the space you are standing in. Exterior = near-zero wet.
const BUS_REVERB := "ReverbInterior"
const REVERB_WET_EXTERIOR := 0.02
const REVERB_WET_INTERIOR := 0.34
const REVERB_BLEND_PER_S := 1.6 # ~0.6 s wet crossfade at a doorway
## Adaptive combat music (same task): rolling combat heat 0..1
## crossfades three synced pre-authored loops (original synth,
## same Am-F-C-G progression so layers never clash). Heat eases
## in over ~2-3 s of engagement, decays over ~5-8 s after.
const MUSIC_HEAT_ATTACK_PER_S := 0.45
const MUSIC_HEAT_DECAY_PER_S := 0.16
const MUSIC_BASE_DB := -20.0
const MUSIC_LOOP_S := 8.0
var footstep_boost := 0.0 # 0..1 mirror of the settings slider
var _reverb_fx: AudioEffectReverb = null
var _reverb_wet := REVERB_WET_EXTERIOR
var _reverb_zones: Array[Dictionary] = [] # {area, centre, half}
var reverb_interior := false # tests/diagnostics: listener in a zone
var _music_players: Array[AudioStreamPlayer] = []
var _music_streams: Array[AudioStreamWAV] = []
var _music_running := false
var combat_heat := 0.0 # 0 calm .. 1 intense (tests/diagnostics)
## Change-only audio writes (perf-cpu-dec23): _process runs for
## the whole match (reverb zones + music), and _apply_duck /
## advance_feel rewrote every bus gain, reverb wet and music
## layer volume every frame even at steady state.
var _last_duck_amount := -1.0
var _last_hit_duck_amount := -1.0
var _last_ann_duck_amount := -1.0
var _last_reverb_wet := -1.0
var _last_music_heat := -1.0
static var perf_duck_applies := 0 # probe: _apply_duck write rounds
var _heat_target := 0.0
var _proximity_timer := 0.0
var nearest_enemy_m := 999.0 # tests/diagnostics

## Create the split buses if missing (idempotent; settings calls
## this before writing volumes, _ready before building players).
static func ensure_buses() -> void:
	for pair in [[BUS_MUSIC, "Master"], [BUS_REVERB, "Master"],
			[BUS_SFX, BUS_REVERB],
			[BUS_VOICE, "Master"], [BUS_FOOTSTEPS, BUS_SFX]]:
		if AudioServer.get_bus_index(pair[0]) < 0:
			var idx := AudioServer.bus_count
			AudioServer.add_bus(idx)
			AudioServer.set_bus_name(idx, pair[0])
			AudioServer.set_bus_send(idx, pair[1])
	# Existing SFX bus from an older layout still sends to Master:
	# re-route through the shared reverb bus (wet ~0 outdoors).
	var sfx := AudioServer.get_bus_index(BUS_SFX)
	if sfx >= 0 and AudioServer.get_bus_send(sfx) != BUS_REVERB:
		AudioServer.set_bus_send(sfx, BUS_REVERB)

## Footstep boost: bus gain (+12 dB max) + longer audible range
## for enemy steps. Own steps stay put (they are not intel).
func set_footstep_boost(value: float) -> void:
	footstep_boost = clampf(value, 0.0, 1.0)
	ensure_buses()
	var bus := AudioServer.get_bus_index(BUS_FOOTSTEPS)
	if bus >= 0:
		AudioServer.set_bus_volume_db(bus, footstep_boost * 12.0)

## Find-or-create the duck gain stages: Music + Footsteps for the
## gunfire envelope, SFX for the hit-feedback envelope. Idempotent
## across manager instances (tests build several): an existing
## Amplify effect on the bus is adopted, not stacked.
func _ensure_duck_effects() -> void:
	_last_duck_amount = -1.0 # new stages must get the live amount
	_last_hit_duck_amount = -1.0
	ensure_buses()
	for bus_name in DUCK_DEPTH_DB:
		if not _duck_effects.has(bus_name):
			var stage := _ensure_amplify_stage(bus_name)
			if stage != null:
				_duck_effects[bus_name] = stage
	if _hit_duck_effect == null:
		_hit_duck_effect = _ensure_amplify_stage(BUS_SFX)

func _ensure_amplify_stage(bus_name: String) -> AudioEffectAmplify:
	var bus := AudioServer.get_bus_index(bus_name)
	if bus < 0:
		return null
	for i in AudioServer.get_bus_effect_count(bus):
		var fx := AudioServer.get_bus_effect(bus, i)
		if fx is AudioEffectAmplify \
				and fx.resource_name != "announcer_duck":
			return fx
	var stage := AudioEffectAmplify.new()
	stage.volume_db = 0.0
	AudioServer.add_bus_effect(bus, stage)
	return stage

## Announcer duck stages: a SECOND Amplify per ducked bus, named
## so the gunfire/hit stage adoption above never grabs it. Gains
## add in dB, so announcer + gunfire + slider all compose.
func _ensure_announcer_duck_effects() -> void:
	_last_ann_duck_amount = -1.0
	ensure_buses()
	for bus_name in ANNOUNCER_DUCK_DB:
		if _ann_duck_effects.has(bus_name):
			continue
		var bus := AudioServer.get_bus_index(bus_name)
		if bus < 0:
			continue
		var found: AudioEffectAmplify = null
		for i in AudioServer.get_bus_effect_count(bus):
			var fx := AudioServer.get_bus_effect(bus, i)
			if fx is AudioEffectAmplify \
					and fx.resource_name == "announcer_duck":
				found = fx
		if found == null:
			found = AudioEffectAmplify.new()
			found.resource_name = "announcer_duck"
			found.volume_db = 0.0
			AudioServer.add_bus_effect(bus, found)
		_ann_duck_effects[bus_name] = found

static func announcer_duck_depth_db(bus_name: String,
		amount: float) -> float:
	return float(ANNOUNCER_DUCK_DB.get(bus_name, 0.0)) \
		* clampf(amount, 0.0, 1.0)

func trigger_announcer_duck(hold_s: float) -> void:
	_ann_duck_target = 1.0
	_ann_duck_hold_left = maxf(_ann_duck_hold_left, hold_s)
	_ensure_announcer_duck_effects()
	set_process(true)

func announcer_duck_amount() -> float:
	return _ann_duck_amount

## Gunfire-duck depth for a bus at envelope `amount` (pure; tests
## measure). SFX/Voice are 0 here by design — gunfire never ducks
## itself or the UI; SFX only dips under hit feedback (below).
static func duck_depth_db(bus_name: String, amount: float) -> float:
	return float(DUCK_DEPTH_DB.get(bus_name, 0.0)) * clampf(amount, 0.0, 1.0)

## Hit-duck depth on SFX at envelope `amount` (pure; tests measure).
static func hit_duck_depth_db(amount: float) -> float:
	return HIT_DUCK_DEPTH_DB * clampf(amount, 0.0, 1.0)

## Hit-feedback voice profile (pure; tests measure). Zone/armour
## pick the impact recording: head crack wins over armour (no
## helmet plate), armour plate wins over flesh on torso/limbs,
## neck/limbs are flesh pitched a touch brighter. `take` (0/1)
## alternates the two recordings per kind. Bus is Voice: never
## ducked, so tick+thud sit above the SFX dip they trigger.
static func hit_feedback_profile(headshot: bool, killed: bool,
		zone: String = "", armored: bool = false,
		armour_broken: bool = false, take: int = 0) -> Dictionary:
	var kind := "hit_body"
	var pitch := HIT_BODY_PITCH
	var volume := HIT_BODY_VOLUME_DB
	var tick_pitch := 1.0
	if headshot or zone == "head":
		kind = "hit_head"
		pitch = HIT_HEAD_PITCH
		volume = HIT_HEAD_VOLUME_DB
		tick_pitch = 1.35
	elif armored or armour_broken:
		kind = "hit_armour"
		pitch = HIT_ARMOUR_PITCH
		volume = HIT_ARMOUR_VOLUME_DB
		tick_pitch = 0.85
	elif zone == "neck":
		pitch = 1.08
		tick_pitch = 1.15
	elif zone in ["upper_arm", "lower_arm", "hand", "thigh", "calf", "limb"]:
		pitch = 1.05
		volume -= 1.0
	if killed:
		volume -= 2.0
		tick_pitch = maxf(tick_pitch, 1.2)
	return {
		"variant": "kill" if killed else ("armour_break" if armour_broken
			else ("head" if kind == "hit_head"
			else ("armour" if kind == "hit_armour" else "body"))),
		"kind": kind,
		"stream_kind": kind + ("_b" if take % 2 == 1 else "_a"),
		"zone": zone,
		"armored": armored,
		"armour_broken": armour_broken,
		"pitch": pitch,
		"volume_db": volume,
		"tick_pitch": tick_pitch,
		"tick_volume_db": HIT_TICK_VOLUME_DB,
		"kill_pitch": HIT_KILL_PITCH,
		"kill_volume_db": HIT_KILL_VOLUME_DB,
		"break_volume_db": HIT_BREAK_VOLUME_DB,
		"bus": BUS_VOICE,
		"duck_depth_db": HIT_DUCK_DEPTH_DB,
		"duck_hold_s": HIT_DUCK_HOLD_S,
	}

## How hard a world event ducks, by kind + distance (pure).
## Own/close gunfire ducks near-full; a shot 60 m away barely
## dips the music. Explosions duck hardest and longest (caller
## passes the hold). Non-combat kinds never duck.
static func duck_strength_for(kind: String, distance_m: float) -> float:
	if kind.begins_with("gunshot"):
		if kind == "gunshot_suppressed":
			return clampf(0.45 - distance_m * 0.008, 0.0, 0.45)
		return clampf(0.9 - distance_m * 0.011, 0.0, 0.9)
	if kind.begins_with("equipment") or kind == "explosion":
		return clampf(1.0 - distance_m * 0.014, 0.15, 1.0)
	if kind == "near_miss_crack":
		return 0.5
	return 0.0

## Trigger/refresh the duck envelope. Repeated shots keep the
## hold topped up, so music stays down through a burst and
## releases ~0.8 s after the last one.
func trigger_duck(strength: float, hold_s: float = 0.12) -> void:
	strength = clampf(strength, 0.0, 1.0)
	if strength <= 0.01:
		return
	_duck_target = maxf(_duck_target, strength)
	_duck_hold_left = maxf(_duck_hold_left, hold_s)
	_ensure_duck_effects()
	set_process(true)

func duck_amount() -> float:
	return _duck_amount

## Trigger/refresh the hit sidechain: SFX (gunfire) dips briefly
## under the hit tick. Repeated hits keep the hold topped up, so
## gunfire stays dipped through a landing string and recovers
## ~0.25 s after the last hit. The tick itself is on Voice, so
## this never ducks the sound that triggered it.
func trigger_hit_duck(strength: float = 1.0,
		hold_s: float = HIT_DUCK_HOLD_S) -> void:
	strength = clampf(strength, 0.0, 1.0)
	if strength <= 0.01:
		return
	_hit_duck_target = maxf(_hit_duck_target, strength)
	_hit_duck_hold_left = maxf(_hit_duck_hold_left, hold_s)
	_ensure_duck_effects()
	set_process(true)

func hit_duck_amount() -> float:
	return _hit_duck_amount

## One envelope step (attack / hold / release), shared by both
## duck envelopes. Returns (amount, target, hold_left).
static func _step_envelope(amount: float, target: float,
		hold_left: float, attack_per_s: float, release_per_s: float,
		delta: float) -> Vector3:
	if amount < target:
		amount = minf(target, amount + attack_per_s * delta)
	elif hold_left > 0.0:
		hold_left -= delta
	else:
		target = 0.0
		amount = maxf(0.0, amount - release_per_s * delta)
	return Vector3(amount, target, hold_left)

## Envelope step (called by _process; tests call it directly).
## Advances the gunfire duck and the hit sidechain together.
func advance_duck(delta: float) -> void:
	var gun := _step_envelope(_duck_amount, _duck_target,
		_duck_hold_left, DUCK_ATTACK_PER_S, DUCK_RELEASE_PER_S, delta)
	_duck_amount = gun.x
	_duck_target = gun.y
	_duck_hold_left = gun.z
	var hit := _step_envelope(_hit_duck_amount, _hit_duck_target,
		_hit_duck_hold_left, HIT_DUCK_ATTACK_PER_S,
		HIT_DUCK_RELEASE_PER_S, delta)
	_hit_duck_amount = hit.x
	_hit_duck_target = hit.y
	_hit_duck_hold_left = hit.z
	var ann := _step_envelope(_ann_duck_amount, _ann_duck_target,
		_ann_duck_hold_left, ANNOUNCER_ATTACK_PER_S,
		ANNOUNCER_RELEASE_PER_S, delta)
	_ann_duck_amount = ann.x
	_ann_duck_target = ann.y
	_ann_duck_hold_left = ann.z
	_apply_duck()
	if _duck_amount <= 0.0 and _duck_target <= 0.0 \
			and _hit_duck_amount <= 0.0 and _hit_duck_target <= 0.0 \
			and _ann_duck_amount <= 0.0 and _ann_duck_target <= 0.0 \
			and not _music_running and _reverb_zones.is_empty():
		set_process(false)

func _process(delta: float) -> void:
	advance_duck(delta)
	advance_feel(delta)

func _apply_duck() -> void:
	if _duck_amount == _last_duck_amount \
			and _hit_duck_amount == _last_hit_duck_amount \
			and _ann_duck_amount == _last_ann_duck_amount:
		return
	_last_duck_amount = _duck_amount
	_last_hit_duck_amount = _hit_duck_amount
	_last_ann_duck_amount = _ann_duck_amount
	perf_duck_applies += 1
	for bus_name in _duck_effects:
		(_duck_effects[bus_name] as AudioEffectAmplify).volume_db = \
			duck_depth_db(bus_name, _duck_amount)
	if _hit_duck_effect != null:
		_hit_duck_effect.volume_db = hit_duck_depth_db(_hit_duck_amount)
	for bus_name in _ann_duck_effects:
		(_ann_duck_effects[bus_name] as AudioEffectAmplify).volume_db = \
			announcer_duck_depth_db(bus_name, _ann_duck_amount)

func _ready() -> void:
	_audio_disabled = OS.has_feature("editor") \
		or OS.has_feature("dedicated_server") \
		or DisplayServer.get_name() == "headless"
	ensure_buses()
	_load_streams()
	_build_players()
	_ensure_muffle_filter()
	_ensure_duck_effects()
	_apply_duck() # fresh envelopes are 0: adopted stages back to unity
	_ensure_reverb()
	set_process(true) # duck + reverb-zone + music-heat ticker

## Flash muffle (Phase 6): a low-pass on the Master bus, cutoff
## swept 20500 Hz (clear) down to 500 Hz (fully flashed). Combat
## drives the amount from flash time remaining; 0 restores clear.
func _ensure_muffle_filter() -> void:
	var bus := AudioServer.get_bus_index("Master")
	if bus < 0:
		return
	for i in AudioServer.get_bus_effect_count(bus):
		if AudioServer.get_bus_effect(bus, i) is AudioEffectLowPassFilter:
			_muffle_filter = AudioServer.get_bus_effect(bus, i)
			return
	_muffle_filter = AudioEffectLowPassFilter.new()
	_muffle_filter.cutoff_hz = CLEAR_CUTOFF_HZ
	AudioServer.add_bus_effect(bus, _muffle_filter)

func set_muffle(amount: float) -> void:
	_muffle_amount = clampf(amount, 0.0, 1.0)
	if _muffle_filter == null:
		_ensure_muffle_filter()
	if _muffle_filter != null:
		_muffle_filter.cutoff_hz = lerpf(CLEAR_CUTOFF_HZ, 500.0,
			pow(_muffle_amount, 1.5))

func muffle_amount() -> float:
	return _muffle_amount

func muffle_cutoff_hz() -> float:
	return _muffle_filter.cutoff_hz if _muffle_filter != null else CLEAR_CUTOFF_HZ

## Cook fuse tick (Phase 6): short click, pitch rises with
## urgency (0 = just pulled, 1 = about to burst in the hand).
func play_cook_tick(urgency: float = 0.0) -> void:
	last_action = "cook_tick"
	cook_tick_count += 1
	if _audio_disabled or _action_players.is_empty():
		return
	if _cook_tick_stream == null:
		_cook_tick_stream = _make_dry_fire_stream()
	var p := _action_players[_action_next]
	_action_next = (_action_next + 1) % _action_players.size()
	p.stream = _cook_tick_stream
	p.volume_db = lerpf(-16.0, -7.0, clampf(urgency, 0.0, 1.0))
	p.pitch_scale = lerpf(0.9, 1.5, clampf(urgency, 0.0, 1.0))
	p.play()

## Equipment detonation (Phase 6): flash pop / smoke hiss /
## stun thump, synthesised, volume by distance to the listener.
func play_equipment_detonation(kind: int, pos: Vector3) -> void:
	last_action = "equipment_" + Grenade.name_for_kind(kind).to_lower()
	var dist := 0.0
	if listener_node != null:
		dist = listener_node.global_position.distance_to(pos)
	# Frag is the explosion: hardest duck, longest hold. Flash/
	# stun pop, smoke hiss barely registers.
	var duck_hold := 0.45 if kind == Grenade.Kind.FRAG else 0.2
	trigger_duck(duck_strength_for("equipment", dist)
		* (1.0 if kind == Grenade.Kind.FRAG else 0.55), duck_hold)
	# Occlusion trims volume (2D player: no low-pass available;
	# graded cutoff applies to 3D world/impact paths).
	var occ_trim := float(occlusion_profile(
		listener_node.global_position if listener_node != null else pos,
		pos)["trim_db"]) if dist > 0.5 else 0.0
	if _audio_disabled or _action_players.is_empty():
		return
	if not _equip_streams.has(kind):
		var eq_name: String = {Grenade.Kind.FRAG: "explosion_frag",
			Grenade.Kind.FLASH: "flash_pop", Grenade.Kind.SMOKE: "smoke_hiss",
			Grenade.Kind.STUN: "stun_thump"}.get(kind, "")
		var eq: AudioStream = _action_streams.get(eq_name)
		_equip_streams[kind] = eq if eq != null else _make_equipment_stream(kind)
	var p := _action_players[_action_next]
	_action_next = (_action_next + 1) % _action_players.size()
	p.stream = _equip_streams[kind]
	p.volume_db = clampf(-3.0 - dist * 0.7 + occ_trim, -30.0, -3.0)
	p.pitch_scale = randf_range(0.96, 1.04)
	p.play()

static func _make_equipment_stream(kind: int) -> AudioStreamWAV:
	var rate := 22050
	var secs := 0.5 if kind == Grenade.Kind.SMOKE else 0.35
	var frames := int(rate * secs)
	var data := PackedByteArray()
	data.resize(frames * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 9000 + kind
	var lp := 0.0
	for i in frames:
		var t := float(i) / rate
		var noise := rng.randf_range(-1.0, 1.0)
		lp = lp * 0.7 + noise * 0.3
		var v := 0.0
		match kind:
			Grenade.Kind.FLASH:
				v = (noise * 0.7 + sin(TAU * 2600.0 * t) * 0.4) * exp(-t * 60.0)
			Grenade.Kind.SMOKE:
				v = lp * 0.8 * sin(PI * clampf(t / secs, 0.0, 1.0))
			Grenade.Kind.STUN:
				v = (sin(TAU * 70.0 * t) * 0.9 + lp * 0.5) * exp(-t * 18.0)
			_:
				v = lp * exp(-t * 30.0)
		data.encode_s16(i * 2, int(clampf(v, -1.0, 1.0) * 32767.0))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = rate
	stream.stereo = false
	stream.data = data
	return stream


## True on the dev machine / CI (editor, headless, dedicated server):
## play_* functions are no-ops there, so nothing ever sounds in the
## editor or in a headless test run. False on a real device build.
func is_audio_disabled() -> bool:
	return _audio_disabled


## True when every expected sound file loaded. False if any is missing
## (a missing file logs one warning and that sound stays silent).
func streams_loaded() -> bool:
	if _shot_stream == null or _reload_stream == null \
			or _hit_stream == null or _ui_click_stream == null \
			or _match_start_stream == null or _match_end_stream == null \
			or _ambient_stream == null:
		return false
	for s in _footstep_streams:
		if s == null:
			return false
	for k in _action_streams:
		if _action_streams[k] == null:
			return false
	for k in _gun_streams:
		if _gun_streams[k] == null:
			return false
	for surf in _surface_streams:
		for s in _surface_streams[surf]:
			if s == null:
				return false
	for surf in _impact_streams:
		for s in _impact_streams[surf]:
			if s == null:
				return false
	for s in _ricochet_streams:
		if s == null:
			return false
	return true


func get_master_volume() -> float:
	return _master_volume


func is_muted() -> bool:
	return _muted


## AK gunshot. Round-robin pool of 4 so full-auto fire never cuts the
## previous shot off; slight random pitch keeps repeats from sounding
## identical. 2D (the local player's own gun is always on screen).
func play_shot() -> void:
	play_shot_gun(_shot_stream, 1.0)

## Per-gun fire sound (§4 GunData audio): the gun's own stream and
## pitch, through the same round-robin pool. Null stream = shared.
func play_shot_gun(stream: AudioStream, pitch: float,
		suppressed: bool = false) -> void:
	# Suppressed own gun: synth thwip + mech, ducks less. Before
	# this a suppressor changed only the hearing radius — the
	# shot itself sounded identical (CODM audit gap).
	trigger_duck(duck_strength_for(
		"gunshot_suppressed" if suppressed else "gunshot", 0.0), 0.12)
	add_combat_heat(0.10) # own fire feeds adaptive music
	last_action = "shot_suppressed" if suppressed else "shot"
	if _audio_disabled:
		return
	var use_stream: AudioStream = suppressed_stream() if suppressed \
		else (stream if stream != null else _shot_stream)
	if use_stream == null:
		return
	var p := _shot_players[_shot_next]
	_shot_next = (_shot_next + 1) % SHOT_POOL_SIZE
	p.stream = use_stream
	p.volume_db = 0.0 # heartbeat borrows this pool at low volume
	p.pitch_scale = pitch * randf_range(0.97, 1.03)
	p.play()
	# Transient crack layer (Patrick 2026-12-20 gun feel): a short
	# synthesised snap+thump under the sample so each shot has a
	# hard attack edge on phone speakers. Original, generated.
	if not _transient_players.is_empty():
		var tp := _transient_players[_transient_next]
		_transient_next = (_transient_next + 1) % _transient_players.size()
		tp.stream = _transient_stream()
		tp.pitch_scale = pitch * randf_range(0.95, 1.05)
		tp.play()

var _transient_players: Array[AudioStreamPlayer] = []
var _transient_next := 0
var _transient_wav: AudioStreamWAV = null

func _transient_stream() -> AudioStreamWAV:
	if _transient_wav != null:
		return _transient_wav
	var rate := 22050
	var frames := int(rate * 0.09)
	var data := PackedByteArray()
	data.resize(frames * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 777
	var lp := 0.0
	var prev := 0.0
	for i in frames:
		var t := float(i) / rate
		var noise := rng.randf_range(-1.0, 1.0)
		lp = lp * 0.55 + noise * 0.45
		# High-passed snap on top of the low-passed body: the
		# crack is HF energy in the first ~5 ms (WZ trait);
		# low-pass-only noise read as a dull thud (WZ remix).
		var snap := (noise - prev) * 0.7
		prev = noise
		var crack := (snap * exp(-t * 240.0)
			+ lp * exp(-t * 90.0) * 0.6)
		var thump := sin(TAU * 95.0 * t) * exp(-t * 55.0) * 0.8
		var v := clampf(crack * 0.9 + thump, -1.0, 1.0)
		data.encode_s16(i * 2, int(v * 32767.0))
	_transient_wav = AudioStreamWAV.new()
	_transient_wav.format = AudioStreamWAV.FORMAT_16_BITS
	_transient_wav.mix_rate = rate
	_transient_wav.stereo = false
	_transient_wav.data = data
	return _transient_wav

## Suppressed shot, original synthesis: low-passed gas thwip
## with a mechanical click tail. Shared by own gun (2D) and
## world gunshot_suppressed (3D, further low-passed by range).
func suppressed_stream() -> AudioStream:
	var real: AudioStream = _action_streams.get("suppressed_shot")
	if real != null:
		return real
	if _suppressed_stream != null:
		return _suppressed_stream
	var rate := 22050
	var frames := int(rate * 0.22)
	var data := PackedByteArray()
	data.resize(frames * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 60606
	var lp := 0.0
	for i in frames:
		var t := float(i) / rate
		lp = lp * 0.78 + rng.randf_range(-1.0, 1.0) * 0.22
		var thwip := lp * exp(-t * 38.0)
		var mech := sin(TAU * 1800.0 * t) * exp(-maxf(t - 0.07, 0.0) * 90.0) \
			* 0.25 if t >= 0.07 else 0.0
		var v := clampf(thwip * 1.1 + mech, -1.0, 1.0)
		data.encode_s16(i * 2, int(v * 32767.0))
	_suppressed_stream = AudioStreamWAV.new()
	_suppressed_stream.format = AudioStreamWAV.FORMAT_16_BITS
	_suppressed_stream.mix_rate = rate
	_suppressed_stream.stereo = false
	_suppressed_stream.data = data
	return _suppressed_stream

var _dry_fire_stream: AudioStreamWAV = null

## Dry-fire click on an empty trigger pull (§4). Synthesised in code
## (original, no asset): a 40 ms decaying noise/tone click.
var _heartbeat_stream: AudioStreamWAV = null
var heartbeat_count := 0 # tests/diagnostics

## Low-HP heartbeat (Phase 4): synthesised lub-dub (original, no
## asset), intensity 0..1 scales volume. TouchUI times the beats
## (faster as HP falls / while downed).
func play_heartbeat(intensity: float = 0.5) -> void:
	last_action = "heartbeat"
	heartbeat_count += 1
	if _audio_disabled:
		return
	if _heartbeat_stream == null:
		_heartbeat_stream = _make_heartbeat_stream()
	var hb: AudioStream = _action_streams.get("heartbeat", _heartbeat_stream)
	var p := _shot_players[_shot_next]
	_shot_next = (_shot_next + 1) % SHOT_POOL_SIZE
	p.stream = hb
	p.volume_db = lerpf(-16.0, -5.0, clampf(intensity, 0.0, 1.0))
	p.pitch_scale = lerpf(0.92, 1.08, clampf(intensity, 0.0, 1.0))
	p.play()

static func _make_heartbeat_stream() -> AudioStreamWAV:
	var rate := 22050
	var frames := int(rate * 0.42)
	var data := PackedByteArray()
	data.resize(frames * 2)
	for i in frames:
		var t := float(i) / rate
		# Lub at 0s, dub at 0.16s: low sine thumps, fast decay.
		var lub := sin(TAU * 58.0 * t) * exp(-t * 22.0)
		var t2 := maxf(t - 0.16, 0.0)
		var dub := sin(TAU * 49.0 * t2) * exp(-t2 * 26.0) * 0.75 if t >= 0.16 else 0.0
		var v := clampf((lub + dub) * 0.9, -1.0, 1.0)
		data.encode_s16(i * 2, int(v * 32767.0))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = rate
	stream.stereo = false
	stream.data = data
	return stream

## Suppression near-miss crack (Phase 5): the supersonic snap of
## a bullet passing close. Synthesised (original): a 70 ms noise
## burst with a descending chirp, louder the closer the pass.
## Throttled so full-auto suppression does not stack into noise.
func play_near_miss_crack(closeness: float = 0.5) -> void:
	last_action = "near_miss_crack"
	near_miss_crack_count += 1
	var now := Time.get_ticks_msec()
	if now - _crack_last_msec < 55:
		return
	_crack_last_msec = now
	trigger_duck(duck_strength_for("near_miss_crack", 0.0)
		* clampf(closeness, 0.0, 1.0), 0.1)
	if _audio_disabled:
		return
	if _crack_stream == null:
		_crack_stream = _make_crack_stream()
	var crack: AudioStream = _action_streams.get("near_miss_crack", _crack_stream)
	var p: AudioStreamPlayer = null
	if not _transient_players.is_empty():
		p = _transient_players[_transient_next]
		_transient_next = (_transient_next + 1) % _transient_players.size()
	elif not _shot_players.is_empty():
		p = _shot_players[_shot_next]
		_shot_next = (_shot_next + 1) % SHOT_POOL_SIZE
	if p == null:
		return
	p.stream = crack
	p.volume_db = lerpf(-15.0, -4.0, clampf(closeness, 0.0, 1.0))
	p.pitch_scale = randf_range(0.94, 1.08)
	p.play()

static func _make_crack_stream() -> AudioStreamWAV:
	var rate := 22050
	var frames := int(rate * 0.07)
	var data := PackedByteArray()
	data.resize(frames * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242
	var phase := 0.0
	var hp := 0.0
	for i in frames:
		var t := float(i) / rate
		var freq := lerpf(3400.0, 900.0, clampf(t / 0.07, 0.0, 1.0))
		phase += TAU * freq / rate
		var noise := rng.randf_range(-1.0, 1.0)
		hp = noise - hp * 0.35 # crude high-pass: snap, not thump
		var v := clampf((hp * 0.8 + sin(phase) * 0.35) * exp(-t * 150.0), -1.0, 1.0)
		data.encode_s16(i * 2, int(v * 32767.0))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = rate
	stream.stereo = false
	stream.data = data
	return stream

func play_dry_fire() -> void:
	last_action = "dry_fire"
	if _audio_disabled:
		return
	if _dry_fire_stream == null:
		_dry_fire_stream = _make_dry_fire_stream()
	var p := _shot_players[_shot_next]
	_shot_next = (_shot_next + 1) % SHOT_POOL_SIZE
	p.stream = _action_streams.get("dry_fire", _dry_fire_stream)
	p.pitch_scale = randf_range(0.97, 1.03)
	p.play()

static func _make_dry_fire_stream() -> AudioStreamWAV:
	var rate := 22050
	var frames := int(rate * 0.04)
	var data := PackedByteArray()
	data.resize(frames * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 12345
	for i in frames:
		var t := float(i) / rate
		var env := exp(-t * 140.0)
		var v := clampf((rng.randf_range(-1.0, 1.0) * 0.6 + sin(TAU * 2400.0 * t) * 0.4) * env, -1.0, 1.0)
		data.encode_s16(i * 2, int(v * 32767.0))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = rate
	stream.stereo = false
	stream.data = data
	return stream


## Sample pair for a surface via its FootstepSurface profile
## (metal/dirt/sand -> concrete pair, pitch-shifted by the caller).
func _step_stream(surface: String, left_foot: bool) -> AudioStream:
	var pair: Array = _surface_streams.get(
		String(FootstepSurface.profile(surface)["sample"]), [])
	if pair.size() >= 2:
		_step_variant = (_step_variant + 1) % pair.size()
		return pair[(_step_variant + (0 if left_foot else 2)) % pair.size()]
	if not _footstep_streams.is_empty():
		return _footstep_streams[0 if left_foot else _footstep_streams.size() - 1]
	return null

## A footstep at a world position — bot / enemy steps. 3D positional:
## Godot attenuates with distance (inaudible past FOOTSTEP_MAX_DISTANCE),
## so a close enemy is loud and a far one is quiet. The surface the
## foot ray detected picks the sample pair; L/R picks the variant.
func play_footstep(world_pos: Vector3, surface: String = "concrete",
		left_foot: bool = true) -> void:
	var pitch := footstep_pitch("footstep_walk", surface, left_foot)
	last_footstep = {"kind": "footstep_walk",
		"surface": FootstepSurface.normalize(surface),
		"sample": String(FootstepSurface.profile(surface)["sample"]),
		"left_foot": left_foot, "pitch": pitch, "pos": world_pos}
	if _audio_disabled or _footstep_players.is_empty():
		return
	var stream := _step_stream(surface, left_foot)
	if stream == null:
		return
	var p := _footstep_players[_footstep_next]
	_footstep_next = (_footstep_next + 1) % FOOTSTEP_POOL_SIZE
	p.global_position = world_pos
	p.max_distance = FOOTSTEP_MAX_DISTANCE * (1.0 + footstep_boost)
	p.stream = stream
	p.pitch_scale = pitch * randf_range(0.98, 1.02)
	p.play()


## The local player's own step. 2D and quiet (-12 dB): your own feet are
## always "close", so distance attenuation would be wrong for them.
## Gait/surface pitch+volume shaping over the per-surface recordings
## (concrete/grass/wood/carpet; metal/dirt/sand pitch-shift concrete).
## L/R feet alternate samples deterministically so cadence reads as
## two feet.
static func footstep_pitch(kind: String, surface: String, left_foot: bool) -> float:
	var pitch := 1.0
	match kind:
		"footstep_crouch":
			pitch = 0.82
		"footstep_sprint":
			pitch = 1.12
		"footstep_slide":
			pitch = 0.7
	match surface:
		"metal":
			pitch *= 1.05 # own synth sample now, not shifted concrete
		"wood":
			pitch *= 0.9
		"dirt":
			pitch *= 0.95
		"sand":
			pitch *= 0.92
		"grass":
			pitch *= 0.85
		"carpet":
			pitch *= 0.82
	return pitch * (0.97 if left_foot else 1.03)

static func footstep_volume_db(kind: String) -> float:
	match kind:
		"footstep_crouch":
			return -20.0
		"footstep_sprint":
			return -9.0
		_:
			return -12.0

func play_footstep_local(kind: String = "footstep_walk",
		surface: String = "concrete", left_foot: bool = true) -> void:
	var pitch := footstep_pitch(kind, surface, left_foot)
	last_footstep = {"kind": kind,
		"surface": FootstepSurface.normalize(surface),
		"sample": String(FootstepSurface.profile(surface)["sample"]),
		"left_foot": left_foot, "pitch": pitch}
	if _audio_disabled:
		return
	var stream := _step_stream(surface, left_foot)
	if stream == null or _local_step_player == null:
		return
	_local_step_player.stream = stream
	_local_step_player.pitch_scale = pitch * randf_range(0.98, 1.02)
	_local_step_player.volume_db = footstep_volume_db(kind)
	_local_step_player.play()


## Reload clatter (mag out / mag in / rack in one 0.29 s clip).
func play_reload() -> void:
	play_reload_gun("")

## Per-gun reload sequence (AK/MP5/Glock/1911 timings differ).
func play_reload_gun(gun_id: String) -> void:
	last_action = "reload_" + gun_id if gun_id != "" else "reload"
	if _audio_disabled:
		return
	var stream: AudioStream = _gun_streams.get("reload_" + gun_id, _reload_stream)
	if stream == null:
		return
	_reload_player.stream = stream
	_reload_player.pitch_scale = randf_range(0.98, 1.02)
	_reload_player.play()

## Local action sound: slide/land_soft/land_hard/dive_land/mantle/
## casing/ui_select/ui_back/ui_confirm.
func play_action(kind: String, volume_db: float = -6.0, pitch: float = 1.0) -> void:
	last_action = kind
	if _audio_disabled or not _action_streams.has(kind):
		return
	var p := _action_players[_action_next]
	_action_next = (_action_next + 1) % _action_players.size()
	p.bus = BUS_VOICE if kind.begins_with("ui_") else BUS_SFX
	p.stream = _action_streams[kind]
	p.volume_db = volume_db
	p.pitch_scale = pitch * randf_range(0.97, 1.03)
	p.play()

## Brass casing tink shortly after a shot (delayed, quiet).
func play_casing_delayed() -> void:
	if _audio_disabled:
		return
	get_tree().create_timer(randf_range(0.18, 0.32)).timeout.connect(
		func() -> void: play_action("casing_a" if randf() < 0.5 else "casing_b", -22.0))

## Hit feedback: dry tick + flesh/head/armour impact, kill
## confirm and cracked-plate break layered when earned. Zero
## delay: voices allocated/configured/played in this same call.
## Sidechain armed first so the SFX dip lands with the tick;
## layers play on Voice, above the dip. Allocation also happens
## headless (only play() gated), so tests verify every voice.
func play_hit_variant(headshot: bool, killed: bool,
		zone: String = "", armored: bool = false,
		armour_broken: bool = false) -> void:
	var profile := hit_feedback_profile(headshot, killed, zone,
		armored, armour_broken, hit_feedback_count)
	last_hit_variant = String(profile["variant"])
	last_action = String(profile["stream_kind"])
	hit_feedback_count += 1
	trigger_hit_duck(1.0, float(profile["duck_hold_s"]))
	add_combat_heat(0.18 if killed else 0.10)
	var indices: Array[int] = []
	var tick_idx := _play_hit_voice("hit_tick",
		float(profile["tick_pitch"]), float(profile["tick_volume_db"]))
	if tick_idx >= 0:
		indices.append(tick_idx)
	var hit_idx := _play_hit_voice(String(profile["stream_kind"]),
		float(profile["pitch"]), float(profile["volume_db"]))
	if hit_idx >= 0:
		indices.append(hit_idx)
	if armour_broken:
		var break_idx := _play_hit_voice("armour_plate_break", 1.0,
			float(profile["break_volume_db"]))
		if break_idx >= 0:
			indices.append(break_idx)
	if killed:
		var kill_idx := _play_hit_voice("kill_confirm",
			float(profile["kill_pitch"]), float(profile["kill_volume_db"]))
		if kill_idx >= 0:
			indices.append(kill_idx)
	profile["voices"] = indices.size()
	profile["player_indices"] = indices
	last_hit_feedback = profile

## One hit-feedback voice from the dedicated round-robin pool.
## Returns the pool index, or -1 when the stream is missing (no
## voice consumed). Successive hits take successive players, so
## a rapid string overlaps instead of cutting earlier ticks off.
func _play_hit_voice(kind: String, pitch: float,
		volume_db: float) -> int:
	var stream: AudioStream = _action_streams.get(kind)
	if stream == null or _hit_players.is_empty():
		return -1
	var idx := _hit_next
	_hit_next = (_hit_next + 1) % _hit_players.size()
	var p := _hit_players[idx]
	p.bus = BUS_VOICE
	p.stream = stream
	p.volume_db = volume_db
	p.pitch_scale = pitch
	if not _audio_disabled:
		p.play()
	return idx

## Damage taken, panned toward the attacker: 3D player placed on the
## attacker side of the listener so left/right/behind reads by ear.
func play_damage_taken(from_pos: Vector3, amount: float) -> void:
	last_action = "damage_taken"
	add_combat_heat(clampf(0.25 + amount * 0.01, 0.25, 0.6))
	if _audio_disabled or _damage_player3d == null:
		return
	var stream: AudioStream = _action_streams.get("damage_taken")
	if stream == null:
		return
	if listener_node != null and from_pos != Vector3.ZERO:
		var dir := from_pos - listener_node.global_position
		dir.y = 0.0
		if dir.length() > 0.01:
			_damage_player3d.global_position = listener_node.global_position + dir.normalized() * 2.5
	_damage_player3d.stream = stream
	_damage_player3d.volume_db = clampf(-10.0 + amount * 0.25, -10.0, -2.0)
	_damage_player3d.pitch_scale = randf_range(0.95, 1.05)
	_damage_player3d.play()


## Normalise any surface tag/name to an impact material.
static func impact_surface(raw: String) -> String:
	var s := raw.to_lower()
	if s in IMPACT_SURFACES:
		return s
	if "metal" in s or "container" in s or "barrel" in s or "steel" in s or "ladder" in s or "crane" in s or "dummy" in s:
		return "metal"
	if "wood" in s or "crate" in s or "timber" in s:
		return "wood"
	if "glass" in s or "window" in s:
		return "glass"
	if "dirt" in s or "sand" in s or "grass" in s or "soil" in s:
		return "dirt"
	return "concrete"

## Pure impact profile: grazing hits on hard surfaces ricochet;
## sound arrives after distance/343 and air absorption dulls it.
static func impact_profile(surface: String, incidence: float, distance_m: float) -> Dictionary:
	var surf := impact_surface(surface)
	var graze := clampf(1.0 - incidence, 0.0, 1.0) # 1 = skimming
	var chance := 0.0
	if surf == "metal":
		chance = clampf((graze - 0.55) * 1.8, 0.0, 0.8)
	elif surf == "concrete":
		chance = clampf((graze - 0.70) * 1.4, 0.0, 0.42)
	return {
		"surface": surf,
		"ricochet_chance": chance,
		"delay_s": clampf(distance_m / SPEED_OF_SOUND_MPS, 0.0, 0.30),
		"cutoff_hz": lerpf(20500.0, 2400.0, clampf(distance_m / 80.0, 0.0, 1.0)),
		"volume_db": clampf(-3.0 - distance_m * 0.10, -16.0, -3.0),
		"radius_m": 55.0,
	}

## Bullet struck world geometry: material sound at the hit point,
## delayed by sound travel from listener, plus ricochet chirp on
## grazing metal/concrete. Flesh hits never call this (hit variant
## sound owns those). Returns profile for tests/diagnostics.
func play_bullet_impact(surface: String, pos: Vector3, normal: Vector3,
		shot_dir: Vector3) -> Dictionary:
	var listener_pos := listener_node.global_position if listener_node != null else pos
	var distance := listener_pos.distance_to(pos)
	var incidence := clampf((-shot_dir.normalized()).dot(normal.normalized()), 0.0, 1.0) \
		if normal.length() > 0.01 and shot_dir.length() > 0.01 else 1.0
	var profile := impact_profile(surface, incidence, distance)
	var occ := occlusion_profile(listener_pos, pos)
	profile["walls"] = int(occ["walls"])
	profile["cutoff_hz"] = minf(float(profile["cutoff_hz"]),
		float(occ["cutoff_hz"]))
	profile["volume_db"] = float(profile["volume_db"]) + float(occ["trim_db"])
	var ricochet := randf() < float(profile["ricochet_chance"])
	profile["ricochet"] = ricochet
	profile["distance_m"] = distance
	profile["incidence"] = incidence
	last_impact = profile
	last_action = "impact_" + String(profile["surface"]) + ("_ricochet" if ricochet else "")
	emit_sound_event("ricochet" if ricochet else "impact_" + String(profile["surface"]), pos)
	if _audio_disabled or _impact_players.is_empty() or distance > 90.0:
		return profile
	var delay := float(profile["delay_s"])
	if delay > 0.004 and is_inside_tree():
		get_tree().create_timer(delay).timeout.connect(
			func() -> void: _play_impact_now(profile, pos))
	else:
		_play_impact_now(profile, pos)
	return profile

func _play_impact_now(profile: Dictionary, pos: Vector3) -> void:
	if _audio_disabled or _impact_players.is_empty():
		return
	var pair: Array = _impact_streams.get(String(profile["surface"]), [])
	if pair.is_empty():
		return
	var p := _impact_players[_impact_next]
	_impact_next = (_impact_next + 1) % _impact_players.size()
	p.global_position = pos
	p.stream = pair[randi() % pair.size()]
	p.volume_db = float(profile["volume_db"])
	p.max_distance = 90.0
	p.attenuation_filter_cutoff_hz = float(profile["cutoff_hz"])
	p.pitch_scale = randf_range(0.94, 1.07)
	p.play()
	if bool(profile.get("ricochet", false)) and not _ricochet_streams.is_empty():
		var r := _impact_players[_impact_next]
		_impact_next = (_impact_next + 1) % _impact_players.size()
		r.global_position = pos
		r.stream = _ricochet_streams[randi() % _ricochet_streams.size()]
		r.volume_db = float(profile["volume_db"]) - 4.0
		r.max_distance = 100.0
		r.attenuation_filter_cutoff_hz = float(profile["cutoff_hz"])
		r.pitch_scale = randf_range(0.92, 1.10)
		r.play()

## Hitmarker tick alone (dry mechanical click, CC0 composite).
## `killed` plays it a touch higher.
## Same contract as play_hit_variant: Voice bus, SFX dips under it.
func play_hit(killed: bool = false) -> void:
	trigger_hit_duck()
	if _audio_disabled or _hit_stream == null:
		return
	_hit_player.stream = _hit_stream
	_hit_player.pitch_scale = 1.25 if killed else 1.0
	_hit_player.play()


## Menu / HUD button click (deterministic UI pool).
func play_ui_click() -> void:
	play_ui("select")


## Announcer call. Returns true when accepted (sounding now or
## preempting), false when dropped behind an equal/higher call
## or unknown. Acceptance/duck are recorded headless; only the
## actual play() obeys the silence rule.
func play_announcer(event: String, now_msec: int = -1) -> bool:
	if not ANNOUNCER_EVENTS.has(event):
		last_announcer = {"event": event, "accepted": false,
			"reason": "unknown"}
		return false
	var now := Time.get_ticks_msec() if now_msec < 0 else now_msec
	var spec: Dictionary = ANNOUNCER_EVENTS[event]
	var priority := int(spec["priority"])
	if now < _announcer_busy_until_msec \
			and priority <= _announcer_current_priority:
		last_announcer = {"event": event, "accepted": false,
			"reason": "busy", "priority": priority}
		return false
	var duration_s := float(spec["notes"].size()) * float(spec["note_s"]) + 0.06
	_announcer_busy_until_msec = now + int(duration_s * 1000.0)
	_announcer_current_priority = priority
	announcer_count += 1
	last_announcer = {"event": event, "accepted": true,
		"priority": priority, "duration_s": duration_s}
	trigger_announcer_duck(duration_s)
	if not _audio_disabled and _announcer_player != null:
		if not _announcer_streams.has(event):
			_announcer_streams[event] = _make_announcer_stream(spec)
		_announcer_player.stream = _announcer_streams[event]
		_announcer_player.pitch_scale = 1.0 # deterministic identity
		_announcer_player.play()
	return true

## Radio squelch + tonal motif, original synthesis. A short
## band-limited noise click opens the channel, then sine notes
## with a harmonic read as a call sign, never as fake speech.
static func _make_announcer_stream(spec: Dictionary) -> AudioStreamWAV:
	var rate := 22050
	var notes: Array = spec["notes"]
	var note_s := float(spec["note_s"])
	var frames := int(rate * (0.05 + notes.size() * note_s + 0.05))
	var data := PackedByteArray()
	data.resize(frames * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 31337
	var lp := 0.0
	for i in frames:
		var t := float(i) / rate
		var v := 0.0
		if t < 0.045: # squelch click
			lp = lp * 0.55 + rng.randf_range(-1.0, 1.0) * 0.45
			v = lp * 0.55 * sin(PI * t / 0.045)
		else:
			var nt := t - 0.05
			var idx := mini(int(nt / note_s), notes.size() - 1)
			var local := nt - idx * note_s
			var freq := float(notes[idx])
			var env := sin(PI * clampf(local / note_s, 0.0, 1.0))
			v = (sin(TAU * freq * t) * 0.62
				+ sin(TAU * freq * 2.0 * t) * 0.20) * env
		data.encode_s16(i * 2, int(clampf(v, -1.0, 1.0) * 32767.0))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = rate
	stream.stereo = false
	stream.data = data
	return stream

## New match: first-blood armed, chain/streak/countdown cleared.
func reset_announcer_match() -> void:
	_kill_chain = 0
	_kill_chain_last_s = -100.0
	_kill_streak = 0
	_match_first_kill_pending = true
	_countdown_last_second = -1
	_announcer_busy_until_msec = 0
	_announcer_current_priority = 0

func register_local_death() -> void:
	_kill_chain = 0
	_kill_streak = 0
	# Victim-local body fall (was registered, never played);
	# breathing stops with the body.
	set_breath("")
	play_action("death_body_fall", -5.0)

## A local kill landed: multi-kill chain (4 s window) beats the
## streak call on the same kill; first kill of the match is
## first blood. Returns the announcer event played ("" = none).
func register_local_kill(now_s: float = -1.0) -> String:
	var now := Time.get_ticks_msec() / 1000.0 if now_s < 0.0 else now_s
	_kill_chain = _kill_chain + 1 if now - _kill_chain_last_s \
		<= MULTI_KILL_WINDOW_S else 1
	_kill_chain_last_s = now
	_kill_streak += 1
	var event := ""
	if _match_first_kill_pending:
		event = "first_blood"
		_match_first_kill_pending = false
	elif _kill_chain >= 4:
		event = "quad_kill"
	elif _kill_chain == 3:
		event = "triple_kill"
	elif _kill_chain == 2:
		event = "double_kill"
	elif _kill_streak == 5:
		event = "rampage"
	elif _kill_streak == 7:
		event = "unstoppable"
	if event != "":
		play_announcer(event, int(now * 1000.0))
	return event

## Last-5-seconds countdown ticks, deduped per whole second so
## the timer signal can call this every frame/second safely.
func play_countdown_tick(secs_left: float, now_msec: int = -1) -> bool:
	var whole := int(ceil(secs_left))
	if whole < 1 or whole > 5 or whole == _countdown_last_second:
		return false
	_countdown_last_second = whole
	return play_announcer("countdown_final" if whole == 1
		else "countdown_tick", now_msec)

## Deterministic UI voice (select/confirm/back/click/error):
## own small pool so rapid taps overlap instead of cutting, fixed
## pitch so the UI identity never wobbles, Voice bus (never
## ducked by gunfire). Error is original synth (denied buzz) —
## CODM has a denied sound, we had none.
func play_ui(kind: String) -> bool:
	last_ui = kind
	if _ui_players.is_empty():
		return false
	var stream: AudioStream = null
	match kind:
		"error":
			stream = _action_streams.get("ui_error")
			if stream == null:
				if _ui_error_stream == null:
					_ui_error_stream = _make_ui_error_stream()
				stream = _ui_error_stream
		"confirm":
			stream = _action_streams.get("ui_confirm")
		"back":
			stream = _action_streams.get("ui_back")
		"hover", "open", "close", "toggle", "deploy", "click":
			stream = _action_streams.get("ui_" + kind)
		_:
			stream = _action_streams.get("ui_select", _ui_click_stream)
	if stream == null:
		return false
	var p := _ui_players[_ui_next]
	_ui_next = (_ui_next + 1) % _ui_players.size()
	p.stream = stream
	p.pitch_scale = 1.0
	p.volume_db = -8.0
	if not _audio_disabled:
		p.play()
	return true

static func _make_ui_error_stream() -> AudioStreamWAV:
	var rate := 22050
	var frames := int(rate * 0.16)
	var data := PackedByteArray()
	data.resize(frames * 2)
	for i in frames:
		var t := float(i) / rate
		var freq := 196.0 if t < 0.08 else 147.0
		var v := signf(sin(TAU * freq * t)) * 0.32 \
			* sin(PI * clampf(t / 0.16, 0.0, 1.0))
		data.encode_s16(i * 2, int(clampf(v, -1.0, 1.0) * 32767.0))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = rate
	stream.stereo = false
	stream.data = data
	return stream

## Match-start stinger (war horn). Plays once.
func play_match_start() -> void:
	reset_announcer_match()
	trigger_announcer_duck(1.0)
	if _audio_disabled or _match_start_stream == null:
		return
	_match_start_player.stream = _match_start_stream
	_match_start_player.play()


## Match-end stinger (crowd cheer). Plays once.
func play_match_end() -> void:
	trigger_announcer_duck(1.2)
	if _audio_disabled or _match_end_stream == null:
		return
	_match_end_player.stream = _match_end_stream
	_match_end_player.play()


## Subtle looping drone under the match. Quiet (-18 dB) by design — it
## is ambience, not music. Loops via the stream's `loop` flag.
func start_ambient() -> void:
	start_combat_music()
	if _audio_disabled or _ambient_stream == null:
		return
	if _ambient_player.playing:
		return
	_ambient_player.stream = _ambient_stream
	_ambient_player.play()


func stop_ambient() -> void:
	stop_combat_music()
	if _ambient_player != null:
		_ambient_player.stop()


## Master volume 0.0–1.0. Writes the Master bus, same formula as
## TryHardsSettings.apply_volume() (which owns persistence). UI calls
## either one; they do the identical bus write.
func set_master_volume(v: float) -> void:
	_master_volume = clampf(v, 0.0, 1.0)
	var bus := AudioServer.get_bus_index("Master")
	if bus >= 0:
		AudioServer.set_bus_volume_db(bus, -80.0 if _master_volume <= 0.001 else linear_to_db(_master_volume))


## Master mute. Persists only in memory — the UI stream owns saving it
## (TryHardsSettings has no mute field yet; if the panel adds one, it
## should call this on load).
func set_muted(b: bool) -> void:
	_muted = b
	var bus := AudioServer.get_bus_index("Master")
	if bus >= 0:
		AudioServer.set_bus_mute(bus, b)


func _load_streams() -> void:
	# BUILD 7 LESSON: never FileAccess.file_exists() on a res:// path in
	# an export — ResourceLoader.exists() is the safe check.
	_shot_stream = _load_one(SHOT_PATH)
	_footstep_streams.append(_load_one(FOOTSTEP_A_PATH))
	_footstep_streams.append(_load_one(FOOTSTEP_B_PATH))
	_reload_stream = _load_one(RELOAD_PATH)
	_hit_stream = _load_one(HIT_PATH)
	_ui_click_stream = _load_one(UI_CLICK_PATH)
	_match_start_stream = _load_one(MATCH_START_PATH)
	_match_end_stream = _load_one(MATCH_END_PATH)
	_ambient_stream = _load_one(AMBIENT_PATH)
	if _ambient_stream is AudioStreamOggVorbis:
		(_ambient_stream as AudioStreamOggVorbis).loop = true
		(_ambient_stream as AudioStreamOggVorbis).loop_offset = 0.0
	for kind in ACTION_PATHS:
		_action_streams[kind] = _load_one(ACTION_PATHS[kind])
	for gun_id in GUN_IDS:
		_gun_streams["fire_" + gun_id] = _load_one("res://audio/fire_%s.ogg" % gun_id)
		_gun_streams["fire_" + gun_id + "_far"] = _load_one("res://audio/fire_%s_far.ogg" % gun_id)
		_gun_streams["reload_" + gun_id] = _load_one("res://audio/reload_%s.ogg" % gun_id)
	for alias_id in GUN_STREAM_ALIAS:
		var src: String = GUN_STREAM_ALIAS[alias_id]
		for prefix in ["fire_", "reload_"]:
			_gun_streams[prefix + alias_id] = _gun_streams.get(prefix + src)
		_gun_streams["fire_" + alias_id + "_far"] = _gun_streams.get("fire_" + src + "_far")
	for surf in SURFACES:
		_surface_streams[surf] = [
			_load_one("res://audio/step_%s_a.ogg" % surf),
			_load_one("res://audio/step_%s_b.ogg" % surf),
			_load_one("res://audio/step_%s_c.ogg" % surf),
			_load_one("res://audio/step_%s_d.ogg" % surf)]
	for surf in IMPACT_SURFACES:
		_impact_streams[surf] = [
			_load_one("res://audio/impact_%s_a.ogg" % surf),
			_load_one("res://audio/impact_%s_b.ogg" % surf)]
	_ricochet_streams = [_load_one("res://audio/ricochet_a.ogg"),
		_load_one("res://audio/ricochet_b.ogg")]


func _load_one(path: String) -> AudioStream:
	if not ResourceLoader.exists(path):
		push_warning("AudioManager: missing sound file: " + path)
		return null
	var res: Resource = ResourceLoader.load(path)
	if res is AudioStream:
		return res as AudioStream
	# Fresh worktree without .godot/imported cache: the imported
	# dest is missing but the source OGG is right there (dev only;
	# exports carry the imported dest and take the path above).
	if path.ends_with(".ogg"):
		var direct := AudioStreamOggVorbis.load_from_file(path)
		if direct != null:
			return direct
	push_warning("AudioManager: not an audio stream: " + path)
	return null


func _build_players() -> void:
	for i in SHOT_POOL_SIZE:
		var p := AudioStreamPlayer.new()
		p.bus = BUS_SFX
		p.volume_db = -7.0
		add_child(p)
		_shot_players.append(p)
	for i in SHOT_POOL_SIZE:
		var tp := AudioStreamPlayer.new()
		tp.bus = BUS_SFX
		tp.volume_db = -15.0 # baked crack + this edge; -20 was inaudible (WZ remix)
		add_child(tp)
		_transient_players.append(tp)
	for i in FOOTSTEP_POOL_SIZE:
		var p3 := AudioStreamPlayer3D.new()
		p3.bus = BUS_FOOTSTEPS
		p3.volume_db = -4.0
		p3.unit_size = 3.0
		p3.max_distance = FOOTSTEP_MAX_DISTANCE
		p3.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_SQUARE_DISTANCE
		add_child(p3)
		_footstep_players.append(p3)
	for i in WORLD_POOL_SIZE:
		var wp := AudioStreamPlayer3D.new()
		wp.bus = BUS_SFX # per-kind at play time (steps -> Footsteps)
		wp.volume_db = -4.0
		wp.unit_size = 3.0
		wp.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_SQUARE_DISTANCE
		add_child(wp)
		_world_players.append(wp)
	_reload_player = _make_2d_player(-4.0)
	_hit_player = _make_2d_player(-6.0, BUS_VOICE)
	for i in HIT_POOL_SIZE:
		_hit_players.append(_make_2d_player(-4.0, BUS_VOICE))
	_ui_click_player = _make_2d_player(-8.0, BUS_VOICE)
	_match_start_player = _make_2d_player(-2.0, BUS_VOICE)
	_match_end_player = _make_2d_player(-2.0, BUS_VOICE)
	_ambient_player = _make_2d_player(-18.0, BUS_MUSIC)
	# Own steps on SFX, NOT Footsteps: the boost slider (+12 dB)
	# and gunfire duck target ENEMY intel steps; own feet must
	# stay put (they were boosted/ducked before this fix).
	_local_step_player = _make_2d_player(-12.0, BUS_SFX)
	_announcer_player = _make_2d_player(-5.0, BUS_VOICE)
	for i in 4:
		_ui_players.append(_make_2d_player(-8.0, BUS_VOICE))
	for i in 6:
		_action_players.append(_make_2d_player(-6.0))
	for i in IMPACT_POOL_SIZE:
		var ip := AudioStreamPlayer3D.new()
		ip.bus = BUS_SFX
		ip.unit_size = 2.5
		ip.max_distance = 90.0
		ip.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_SQUARE_DISTANCE
		add_child(ip)
		_impact_players.append(ip)
	_damage_player3d = AudioStreamPlayer3D.new()
	_damage_player3d.bus = BUS_SFX
	_damage_player3d.volume_db = -4.0
	_damage_player3d.unit_size = 2.0
	_damage_player3d.max_distance = 25.0
	add_child(_damage_player3d)


## §6 radius for a sound kind. Unknown kinds carry 0 (silent).
static func radius_for(kind: String) -> float:
	if SOUND_RADII.has(kind): # exact first: gunshot_suppressed != gunshot_*
		return float(SOUND_RADII[kind])
	if kind.begins_with("gunshot_"):
		return float(SOUND_RADII["gunshot"])
	if kind.begins_with("reload_"):
		return float(SOUND_RADII["reload"])
	if kind.begins_with("impact_"):
		return float(SOUND_RADII["impact"])
	return float(SOUND_RADII.get(kind, 0.0))

## Footstep kind from movement state/speed (§6 radii by gait).
static func footstep_kind(state: int, speed: float) -> String:
	match state:
		PlayerMovement.State.CROUCH_IDLE, PlayerMovement.State.CROUCH_WALK:
			return "footstep_crouch"
		PlayerMovement.State.SLIDE:
			return "footstep_slide"
		PlayerMovement.State.SPRINT, PlayerMovement.State.TAC_SPRINT:
			return "footstep_sprint"
		_:
			return "footstep_sprint" if speed > 5.0 else "footstep_walk"

## Is a sound of `kind` at `distance_m` audible, and through what
## low-pass? Pure function — the boundary tests measure this.
static func audibility(kind: String, distance_m: float, occluded: bool,
		walls: int = -1) -> Dictionary:
	var radius := radius_for(kind)
	var w := clampi(walls, 0, OCCLUSION_MAX_WALLS) if walls >= 0 \
		else (1 if occluded else 0)
	return {
		"radius_m": radius,
		"audible": radius > 0.0 and distance_m <= radius,
		"cutoff_hz": OCCLUSION_CUTOFFS_HZ[w],
		"trim_db": OCCLUSION_TRIM_DB[w],
		"walls": w,
		"occluded": w > 0,
	}

## Cutoff/trim for a wall count (pure; boundary tests measure).
static func occlusion_for_walls(walls: int) -> Dictionary:
	var w := clampi(walls, 0, OCCLUSION_MAX_WALLS)
	return {"walls": w, "cutoff_hz": OCCLUSION_CUTOFFS_HZ[w],
		"trim_db": OCCLUSION_TRIM_DB[w]}

## Walls between listener and source? World-layer raycast, up to
## OCCLUSION_MAX_WALLS hits: after each wall the ray resumes just
## past it, so two containers muffle more than one (§6 low-pass,
## graded). Hits within 0.5 m of the source don't count — that is
## the source's own geometry (bot capsule, impact surface).
## Max 3 rays, only on sound events, never per-frame.
func occlusion_profile(from_pos: Vector3, to_pos: Vector3) -> Dictionary:
	if listener_node == null or not is_inside_tree() \
			or from_pos.distance_to(to_pos) < 0.6:
		return occlusion_for_walls(0)
	var space := listener_node.get_world_3d().direct_space_state
	var dir := (to_pos - from_pos).normalized()
	var origin := from_pos
	var walls := 0
	while walls < OCCLUSION_MAX_WALLS:
		var query := PhysicsRayQueryParameters3D.create(origin, to_pos)
		query.collision_mask = 1 # world only
		var hit := space.intersect_ray(query)
		if hit.is_empty():
			break
		var hit_pos: Vector3 = hit["position"]
		if hit_pos.distance_to(to_pos) < 0.5:
			break
		walls += 1
		origin = hit_pos + dir * 0.35 # step through the wall slab
		if origin.distance_to(to_pos) < 0.5:
			break
	return occlusion_for_walls(walls)

func is_occluded(from_pos: Vector3, to_pos: Vector3) -> bool:
	return int(occlusion_profile(from_pos, to_pos)["walls"]) > 0

## Emit a sound event without playing it locally (the local player's
## own gun/reload/steps are already heard in 2D; enemies/bots hear
## this through sound_emitted with the §6 radius).
func emit_sound_event(kind: String, pos: Vector3) -> float:
	var radius := radius_for(kind)
	if radius > 0.0:
		sound_emitted.emit(kind, pos, radius)
	return radius

## Voice priority for the shared world pool (CODM steals by
## importance, not round-robin): gunfire/explosions outrank
## reloads/foley, which outrank footsteps.
static func world_voice_priority(kind: String) -> int:
	if kind.begins_with("gunshot") or kind.begins_with("equipment") \
			or kind == "explosion":
		return 3
	if kind.begins_with("footstep"):
		return 1
	return 2

## Pick a world-pool voice (pure): a free voice first; when all
## busy, steal the lowest-priority, then farthest, voice — but
## never for a lower-priority newcomer (it is dropped, -1), so
## a sprint step cannot cut off distant gunfire intel.
static func pick_voice_index(playing: Array, priorities: Array,
		distances: Array, new_priority: int) -> int:
	for i in playing.size():
		if not bool(playing[i]):
			return i
	var worst := -1
	for i in playing.size():
		if worst < 0 or int(priorities[i]) < int(priorities[worst]) \
				or (int(priorities[i]) == int(priorities[worst])
					and float(distances[i]) > float(distances[worst])):
			worst = i
	if worst < 0 or new_priority < int(priorities[worst]):
		return -1
	return worst

## Distance shaping for a world sound (pure): sound-travel delay
## for gunfire/explosions (impacts already had it; a shot 60 m
## away now arrives ~175 ms late, not instantly), air-absorption
## low-pass by range folded with the occlusion cutoff, and a
## suppressed trim/cutoff cap. Footsteps keep zero delay — at
## their radius the delay would only smear cadence intel.
static func world_sound_profile(kind: String, distance_m: float,
		walls: int) -> Dictionary:
	var occ := occlusion_for_walls(walls)
	var is_shot := kind.begins_with("gunshot") \
		or kind.begins_with("equipment") or kind == "explosion"
	var delay := clampf(distance_m / SPEED_OF_SOUND_MPS, 0.0, 0.35) \
		if is_shot else 0.0
	var air_cutoff := lerpf(20500.0, 1800.0,
		clampf(distance_m / 120.0, 0.0, 1.0)) if is_shot else 20500.0
	var cutoff := minf(float(occ["cutoff_hz"]), air_cutoff)
	var trim := float(occ["trim_db"])
	if kind == "gunshot_suppressed":
		cutoff = minf(cutoff, 2500.0)
		trim -= 6.0
	return {"delay_s": delay, "cutoff_hz": cutoff, "trim_db": trim,
		"priority": world_voice_priority(kind)}

## Play a world sound for the local listener: positional, radius-
## capped, low-passed behind walls. Also emits sound_emitted.
## Returns the audibility dictionary (audible=false past radius —
## nothing plays, but the event still happened for other hearers).
func play_world_event(kind: String, pos: Vector3,
		surface: String = "concrete", left_foot: bool = true) -> Dictionary:
	var listener_pos := listener_node.global_position if listener_node != null else pos
	var distance := listener_pos.distance_to(pos)
	var occ := occlusion_profile(listener_pos, pos)
	var result := audibility(kind, distance, int(occ["walls"]) > 0,
		int(occ["walls"]))
	result["kind"] = kind
	result["distance_m"] = distance
	var profile := world_sound_profile(kind, distance, int(occ["walls"]))
	result["delay_s"] = float(profile["delay_s"])
	result["cutoff_hz"] = float(profile["cutoff_hz"])
	result["trim_db"] = float(profile["trim_db"])
	result["priority"] = int(profile["priority"])
	if kind.begins_with("footstep"):
		# Surface the foot ray detected -> sample pair + pitch, on
		# the same §6 radius/occlusion path as every world sound.
		result["surface"] = FootstepSurface.normalize(surface)
		result["sample"] = String(FootstepSurface.profile(surface)["sample"])
		result["left_foot"] = left_foot
		result["pitch"] = footstep_pitch(kind, surface, left_foot)
		last_footstep = {"kind": kind, "surface": result["surface"],
			"sample": result["sample"], "left_foot": left_foot,
			"pitch": result["pitch"], "pos": pos}
	last_world_event = result
	# Enemy/remote gunfire ducks by distance; own shot already
	# triggered in play_shot_gun (max() makes the double harmless).
	trigger_duck(duck_strength_for(kind, distance), 0.12)
	if kind.begins_with("gunshot") or kind.begins_with("equipment"):
		add_combat_heat(clampf(0.35 - distance * 0.008, 0.0, 0.35))
	emit_sound_event(kind, pos)
	if _audio_disabled or not bool(result["audible"]):
		return result
	var delay := float(result["delay_s"])
	if delay > 0.02 and is_inside_tree():
		# Distant gunfire arrives late; hearing event already
		# emitted above so bot reaction timing is unchanged.
		get_tree().create_timer(delay).timeout.connect(
			func() -> void: _play_world_now(kind, pos, surface,
				left_foot, result))
	else:
		_play_world_now(kind, pos, surface, left_foot, result)
	return result

func _play_world_now(kind: String, pos: Vector3, surface: String,
		left_foot: bool, result: Dictionary) -> void:
	if _audio_disabled or _world_players.is_empty():
		return
	var stream := _stream_for_kind(kind, surface, left_foot)
	if stream == null:
		return
	while _world_voice_kind.size() < _world_players.size():
		_world_voice_kind.append("")
		_world_voice_dist.append(0.0)
	var playing: Array = []
	var priorities: Array = []
	for i in _world_players.size():
		playing.append(_world_players[i].playing)
		priorities.append(world_voice_priority(_world_voice_kind[i]))
	var idx := pick_voice_index(playing, priorities,
		_world_voice_dist, int(result["priority"]))
	if idx < 0:
		return # pool full of higher-priority intel: drop
	_world_next = (idx + 1) % WORLD_POOL_SIZE
	_world_voice_kind[idx] = kind
	_world_voice_dist[idx] = float(result["distance_m"])
	var p := _world_players[idx]
	p.global_position = pos
	p.stream = stream
	p.bus = BUS_FOOTSTEPS if kind.begins_with("footstep") else BUS_SFX
	p.max_distance = float(result["radius_m"]) \
		* (1.0 + footstep_boost if kind.begins_with("footstep") else 1.0)
	p.volume_db = -4.0 + float(result["trim_db"])
	p.attenuation_filter_cutoff_hz = float(result["cutoff_hz"])
	p.pitch_scale = (float(result["pitch"]) if result.has("pitch") else 1.0) \
		* randf_range(0.98, 1.02)
	p.play()

func _stream_for_kind(kind: String, surface: String = "concrete",
		left_foot: bool = true) -> AudioStream:
	if kind.begins_with("footstep"):
		return _step_stream(surface, left_foot)
	if kind.begins_with("gunshot_"):
		# Per-gun far layer (low-passed real recording).
		return _gun_streams.get("fire_" + kind.trim_prefix("gunshot_") + "_far", _shot_stream)
	if kind.begins_with("reload_"):
		return _gun_streams.get(kind, _reload_stream)
	if kind.begins_with("impact_"):
		var pair: Array = _impact_streams.get(kind.trim_prefix("impact_"), [])
		return pair[randi() % pair.size()] if not pair.is_empty() else null
	if kind == "ricochet":
		return _ricochet_streams[randi() % _ricochet_streams.size()] \
			if not _ricochet_streams.is_empty() else null
	if _action_streams.has(kind):
		return _action_streams[kind]
	match kind:
		"gunshot_suppressed":
			return suppressed_stream()
		"gunshot":
			return _shot_stream
		"reload":
			return _reload_stream
	return null

## Bot/enemy footstep with gait radius (§6) + wall occlusion.
## `kind` from footstep_kind(); `surface`/`left_foot` from the
## footfall notify's downward ray (stepped_detail). The old
## play_footstep(pos) stays as a concrete walk step.
func play_footstep_kind(pos: Vector3, kind: String,
		surface: String = "concrete", left_foot: bool = true) -> Dictionary:
	return play_world_event(kind, pos, surface, left_foot)

## --- Reverb zones + adaptive music (Patrick 2026-12-22) ---

## Find-or-create the shared interior reverb on its bus. Short
## boxy tail: small room, heavy damping, dry stays 1 so the
## direct sound never loses punch; only wet moves.
func _ensure_reverb() -> void:
	ensure_buses()
	if _reverb_fx != null:
		return
	var bus := AudioServer.get_bus_index(BUS_REVERB)
	if bus < 0:
		return
	for i in AudioServer.get_bus_effect_count(bus):
		var fx := AudioServer.get_bus_effect(bus, i)
		if fx is AudioEffectReverb:
			_reverb_fx = fx
			return
	_reverb_fx = AudioEffectReverb.new()
	_reverb_fx.room_size = 0.38
	_reverb_fx.damping = 0.62
	_reverb_fx.spread = 0.7
	_reverb_fx.dry = 1.0
	_reverb_fx.wet = _reverb_wet
	_reverb_fx.predelay_msec = 18.0
	_reverb_fx.predelay_feedback = 0.25
	AudioServer.add_bus_effect(bus, _reverb_fx)

## Arena registers each interior Area3D volume (warehouse hall,
## container tunnel). Centre/half-extents are captured in world
## space; the listener test is a cheap AABB check, no physics.
func register_reverb_zone(area: Area3D, centre: Vector3,
		half_extents: Vector3) -> void:
	_ensure_reverb()
	_reverb_zones.append({"area": area, "centre": centre,
		"half": half_extents})
	set_process(true)

func clear_reverb_zones() -> void:
	_reverb_zones.clear()
	reverb_interior = false

func reverb_zone_count() -> int:
	return _reverb_zones.size()

## Pure listener-in-zone test (tests measure): inside any
## registered interior volume?
static func point_in_zones(pos: Vector3, zones: Array) -> bool:
	for z in zones:
		var c: Vector3 = z["centre"]
		var h: Vector3 = z["half"]
		if absf(pos.x - c.x) <= h.x and absf(pos.y - c.y) <= h.y \
				and absf(pos.z - c.z) <= h.z:
			return true
	return false

func reverb_wet() -> float:
	return _reverb_wet

## Heat input: shots fired/taken nearby, hits, damage. Target
## jumps, actual heat eases toward it (attack ~2-3 s), then
## decays to calm over ~5-8 s once inputs stop.
func add_combat_heat(amount: float) -> void:
	_heat_target = clampf(maxf(_heat_target,
		combat_heat + amount), 0.0, 1.0)
	set_process(true)

## Layer weights at a heat value (pure; tests measure): calm
## fades out by mid heat, tense peaks at mid, intense takes
## over past mid. Weights always sum to ~1.
static func music_layer_weights(heat: float) -> Vector3:
	var h := clampf(heat, 0.0, 1.0)
	return Vector3(clampf(1.0 - 2.0 * h, 0.0, 1.0),
		1.0 - absf(2.0 * h - 1.0), clampf(2.0 * h - 1.0, 0.0, 1.0))

static func music_layer_db(heat: float, layer: int) -> float:
	var w := music_layer_weights(heat)
	var weight: float = w.x if layer <= 0 else (w.y if layer == 1 else w.z)
	if weight <= 0.001:
		return -60.0
	return MUSIC_BASE_DB + linear_to_db(weight)

## One feel tick: reverb wet toward listener zone, heat toward
## target then decay, music layer gains, enemy proximity scan
## (4x/s, combatants group, teammates excluded).
func advance_feel(delta: float) -> void:
	if listener_node != null and not _reverb_zones.is_empty():
		reverb_interior = point_in_zones(
			listener_node.global_position, _reverb_zones)
	var wet_target := REVERB_WET_INTERIOR if reverb_interior \
		else REVERB_WET_EXTERIOR
	_reverb_wet = move_toward(_reverb_wet, wet_target,
		REVERB_BLEND_PER_S * delta * REVERB_WET_INTERIOR)
	if _reverb_fx != null and _reverb_wet != _last_reverb_wet:
		_last_reverb_wet = _reverb_wet
		_reverb_fx.wet = _reverb_wet
	_proximity_timer -= delta
	if _proximity_timer <= 0.0:
		_proximity_timer = 0.25
		_scan_enemy_proximity()
	if combat_heat < _heat_target:
		combat_heat = minf(_heat_target,
			combat_heat + MUSIC_HEAT_ATTACK_PER_S * delta)
	else:
		_heat_target = maxf(0.0,
			_heat_target - MUSIC_HEAT_DECAY_PER_S * delta)
		combat_heat = maxf(_heat_target,
			combat_heat - MUSIC_HEAT_DECAY_PER_S * delta)
	if combat_heat != _last_music_heat:
		_last_music_heat = combat_heat
		for i in _music_players.size():
			_music_players[i].volume_db = music_layer_db(combat_heat, i)

func _scan_enemy_proximity() -> void:
	nearest_enemy_m = 999.0
	if listener_node == null or not is_inside_tree():
		return
	var lp := listener_node.global_position
	for node in get_tree().get_nodes_in_group("combatants"):
		var c := node as Node3D
		if c == null or bool(c.get("is_local_player")):
			continue
		var d := lp.distance_to(c.global_position)
		if d < nearest_enemy_m:
			nearest_enemy_m = d
	# A close enemy is tension even before a shot: floor the
	# target, never snap heat itself.
	if nearest_enemy_m < 6.0:
		_heat_target = maxf(_heat_target, 0.65)
	elif nearest_enemy_m < 12.0:
		_heat_target = maxf(_heat_target, 0.4)

## Start the three synced loops together (calm audible, others
## silent until heat rises). Silence rule: state/players are
## built headless for tests, play() only on a real device.
func start_combat_music() -> void:
	if _music_running:
		return
	_music_running = true
	if _music_players.is_empty():
		for layer in 3:
			var p := AudioStreamPlayer.new()
			p.bus = BUS_MUSIC
			p.volume_db = music_layer_db(0.0, layer)
			add_child(p)
			_music_players.append(p)
	if _music_streams.is_empty():
		for layer in 3:
			_music_streams.append(_make_music_layer(layer))
	for i in 3:
		_music_players[i].stream = _music_streams[i]
		if not _audio_disabled:
			_music_players[i].play()
	set_process(true)

func stop_combat_music() -> void:
	_music_running = false
	combat_heat = 0.0
	_heat_target = 0.0
	for p in _music_players:
		p.stop()

func music_running() -> bool:
	return _music_running

## Original synth loops, one progression (Am-F-C-G, 2 s/bar):
## calm = soft pad, tense = pad + low pulse, intense = pulse +
## driving arp + kick/hat noise. Same length/tempo = synced.
static func _make_music_layer(layer: int) -> AudioStreamWAV:
	var rate := 22050
	var frames := int(rate * MUSIC_LOOP_S)
	var data := PackedByteArray()
	data.resize(frames * 2)
	var roots := [110.0, 87.31, 130.81, 98.0] # A2 F2 C3 G2
	var rng := RandomNumberGenerator.new()
	rng.seed = 31337 + layer
	var lp := 0.0
	for i in frames:
		var t := float(i) / rate
		var bar := int(t / 2.0) % 4
		var root: float = roots[bar]
		var bar_t := fmod(t, 2.0)
		var env := sin(PI * clampf(bar_t / 2.0, 0.0, 1.0))
		var pad := (sin(TAU * root * 2.0 * t)
			+ sin(TAU * root * 3.0 * t) * 0.5
			+ sin(TAU * root * 4.0 * t) * 0.3) * 0.16 * env
		var v := pad
		if layer >= 1:
			var beat := fmod(t, 0.5)
			v += sin(TAU * root * t) * exp(-beat * 9.0) * 0.30
			v += sin(TAU * root * 6.0 * t) * 0.05 * env
		if layer >= 2:
			var step := int(t / 0.25) % 8
			var arp_mult: float = [4.0, 6.0, 8.0, 6.0, 4.0, 6.0, 8.0, 12.0][step]
			var step_t := fmod(t, 0.25)
			v += sin(TAU * root * arp_mult * t) \
				* exp(-step_t * 14.0) * 0.14
			var kick_t := fmod(t, 0.5)
			v += sin(TAU * 55.0 * t) * exp(-kick_t * 22.0) * 0.35
			lp = lp * 0.6 + rng.randf_range(-1.0, 1.0) * 0.4
			var hat_t := fmod(t + 0.25, 0.5)
			v += lp * exp(-hat_t * 60.0) * 0.10
		# Loop seam fade (50 ms) so layers cycle click-free.
		var seam := clampf(minf(t, MUSIC_LOOP_S - t) / 0.05, 0.0, 1.0)
		data.encode_s16(i * 2,
			int(clampf(v * seam, -1.0, 1.0) * 32767.0))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = rate
	stream.stereo = false
	stream.data = data
	stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	stream.loop_begin = 0
	stream.loop_end = frames
	return stream


## --- Flagship wave (Patrick 2026-12-22): map ambience, medals,
## breathing/exertion loops. Real CC0 layered recordings; see
## audio/README.md. Ambience loops are stereo beds under combat
## music; medal tier picks the stinger ladder; breath loops are
## one shared player so states never stack.
const AMBIENCE_PATHS := {
	"container_yard": "res://audio/ambience_container_yard.ogg",
	"dry_dock": "res://audio/ambience_dry_dock.ogg",
	"lobby": "res://audio/ambience_lobby.ogg",
}
var _ambience_streams: Dictionary = {}
var _breath_player: AudioStreamPlayer = null
var _breath_kind := ""
var breath_start_count := 0 # tests/diagnostics: logical loop starts
var last_medal_tier := -1

func start_ambient_for(map_key: String) -> void:
	start_combat_music()
	var path: String = AMBIENCE_PATHS.get(map_key, AMBIENT_PATH)
	if not _ambience_streams.has(map_key):
		var s := _load_one(path)
		if s is AudioStreamOggVorbis:
			(s as AudioStreamOggVorbis).loop = true
		_ambience_streams[map_key] = s
	var stream: AudioStream = _ambience_streams[map_key]
	if stream == null:
		stream = _ambient_stream
	if _audio_disabled or stream == null or _ambient_player == null:
		return
	if _ambient_player.playing and _ambient_player.stream == stream:
		return
	_ambient_player.stream = stream
	_ambient_player.volume_db = -16.0
	_ambient_player.play()

## Medal stinger by tier (0 common .. 2+ rare): ladder files,
## Voice bus so gunfire duck never buries the reward.
func play_medal(tier: int) -> void:
	last_medal_tier = tier
	var kind := "medal_stinger" if tier <= 0 else \
		("medal_stinger_2" if tier == 1 else "medal_rare_stinger")
	play_action(kind, -6.0)

## Breathing/exertion state loop: sprint/hurt/ads/downed/none.
## Real recorded breathing (CC0), quiet, SFX bus (reverb applies).
func set_breath(kind: String) -> void:
	if kind == _breath_kind:
		return
	_breath_kind = kind
	if kind != "":
		breath_start_count += 1
	last_action = "breath_" + kind if kind != "" else last_action
	if _breath_player == null:
		_breath_player = _make_2d_player(-18.0, BUS_SFX)
	if kind == "" or _audio_disabled:
		_breath_player.stop()
		return
	var path: String = {"sprint": "res://audio/breath_sprint_loop.ogg",
		"hurt": "res://audio/breath_hurt.ogg",
		"ads": "res://audio/breath_ads_hold.ogg",
		"downed": "res://audio/downed_loop.ogg"}.get(kind, "")
	if path == "":
		_breath_player.stop()
		return
	var s := _load_one(path)
	if s is AudioStreamOggVorbis:
		(s as AudioStreamOggVorbis).loop = true
	if s == null:
		return
	_breath_player.stream = s
	_breath_player.volume_db = -20.0 if kind == "ads" else -16.0
	_breath_player.play()

func breath_kind() -> String:
	return _breath_kind

## Gameplay hook (main.gd _process, every frame): priority
## dead > downed > ADS hold > sprint exertion > silence.
## set_breath() early-returns on the same kind, so per-frame
## calls never double-start the loop.
func update_breath_from_state(sprinting: bool, ads: bool,
		dead: bool, downed: bool) -> void:
	if dead:
		set_breath("")
	elif downed:
		set_breath("downed")
	elif ads:
		set_breath("ads")
	elif sprinting:
		set_breath("sprint")
	else:
		set_breath("")


func _make_2d_player(volume_db: float, bus: String = BUS_SFX) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.bus = bus
	p.volume_db = volume_db
	add_child(p)
	return p
