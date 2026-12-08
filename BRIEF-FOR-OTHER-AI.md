# Brief for the other AI working on Try Hards

## What this is

**Try Hards** — a Warzone-style mobile FPS in Godot 4.7.2, Android landscape
ARM64, app id `com.tryhards.game`. Target: runs well on a 2019 low-end phone.
This package is the full game at the latest FPV work (branch `100x/fpv-feel`,
commit `cbf894b`), plus the hands study and this brief.

## Current state

- The FPV showcase video (hands holding the real AK through every movement)
  passed an independent judge's checks, BUT the owner (Patrick) rejected the
  HANDS: they are too small, bare pale mannequin skin with no finger detail,
  one frozen pose for every movement, and the gun sits flat at ~38° instead of
  near-vertical. He called out that the Warzone clips had never actually been
  studied frame by frame.
- That study is now done and in this package:
  `warzone-hands-study/HANDS-STUDY.md` + `warzone-hands-study/frames/key/`
  (Warzone frames vs our frames, measured both ways).

## Your task — the hands rebuild (one thing, nothing else)

Rebuild the viewmodel hands in **Blender first**, per the fix spec in
`warzone-hands-study/HANDS-STUDY.md` §4. In short:

1. Hands ~2.5–3× bigger on screen. Hip targets: right hand ≥ 0.12W × 0.28H,
   centre ≈ (0.50W, 0.72H); left hand ≥ 0.12W × 0.25H on the gun.
   Inspect/reload: left hand ≥ 0.15W × 0.33H. Cleanest lever is moving the
   viewmodel camera closer (gun at hip ≥ 0.30W × 0.48H).
2. Tactical gloves: dark/camo, finger seams, knuckle ridges, visible finger
   separation — 4 fingers wrapped over the top + thumb along the side. No
   more bare pale skin. Sleeve the forearms (dark fabric), entering from the
   bottom corners in a V.
3. Gun framing at hip: bigger, steeper, pointing at the crosshair. Muzzle ≈
   (0.45–0.50W, 0.40–0.45H), just above screen centre. Barrel line THROUGH
   the crosshair (≤5 px off at 720p). Gun near-vertical, 10–20° off vertical.
4. Per-state hand poses — stop reusing one pose: idle/walk hip hold
   (near-vertical); tac-sprint raise (~45°, BOTH hands on the gun, no
   floating forearm); slide (gun low, hands glued to it); ADS (sights
   centred); inspect (gun pulled close, BOTH hands big, 0.15W+ each);
   reload staging (fresh mag OUT to the side at mid-frame height, tilted,
   rounds visible, mag ≥ 0.10W × 0.30H as a readable prop; magazine on
   Child Of, gun → wrist). Reload ANIMATION itself is a later piece — the
   hand POSE is specified now so the rig is built right the first time.
5. Kill the torso blob (grey vest at bottom-centre in every frame). Full
   clearance needs the arms-only rig — do it in this round. Do not present
   the hands as fixed while the blob is still there.
6. Pistol rule (when its turn comes): hands DOMINATE — both hands stacked,
   hands ~4× the gun's width, gun small and centred.

Verify every target ON SCREEN with a rendered frame, never by trusting a
Blender viewport number.

## Rules (non-negotiable)

- **No placeholders, ever.** If the real thing is not ready, say so — do not
  ship a stand-in.
- **Blender first** for cleaning/authoring animations and game art, then into
  Godot; procedural motion layers on top.
- **Clean-room:** study Warzone's feel/placement/mechanisms only. Do NOT copy
  any Warzone/COD assets, models, textures, audio, code or animation motion.
  Our equivalents are rebuilt from our own UAL rig, Cinevva arms and the Mega
  AK (3dassets.dev, CC0 — see `references/` note below and `SOURCES.md`).
- **One thing at a time:** hands only. Do not bundle other fixes (LAN, heat,
  weapon switch, reload animation, icons, audio) into this work.
- **Do not fake a movement** the game does not have. Do not fake a pose.
- The Mega AK stays. The gun models are the 3dassets.dev Mega Weapon Pack
  (CC0) — the real AK, pistol, SMG, shotgun, sniper in `assets/weapons/`.

## Key paths in this package

- `scripts/viewmodel.gd` — the viewmodel (bob/sway/framing) code.
- `scripts/` — player movement, touch UI, weapons, net.
- `assets/weapons/` — Mega AK and other gun models.
- `assets/characters/` — UAL character rigs (CC0, Quaternius).
- `out/fpv-blender/` — the current Blender working files (rigs, cleaned
  exports, scripts). Build on these, do not start the rig from scratch.
- `warzone-hands-study/` — the study + reference stills (read first).
- `test/` — GUT tests. Run the full suite before claiming anything done.
- `BRIEF-FOR-OTHER-AI.md` — this file.

## How to verify

- Godot 4.7.2. GUT: `godot --headless -d -s addons/gut/gut_cmdln.gd
  -gdir=res://test -gjunit_xml_file=... -gexit` (full suite must pass).
- The deliverable is a complete MP4: hands holding the gun through EVERY
  movement the game has (walk, run, sprint, tac sprint, strafe both ways,
  slide, slide-cancel, dive, crouch, jump, prone, turn), each clearly
  labelled, hands-only, no match footage.
- Have a SEPARATE independent check watch the MP4 with frame measurements
  against the §4 targets (hand sizes, gun angle, barrel–crosshair offset,
  per-state poses, no blob). Never grade your own work.
- Emulator capture (Limrun Android) needs an API key the owner holds; without
  it, verify with Blender renders + headless Godot tests and say so plainly.

## What is NOT in this package (and why)

- `out/` captures/videos and `.godot/` import cache and `android/build/`
  were left out for size — Godot regenerates them. The `references/`
  folder (cloned study repos, full Warzone frame pools) was left out except
  the hands study above; the game does not load anything from it.
- The main checkout (`try-hards-godot`, BUILD 13) has parked uncommitted LAN
  changes — they are NOT in this package and are not your task.
