# TPS rig / weapon-hold audit (2026-12-15)

## Skeleton (tools/skeleton_validate.gd, tools/tps_hold_audit.gd)
- UAL 65 bones, Unreal-style names. Required bones + all 30 finger
  joints present; L/R segment lengths symmetric to <2 mm
  (upperarm 0.274, forearm 0.273, thigh 0.400, calf 0.429).
- Hand rest orientation: local +Y = finger direction (finger bases
  y≈0.12), +Z across knuckles (index +0.031 → pinky −0.041), X =
  palm-normal side (thumb x ∓0.023). Palm centre ≈ wrist + 0.06·Y.
- Arm reach (upper+fore) 0.547 m; IK clamps targets to 98% reach.

## Clip families (retargeting coherence)
Libraries load from the two shared containers
(`assets/characters/shared_ual_libraries.res` +
`assets/characters/derived/derived_shared_libraries.res`, see
docs/rig-overhaul.md); prefix/clip is the runtime name.

| prefix | clips | role |
|---|---|---|
| extra (UAL1+2) | 87 | base locomotion, slide/prone/jump sources |
| shooter (Basic Shooter) | 16 | rifle-in-hand locomotion + ADS 2D, fire, reload |
| kevin (Kevin Iglesias) | 9 | rifle aim/shoot/reload, military idle, hold layer |
| rifle (retargeted) | 13 | tac sprint, rifle reload/swap, dive, ladder, knife, grenade |
| cinevva / authored / wz / wzfull / fresh / bs8 | 13 / 7 / 20 / wired subset / 14 / 8-dir samples | crouch 8-way, prone crawl, sprint transitions, fresh base gaits, BlendSpace diagonals |
| derived aimfix/jumpfix/slidefix/rigfix/bs8fix | baked | grip-pose fixes on UAL |

One locomotion family (shooter) carries walk/run/strafe/back so
phase/pose match; kevin/UAL feed holds and one-shots; fresh gaits
carry sprint/tac/crouch/prone/slide/jump.

## Dive — real clip, no fake
`rifle/dive`: 1.04 s, 48 tracks, retargeted weapon-library dive
(tools/skeleton_validate.gd verifies existence/length/tracks).
Tree wires DiveShot only when the clip exists; no slide fallback.

## Per-weapon TPS models (scripts/tps_weapon_hold.gd)
WorldModel.set_weapon_id() → CharacterAnimation.set_tps_weapon():
mp5→MP5A5 (real model, `assets/weapons/mp5a5.glb`), ak47→Mega AK (true scale, FPV 0.85× undone),
glock→Madson D9 (duplicate copy hidden, mag seated),
colt1911→Colt 1911. Seated from the FPV rig's measured hardpoints
(grip contact at palm, Foregrip/Muzzle markers + left IK target
from the same points). Owner syncs from combat.current_gun() each
frame; bots on spawn/swap; remotes via snapshot. Unknown gun id
keeps the current model (no placeholder swap).

## Hand IK (scripts/hand_ik_driver.gd)
CCD both arms (clavicle included), 0.1 s weight blends, left off
in reload/inspect, both off slide/prone/dive/mantle/ladder/death.
Elbow pole orbits elbow down/out/back about the shoulder→hand
axis (hand stays on target). Joint validation: elbow flexion
1.28–2.37 rad, wrist bend 0.40–0.79 rad across guns/states
(test/test_tps_weapon_hold.gd). Skeleton-anchored overrides:
pistol ADS two-arm extension, swap left-hand ready position.
Idle low-ready: support hand slides rearward on the handguard
(fore target ×0.74) instead of floating short of reach.

## Finger poses per action
idle relaxed / aim firm+trigger staged / fire trigger pulled /
reload index off trigger + left mag grip / swap right open
reaching / inspect left open. Blended (fire ~40 ms, rest ~100 ms).
Pistol left hand wraps tighter (×1.15) on the grip panel.

## FPV/TPS action contract (all weapons)
| action | FPV (fpv_bs_rig clip) | TPS |
|---|---|---|
| idle/walk/run | procedural base pose (WeaponPoseSystem) | idle pose, shooter locomotion |
| aim | ADS pose | aim pose, pistol arm extension |
| fire | shot | fire pose + play_fire |
| reload | reload/reload_full | reload pose + play_reload |
| swap/draw | draw | swap pose + play_swap/play_draw |
| inspect | inspect | inspect pose + set_inspecting |

## Measured palm contact (m, palm centre → gun surface point)
Right grip 0.060 all guns/states (palm geometry offset).
Left: rifles 0.047–0.056, pistols 0.036–0.041 across
idle/ads/walk/ads-walk; left wrist IK residual ≤0.002.
Reload/swap left hand intentionally off the foregrip
(clip/ready position). Visuals: out/tps-hold/ sheets + video.
