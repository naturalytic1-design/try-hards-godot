# Cut-plate icon system (2026-12-22)

Patrick: flagship, unique SVG icon shapes — not generic. Reference
sheet generated first (`~/workspace/ui-icons-dec22/refs/`), then every
shape drawn original in code (`tools/gen_ui_icons.py` regenerates the
whole set; edit shapes there, never hand-edit one SVG).

## Audit of what was there (main d9388ae)

16 icons, two viewBoxes (100 and 128), three quality tiers:
- HUD nine (fire/ads/jump/crouch/slide/sprint/knife/nades/reload/swap)
  were decent silhouettes but rounded-rect stick figures.
- Menu six (avatar/gear/loadout/play/target/wifi) were stock-generic:
  plain person, 8-spoke line gear, play triangle, concentric target,
  wifi arcs.
- The six game modes had NO icons: menu reused `target` for
  FFA/TDM/Kill Confirmed, `ads` for Hardpoint/Domination, `knife`
  for Gun Game — indistinguishable at a glance.
- No weapon-class, settings-page, armour, ammo, UAV or medal icons
  at all; medals/armour/guns were drawn ad hoc in reward_hud /
  pickup_list code.

## The set: 64 icons, one language

White silhouette + ONE hot-orange (`#ff4d00`) wedge/cut per icon,
chamfered angular plates (matches ui_kit card skew), chunky shapes
verified readable at 40 px on the contact sheet
(`~/workspace/ui-icons-dec22/contact_sheet_v3.png`, corner minis).
Uniform `viewBox 0 0 128 128`, palette-locked (no yellow/green —
test-enforced).

- HUD (names unchanged, touch_ui wiring untouched): fire (broken
  4-arc ring, diamond core), ads (full scope + turrets), jump,
  crouch, slide, sprint, knife, nades, reload, swap (rifle/pistol
  pair), plus avatar/gear/loadout/play/target/wifi redrawn.
- Weapon classes: class_ar / class_smg / class_shotgun /
  class_sniper / class_marksman / class_lmg / class_pistol —
  told apart by stock, mag, barrel, scope, pump, belt box, bipod.
- Modes: mode_ffa / mode_tdm / mode_hardpoint / mode_domination /
  mode_kill_confirmed / mode_gun_game / mode_training / mode_lan.
- Settings pages: gear (MAIN) + set_sens / set_gyro / set_gfx /
  set_controls / set_profiles / set_hud / set_audio / set_log.
- Status: armour, ammo, uav, uav_advanced, health, xp.
- Medals: all 19 RewardLayer ids (`medal_<id>`); rapid kills count
  rounds (2–5), streak tiers count chevrons (2–6), nuclear is the
  atom, first_blood the drop, headshot the reticle helmet.

Two intentional aliases (same object, same glyph): mode_lan = wifi
handsets; medal_kill_confirmed = mode_kill_confirmed dog tag.

## Integration (ui_kit.gd, additive only)

Screens ask by name, never by path:

```gdscript
TryHardsUiKit.icon_texture("uav")
TryHardsUiKit.icon_rect(parent, vp, scale, "armour", pos, Vector2(64, 64))
TryHardsUiKit.set_button_icon(btn, TryHardsUiKit.mode_icon_name(mode))
TryHardsUiKit.weapon_class_icon_name("LIGHT MACHINE GUN") # class_lmg
TryHardsUiKit.medal_icon_name(medal_id)                   # medal_*
TryHardsUiKit.settings_icon_name(page_index_or_name)
```

Tint with modulate/`tint`: white takes the tint, the orange wedge
darkens with it. `Color.WHITE` is the full flagship look.

## Suggested wiring for screen owners (not done here — other workers)

- menu_controller mode grid: replace target/ads/knife reuse with
  `mode_icon_name(selected_game_mode)` per card; training/lan cards
  get mode_training / mode_lan.
- reward_hud medal disc: draw `medal_icon_name(id)` inside the disc
  instead of the code-drawn glyphs; streak pill gets uav /
  uav_advanced.
- pickup_list rows: armour/ammo/class_* per row kind.
- settings_panel tabs: `settings_icon_name(page)` beside tab labels.
- loadout/gunsmith class tabs: `weapon_class_icon_name(...)`.

## Tests

`test/test_ui_icons.gd`: registry == SVGs on disk (64), every icon
loads 128×128 with >250 painted px, palette/viewBox lock, shape
distinctness (aliases excepted), every mode/class/page/medal
resolves distinctly, helpers build controls. Existing
`test_hud_icons.gd` still covers the HUD wiring (names unchanged).
