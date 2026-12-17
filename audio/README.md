# Audio — Try Hards (Sound stream, BUILD 8)

All sounds are Mixkit sound effects under the **Mixkit Sound Effects Free
License**: free for commercial and non-commercial projects, including video
games, no attribution required. The licence forbids redistributing a sound
on its own (as stock, in a tool/template, or with source files) and forbids
registering the sounds with a rights-management service (e.g. YouTube
Content ID). Shipping them inside the game build is the permitted use.
Licence page: https://mixkit.co/license/ — "Sound Effects Free License".
Full record in the repo-root `SOURCES.md` (Audio section).

Do NOT copy CODM / LWRP / Warzone audio. Every file below is either a
Mixkit download or was derived from one with ffmpeg (trim/fade only).

## Files (all OGG Vorbis, mono, 22050 Hz — ~185 KB total)

| File | Mixkit item | Mixkit ID | Length | Used for |
|---|---|---|---|---|
| `shot.ogg` | "Game gun shot" | 1662 | 0.36 s | AK gunshot (`play_shot`) |
| `footstep_a.ogg` | "Grass step" | 1920 | 0.45 s | Footstep variant A |
| `footstep_b.ogg` | "Heavy grass step" | 1922 | 0.48 s | Footstep variant B |
| `reload.ogg` | "Shotgun pump" | 1659 | 0.29 s | Reload (`play_reload`) |
| `hit.ogg` | "Video game retro click" | 237 | 0.18 s | Hitmarker tick (`play_hit`) |
| `ui_click.ogg` | "Select click" | 1109 | 0.30 s | UI buttons (`play_ui_click`) |
| `match_start.ogg` | "Warfare horn" | 2289 | 4.95 s | Match-start stinger |
| `match_end.ogg` | "Huge crowd cheering victory" | 462 | 6.00 s | Match-end stinger |
| `ambient.ogg` | "Tactical drone ambience" | 2744 | 30.0 s | Looping arena drone, -18 dB |

