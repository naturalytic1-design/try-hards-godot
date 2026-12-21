# BO6 Gunsmith — design intent (2026-12-21, before building)

## Reference standard (clean-room)
BO6/Warzone + CODM gunsmith language, ideas only, no copied values/assets:
- One screen, gun is the hero; slots read as physical positions on the gun
  (optic top, muzzle front, laser side, grip under, mag below, stock rear).
- Every attachment is a trade: a gain paid for with a loss, shown BEFORE
  equipping as stat bars with a base tick + coloured delta segment
  (cyan = gain, orange = loss in our palette; never yellow, never green).
- Zoom is real: optic choice changes ADS FOV (red dot ~1.15x feel, holo
  wider window, 2x magnifier, 4x scope), paid in ADS time + sway.
- Suppressor is stealth, not just stats: no minimap reveal on fire,
  muzzle flash cut to a quarter, paid in ADS time + range.
- Laser is hip-fire identity: big hip-spread cut, small ADS/sprint cost.
- Compensator = vertical recoil control paid in horizontal drift.
- Extended mag = +10 rounds paid in reload; fast mag = reload paid in ADS.
- Stock/grip = handling: ADS speed + sway, paid in recoil/move speed.

## What already existed (audit of main d8df2dc)
AttachmentDefs catalogue (6 slots), multiplicative compose + caps,
Loadout + LoadoutStore persistence, effective GunData -> combat/viewmodel
(ADS time + ADS FOV already flow from tuned data), suppressor sound radius,
loadout screen with cycle buttons + text stats. NOT rebuilt.

## Gaps this wave closes
1. No laser slot, no compensator, no scope zoom (optic only nudged spread),
   sway/flash not stats, suppressor did not stop minimap reveal or flash.
2. Gunsmith UI was text-only stats, rounded buttons — no stat bars, no
   delta read, no cut-corner CoD plates.
3. No visual attachment meshes (stats-only ghosts).

## Design decisions
- Data-driven only: new stats `ads_fov`, `sway`, `muzzle_flash` ride the
  existing compose() pipeline; boolean effects ride a `flags` dict
  (`suppresses_reveal`). Shared code, per-weapon data — no per-gun logic.
- 7 slots: optic / muzzle / barrel / grip / laser / ammo / stock.
  Old saves keep working (laser defaults NONE; unknown ids dropped).
- Visuals: procedural black/dark-iron low-poly meshes (<400 tris total for
  a full build, FPV budget 5k) mounted on the modular rig's measured
  hardpoints. Grips untouched: meshes sit clear of hand contacts
  (foregrip forward of the support palm, optic above the sight line base,
  laser on the handguard side). AK74U fallback rig: no meshes (grip
  do-not-alter), stats still apply.
- UI: Barlow Condensed, black cut-corner plates (skewed spine + clipped
  corner polygon), orange selection, cyan gains. Stat bars: DAMAGE /
  FIRE RATE / RANGE / ACCURACY / CONTROL / MOBILITY / HANDLING normalized
  0-100 with base tick; numeric strip for ADS / MAG / RELOAD / ZOOM.
- Honest scope: peer (LAN remote) shots carry no attachment data in the
  shot relay, so remote suppressor flash/reveal is a named gap, not faked.
  Bots use the same reveal rule via their combat GunData.
