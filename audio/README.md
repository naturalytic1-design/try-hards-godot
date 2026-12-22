# Audio — Try Hards

All audio ships inside the game build and is played through
`scripts/audio_manager.gd` (`class_name TryHardsAudioManager`, autoload
name `AudioManager`). In the editor, headless, or on a dedicated server
every `play_*` function is a no-op.

## Mixkit base sounds

The base sounds are Mixkit sound effects under the **Mixkit Sound
Effects Free License** (https://mixkit.co/license/): free for commercial
and non-commercial projects, including video games, with no attribution
required. The licence forbids redistributing a sound on its own (as
stock, in a tool/template, or with source files) and forbids registering
the sounds with a rights-management service (e.g. YouTube Content ID);
shipping them inside the game build is the permitted use.

| File | Mixkit item | Mixkit ID | Used for |
|---|---|---|---|
| `shot.ogg` | "Game gun shot" | 1662 | Base gunshot (`play_shot`) |
| `footstep_a.ogg` | "Grass step" | 1920 | Footstep variant A |
| `footstep_b.ogg` | "Heavy grass step" | 1922 | Footstep variant B |
| `reload.ogg` | "Shotgun pump" | 1659 | Base reload (`play_reload`) |
| `hit.ogg` | "Video game retro click" | 237 | Hitmarker tick (`play_hit`) |
| `ui_click.ogg` | "Select click" | 1109 | UI buttons (`play_ui_click`) |
| `match_start.ogg` | "Warfare horn" | 2289 | Match-start stinger |
| `match_end.ogg` | "Huge crowd cheering victory" | 462 | Match-end stinger |
| `ambient.ogg` | "Tactical drone ambience" | 2744 | Looping arena drone |

Source files are the items' own preview downloads from
`https://assets.mixkit.co/active_storage/sfx/<id>/<id>-preview.mp3`,
converted with ffmpeg (trim and fade only, mono OGG Vorbis). Pitch
variation happens at runtime in `audio_manager.gd`; the ambient loop is
enabled at runtime (`AudioStreamOggVorbis.loop = true`).

## Per-gun gunshots — Free Firearm Sound Library (CC0)

Gunshots are real firearm recordings, one specific sound per gun, from
**The Free Firearm Sound Library** by Ben Jaszczak, Brian Nelson, Kevin
Heras and Matthew Nanney (Still North Media), **CC0 1.0**:
https://opengameart.org/content/the-free-firearm-sound-library

Prepared SFX takes excerpted as single shots (mono, loudness-normalised,
tail fade); each `_far` file is the same take low-passed for
distant/world playback:

- `fire_ak47.ogg` = AK-47 take C_29P
- `fire_colt1911.ogg` = 1911 take A_42P
- `fire_glock.ogg` = Walther PPQ take X_31P (9mm striker pistol,
  Glock-class)
- `fire_mp5.ogg` = Carl Gustav M45 take G_24P (9mm SMG, MP5-class, one
  round cut from a burst)

## Foley, UI and feedback — Kenney (CC0)

From **Kenney** (kenney.nl) **Impact Sounds** and **Interface Sounds**,
**CC0 1.0**, converted to mono 44.1 kHz OGG Vorbis:

- Surface footsteps: `step_concrete_a|b`, `step_grass_a|b`,
  `step_wood_a|b`, `step_carpet_a|b`
- Movement foley: `slide`, `land_soft`, `land_hard`, `dive_land`,
  `mantle`
- Hit feedback: `hit_body`, `hit_head`, `damage_taken`, `casing`,
  `dry_fire`, `kill_confirm`
- UI: `ui_confirm`, `ui_select`, `ui_back` (plus the Mixkit `ui_click`)
- Per-gun reloads `reload_ak47`, `reload_mp5`, `reload_glock`,
  `reload_colt1911`: sequences layered from Kenney impact/interface
  sounds at gun-specific mag-out/mag-in/rack timings

## Shotguns — original synthesis

`fire_pump_shotgun`, `fire_mag_shotgun`, `fire_semi_shotgun` (plus
`_far` variants), their `reload_*_shotgun` sequences, `pump_rack`
and `shell_insert` are original layered synthesis (noise burst,
body thump and mechanical clicks at per-gun timings), mono 32 kHz
OGG Vorbis, with no third-party recording.

## Bullet impacts — original synthesis

`impact_metal_a|b`, `impact_concrete_a|b`, `impact_wood_a|b`,
`impact_dirt_a|b` and `ricochet_a|b` are original layered synthesis
(crack plus material resonance/debris grains; ricochet is a descending
metallic chirp) with no third-party recording. Playback is positional,
selected by the struck surface, with sound-travel delay and
air-absorption low-pass in `audio_manager.gd`.

## Announcer, suppressed, UI error, metal/dirt/sand steps — original synthesis

Added 2026-12-21 (CODM audio audit), all original synthesis with
no third-party recording or sample, generated in code
(`scripts/audio_manager.gd`) or by `tools/gen_footstep_synth.py`:

- `step_metal_a|b`, `step_dirt_a|b`, `step_sand_a|b`: material
  footsteps (metal ring partials, dirt gravel grains, sand hiss),
  mono 44.1 kHz OGG Vorbis, ~6 KB each. Every canonical surface
  now has its own pair.
- Announcer motifs (`play_announcer`): radio squelch + tonal call
  signs for first blood / double / triple / quad kill, rampage,
  unstoppable, countdown, victory/defeat. No spoken lines, none
  faked. Priority queue; Music/SFX duck under a call.
- Suppressed shot (`suppressed_stream`): low-passed gas thwip +
  mechanical click, own gun and world playback.
- UI denied buzz (`play_ui("error")`); UI voices are a
  deterministic-pitch pool on the Voice bus.

Distant world gunfire also gained sound-travel delay,
air-absorption low-pass by range, and priority voice stealing
(gunfire outranks footsteps in the shared world pool).

## Manager API

`scripts/audio_manager.gd` is the `AudioManager` autoload. Main entry
points: `play_shot()`, `play_shot_gun()`, `play_reload()`,
`play_reload_gun()`, `play_footstep()`, `play_footstep_local()`,
`play_hit()`, `play_hit_variant()`, `play_damage_taken()`,
`play_bullet_impact()`, `play_action()`, `play_ui_click()`,
`play_match_start()`, `play_match_end()`, `start_ambient()`,
`stop_ambient()`, `set_master_volume()`, `set_muted()`, plus
`is_audio_disabled()`, `streams_loaded()`, `get_master_volume()` and
`is_muted()`.

Tests: `test/test_audio.gd`, `test/test_audio_duck_occlusion.gd`,
`test/test_audio_announcer_world.gd`, `test/test_footstep_surface.gd`.

## Flagship wave — 2026-12-22 (Patrick: everything flagship)

190 OGGs, ~4.3 MB. Synth shotguns/impacts/metal-dirt-sand steps/
suppressed/UI-error/heartbeat/near-miss/equipment replaced with
layered real CC0 recordings (body+mech+tail composites, loudness-
normalised, true-peak ceiling, mono 44.1 kHz q5; ambience stereo
loops). Sources all CC0 1.0 verified on source page or bundled
License.txt: Free Firearm Sound Library (OpenGameArt), Kenney
(Impact/Interface/UI Audio/Digital/Sci-fi/RPG/Music Jingles/
Voiceover), OpenGameArt CC0 packs (rubberduck, qubodup, bart,
zer0_sol, HaelDB, Fantozzi, TinyWorlds, mikeask, primbal and
others), Freesound CC0 previews (suppressed FNX .45 + Osprey).
Rejected after licence check: CC-BY/CC-BY-SA/GPL packs, paid itch
packs, Mixkit for new material.

New: distinct fire/far/reload for sniper (Tikka .30-06), marksman
(SKS), LMG, bullpup SMG (no longer AK/MP5 aliases); re-layered
AK/MP5/Glock/1911 + all three shotguns; real suppressed shot;
4 footstep variants × 8 surfaces (incl. gravel; metal/dirt/sand
now real); glass impacts; real ricochet/casing substitutes
(layered real metal, labelled substitutes — no CC0 literal found);
map ambience loops (container yard / dry dock / lobby); medal
stinger ladder; breathing/exertion loops (real recorded breathing);
ADS/equip/swap/holster/inspect/fire-mode/bolt mech; melee,
grenade pin/throw/bounce/cook, frag/flash/smoke/stun; armour
plate insert/break, pickups, revive, death/hurt gear; full UI set
(hover/open/close/toggle/deploy/error), killfeed/score/xp ticks,
objective/streak/UAV/announcer cues.

Honest gaps: mag/semi shotguns differentiated by EQ/mech (FFSL
12-gauges are pump/bolt); no CC0 belt-fed LMG/bullpup shot (layered
substitutes); no CC0 supersonic crack or UAV voice line; breathing
and voice picks need a human listen pass on device. Mix: gun pool
-7 dB for -14 LUFS masters, synth transient layer dropped to
-20 dB (layered attack carries), existing ducking (gunfire/hit/
announcer) and listener reverb unchanged and composing.

## Character hit sounds — 2026-12-22 (Patrick: hated the old one)

Old `hit.ogg`/`hit_body.ogg` were the same Mixkit retro click
(identical MD5) — replaced. Clean-room mechanism only (short dry
tick layered over impact, as flagship shooters do); every recording
CC0, no copied game audio:

- `hit.ogg` tick: Kenney Interface `click_004` + `select_008`
  (CC0), 0.09 s, head tick pitched up / armour tick down at runtime.
- `hit_body_a|b` flesh thud: qubodup *Impact* meat01/02 + *Punch*
  05/01 (OpenGameArt, CC0) over Kenney `impactPunch_medium`.
- `hit_head_a|b`: qubodup wood crack + meat + punch + Kenney
  `impactMetal_light` tick — brighter/shorter than flesh.
- `hit_armour_a|b`: Kenney `impactPlate_medium` + qubodup metal +
  Kenney metal-light clang + muffled punch/meat behind plate.
- `armour_plate_break`: Kenney plate-heavy + glass-medium crackle
  (two cracks) + qubodup wood/metal — cracked ceramic plate.
  Now wired: shooter hears it on the hit that empties a plate,
  victim hears it when own armour empties (was never played).
- `kill_confirm`: Kenney Music Jingles `jingles_HIT00` +
  Interface `confirmation_003` + soft thump.

Zone wiring: head crack > armour plate > flesh (neck/limbs flesh
pitched brighter); two takes alternate per kind. QA spectral:
peak −1.4…−3.3 dB, 0 clipping, DC <0.001, onset ≤1 ms; body
centroid ~1.3–1.4 kHz, head ~2.3 kHz, armour ~0.9–2.0 kHz,
tick ~10 kHz. Phone listen still final judge.

## Warzone-trait remix — 2026-12-22 (Task B, clean-room)

Spectral audit vs documented Warzone/CoD traits (Classic
hitmarkers higher/crisper than Modern; armour crack distinct
from flesh; gun = crack transient + body + mech + tail).
No Warzone audio downloaded or copied — `tools/remix_wz_audio.py`
re-mixes the repo's own CC0 composites from rev `a109867` with
EQ/envelope/trim plus original seeded synth crack layers.
Before → after (duration / centroid / peak-time / tail>300 ms):

- Patrick correction same day: hit must be wet flesh 'possh',
  NOT a tick click. Click source buried −20 dB under an
  original possh layer (band-swept noise splat + squelch
  wobble + pitch-drop thump + droplet grains); tap `hit` is
  now a 75 ms mini-possh (centroid 10.0 → 1.43 kHz, air
  90% → 3%), runtime downplayed −13 → −18 dB.
- flesh `hit_body_a|b`: possh foreground (−2.5 dB layer over
  CC0 meat/punch), 297 → 227 ms, centroid ~1.0–1.2 kHz,
  low-mid wet thud; runtime −5 → −4 dB.
- head `hit_head_a|b`: possh base brighter + crack,
  257 → 192 ms, centroid ~2.4 kHz, shorter than flesh.
  Armour keeps a muffled possh base behind the plate crack.
- Preview: `out/hit-possh-preview.mp3` (34 KB, body×2 /
  head / armour / plate-break spaced 0.8 s).
- armour `hit_armour_a|b`: take A was 897 Hz/68% sub (thump),
  B 1.96 kHz → both ~3.6–3.7 kHz, sub ≤4%, 202 ms, crack
  transient at t=0; runtime −4 → −2.5 dB (crack RMS ~5 dB
  under flesh).
- `armour_plate_break`: 547 ms, peak at 14.5 ms, 844 Hz →
  357 ms, peak 3.3 ms, 1.87 kHz, crack + 2 crackles.
- guns near (11): head silence 3.5–5 ms → 0, baked crack
  layer + attack shaping (AK peak 21 → 9 ms, Colt 141 → 5 ms),
  tails tapered (AK energy >300 ms 3.0% → 0.3%, pump shotgun
  66% → 5%, LMG air hiss 66% → 7%), durations 0.60–1.00 s,
  peaks normalised −1.4 dB. Far guns capped 0.95 s (sniper
  1.15 s), peaks −6 dB (were −3.4…−9 dB).
- Runtime synth transient: low-pass-only dull noise at −20 dB
  → high-pass snap + body at −15 dB.

Phone listen still final judge.

## Death body fall + breathing wiring — 2026-12-22 (owed fix)

`death_body_fall.ogg` was registered but never played, and the
breathing loops had no gameplay caller. Now: victim hears it
locally via `register_local_death()` (breathing stops), nearby
players hear it positionally (bot + remote-player death,
`SOUND_RADII` 22 m), and `update_breath_from_state()` runs from
`main.gd._process` (dead > downed > ADS > sprint > silence,
same-kind no-op so no double-start).

The file itself was enhanced in place with
`tools/enhance_death_body_fall.py`: the existing CC0 composite
(from rev `b2b0b68`) plus an original seeded synthesized
body-knock layer (damped 170/255/430/640 Hz resonances +
150–800 Hz band-limited noise thump; main knock at the ~4 ms
impact, softer settle knock at 0.30 s), peak-normalized.
Measured on the written file: duration 0.944 s, peak
−0.86 → −1.14 dBFS, 150–800 Hz energy 26.2% → 48.6%
(0–60 Hz 27.3% → 17.7%, 60–150 Hz 27.0% → 20.7%) so the fall
reads on phone speakers instead of sub-only. No external audio
added; an unknown-provenance preview was deliberately not
imported. Phone listen still final judge.
