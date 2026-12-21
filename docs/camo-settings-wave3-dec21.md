# Weapon camos + settings completeness — BO6 wave 3, 2026-12-21
Branch `bo6-camo-settings-dec21` off main `d8df2dc`.

## A. Camos
Patrick's rules: matte-black CoD default untouched (pattern 0 = exact
pre-camo material), dark finishes only, **no yellow** (the prestige
metal is deep brushed bronze), clean-room procedural patterns, no
texture assets, no placeholders.

| Camo | Unlock (per-weapon level) | Finish |
|---|---|---|
| MATTE BLACK | 1 | stock black, shader pattern off |
| CARBON WEAVE | 3 | gloss carbon checker + sheen |
| DESERT DUST | 5 | dark tan 3-tone blotch |
| ARCTIC GREY | 8 | muted grey-white blotch |
| CRIMSON STREAK | 12 | black + blood-red streaks, faint glow |
| DEEP BRONZE | 16 | brushed bronze metal (never yellow-gold) |
| OBSIDIAN MASTERY | 20 (max) | animated cyan emissive veins in black stone |

- Unlocks ride existing meta: per-weapon XP/level in
  `TryHardsProgress` (XP from kills/matches — kills-driven, no second
  counter). Each gun unlocks its own finishes. Match-end report
  announces crossings (`camos_unlocked` + unlock list line).
- One shader (`shaders/viewmodel_fov.gdshader`, extended): FPV keeps
  viewmodel-FOV separation, TPV passes `fov <= 1` to disable it.
  Patterns are model-space procedural; baked albedo luminance survives
  as detail shading. Arms/skin/gloves and optic glass are
  material-name filtered and never dressed.
- Applied FPV (BS rig all 17 guns + AK74U + fallbacks, per-kind on
  swap) and TPV (local player's merged TPS gun; material overrides
  are per-instance so bots/remotes stay matte — no fake progression).
- Selection: loadout camo row (swatch = the finish, orange border =
  worn, dim + `LV n` = locked, PRIMARY/SECONDARY target toggle),
  persisted per weapon kind in `LoadoutStore`. Main re-checks unlocks
  at match start — a locked selection falls back to matte.

## B. Settings audit vs CODM
Already present before this wave (verified, not re-added): hip FOV
65–120 + ADS FOV sync, 9 per-scope sensitivities, tap/hold/hybrid
ADS, sprint assist (auto-sprint), damage-number styles, hitmarker
styles, crosshair colour/size/gap/dot/outline/opacity/thickness,
frame-rate caps 30–120, graphics tier manual override + adaptive,
render-res override, gyro depth, HUD editor + profile slots + share
codes, audio split. (Full list: `docs/settings-codm-audit-dec21.md`.)

Genuinely missing, implemented wired + persisted + tested:
1. **Weapon FOV** (SENS page, 55–85, default 69 = shipped framing) —
   gun-only FOV; ADS keeps the −17° magnification step.
2. **Minimap rotation** (HUD page: NORTH-UP / ROTATE) — rotate mode
   turns cover, base tints, sweep, pings, blips and the north marker
   so facing is always up; UAV bearing math stays north-referenced.
   Default north-up is byte-identical to before.
3. **Layout presets** (PROFILES page: STANDARD / THUMB 2F / CLAW 3F /
   PRO 4F) — finger-count arrangements of the existing buttons;
   claw/pro enable left FIRE. Applying replaces the custom layout
   (profile slots are the recovery path; HUD editor still works
   after). STANDARD restores the shipped layout exactly.

New fields ride profile slots + share codes and clamp on load/import.

## Remaining gaps (not faked)
- Bots/remotes wear matte (their progression does not exist; LAN
  camo replication would need snapshot fields — not added blind).
- Per-scope sensitivity keys beyond standard/ads still wait on scope
  attachments (pre-existing, documented in touch_ui.gd).
- Camo pattern scale is uniform across guns; very small pistols show
  fewer blotches than rifles (judged acceptable in renders).

## Verification
- `test/test_camo_settings_wave3.gd` (scoped GUT).
- Renders: `tools/camo_capture_dec21.tscn` → camo grid on the real
  Mega AK, loadout row, SENS/HUD/PROFILES pages, minimap rotation.
