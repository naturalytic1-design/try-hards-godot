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