Preview downloads came from
`https://assets.mixkit.co/active_storage/sfx/<id>/<id>-preview.mp3`
(the item's own preview file on mixkit.co). Conversions were trim/fade
only (ffmpeg `atrim` + `afade`); no pitch, EQ or mixing was baked in —
pitch variation happens at runtime in `audio_manager.gd`. The ambient
loop is enabled at runtime (`AudioStreamOggVorbis.loop = true`), not
baked into the file.

### Per-gun / per-action sounds (2026-12-17, Patrick: sound/hit/body feel)

Gunshots are REAL firearm recordings, one specific sound per gun, from
**The Free Firearm Sound Library** by Ben Jaszczak, Brian Nelson, Kevin
Heras and Matthew Nanney (Still North Media), **CC0 1.0** (no rights
reserved, commercial use, credit given here anyway):
https://opengameart.org/content/the-free-firearm-sound-library
Prepared SFX takes excerpted (single shot, mono, loudness-normalised,
tail fade; `_far` = same take low-passed for distant/world playback):
`fire_ak47.ogg` = AK-47 C_29P; `fire_colt1911.ogg` = 1911 A_42P;
`fire_glock.ogg` = Walther PPQ X_31P (9mm striker pistol, Glock-class —
no Glock recording exists in the library, not represented as one);
`fire_mp5.ogg` = Carl Gustav M45 G_24P (9mm SMG, MP5-class, one round
cut from a burst — not represented as an MP5 recording).

Foley/UI/feedback from **Kenney** (kenney.nl) **Impact Sounds** +
**Interface Sounds**, **CC0 1.0**, credit given anyway:
surface footsteps (`step_concrete/grass/wood/carpet_a|b` =
footstep_<surface>_000/002), `slide` (footstep_snow_000 pitched down),
`land_soft/hard`, `dive_land` (impactSoft), `mantle`
(footstep_carpet_003), `hit_body/head` (impactPunch), `damage_taken`
(impactPunch_heavy low-passed), `casing` (impactTin), `dry_fire`
(interface click_001), `kill_confirm`/`ui_confirm` (confirmation),
`ui_select` (select_001), `ui_back` (back_001). Per-gun reloads
(`reload_ak47/mp5/glock/colt1911`) are sequences layered from Kenney
impactMetal/impactTin/interface click/close/toggle at gun-specific
mag-out/mag-in/rack timings. All converted mono 44.1 kHz OGG Vorbis.

Bullet impacts by struck area (2026-12-17): `impact_metal/concrete/
wood/dirt_a|b` + `ricochet_a|b` are original layered synthesis
(crack + material resonance/debris grains; ricochet = descending
metallic chirp), no third-party recording. Arena bodies carry a
`surface` meta (containers/barrels metal, crates wood, floor/walls/
barriers concrete); grazing hits on metal/concrete can ricochet,
and playback is positional with sound-travel delay (distance/343)
plus air-absorption low-pass.

## Manager

`scripts/audio_manager.gd` — `class_name TryHardsAudioManager`. The
rebuild lead adds it as an autoload named `AudioManager` in
`project.godot`, then every call below is `AudioManager.<fn>()`.

Functions: `play_shot()`, `play_footstep(world_pos: Vector3)`,
`play_footstep_local()`, `play_reload()`, `play_hit(killed: bool)`,
`play_ui_click()`, `play_match_start()`, `play_match_end()`,
`start_ambient()`, `stop_ambient()`, `set_master_volume(v: float)`,
`set_muted(b: bool)`, plus `is_audio_disabled()`, `streams_loaded()`,
`get_master_volume()`, `is_muted()`.

Silence rule: in the editor, headless, or on a dedicated server every
`play_*` is a no-op — no audio ever plays on the dev machine.

## Integration — exact call sites for the rebuild lead

| Sound | File | Function | One line to add |
|---|---|---|---|
| Gunshot | `scripts/player_combat.gd` | `try_fire()` | after `fired.emit()`: `AudioManager.play_shot()` |
| Hitmarker | `scripts/player_combat.gd` | `_fire_hitscan()` | after `hit_confirmed.emit(dmg, head, killed)`: `AudioManager.play_hit(killed)` — also in `_register_dummy_hit()` after its `hit_confirmed.emit(0.0, false, false)` (dummy hits still tick, `killed=false`); `register_grenade_hit()` already emits `hit_confirmed`, same line applies |
| Reload | `scripts/player_combat.gd` | `start_reload()` | first line: `AudioManager.play_reload()` |
| Footsteps (local) | `scripts/player_movement.gd` | — no step signal exists yet | Lead adds one step emit on the bob cycle, then: `AudioManager.play_footstep_local()` |
| Footsteps (enemy) | `scripts/bot_controller.gd` | — no step signal exists yet | Lead adds one step emit on the bot's walk cycle, then: `AudioManager.play_footstep(global_position)` (3D positional — louder when close, silent past 30 m) |
| UI click | `scripts/menu_controller.gd` | `on_play_pressed`, `_on_host_pressed`, `_on_join_pressed`, `_on_settings_pressed`, `resume_game`, `_on_pause_settings_pressed`, `quit_to_menu` | first line of each handler: `AudioManager.play_ui_click()` |
| UI click | `scripts/touch_ui.gd` | pause / knife / reload / weapon-swap button handlers | in each `pressed.connect` lambda: `AudioManager.play_ui_click()` |
| Match start | `scripts/match_controller.gd` | `start_match()` | after `match_started.emit()`: `AudioManager.play_match_start()` |
| Match end | `scripts/match_controller.gd` | `_end_match()` | after `match_ended.emit(...)`: `AudioManager.play_match_end()` |
| Ambient start | `scripts/main.gd` | `_ready()` | after the arena is built: `AudioManager.start_ambient()` |
| Ambient stop | `scripts/match_controller.gd` | `quit_to_home()` | `AudioManager.stop_ambient()` |
| Volume / mute | settings screen (UI stream) | — | `TryHardsSettings.apply_volume()` already drives the Master bus and persists the value; `AudioManager.set_master_volume(v)` / `AudioManager.set_muted(b)` do the identical bus writes if the panel prefers calling the manager. Mute has no persistence field yet — if the panel adds one, it should call `set_muted()` on load. |

## Tests

`test/test_audio.gd` (GUT): every sound loads, no audio plays in
headless/editor, volume/mute setters write the Master bus, ambient
loops, all files are small. Run with the repo's GUT command (see
`tools/check_round3.sh`).
