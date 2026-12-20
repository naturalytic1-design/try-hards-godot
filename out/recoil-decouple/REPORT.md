# Camera vs visual recoil decoupling audit — mech-recoil-decouple

Base: `bs-hit-gunfeel-dec20` (21ad98c). Worktree (sparse, disk quota):
`~/workspace/anim-parallel/recoil-decouple/wt`, branch `mech-recoil-decouple`.
Main and bs branch untouched. Render: `before-after.png` (GUT-measured numbers).

## Verified already built (no change)
- **70/30 split exact**: AK shot 1 pattern (0.42, 0.02) deg ->
  camera (0.294, 0.014), ray remainder (0.126, 0.006), total 0.42.
  10-shot cumulative 4.29 = camera 3.00 + ray 1.29.
  Bots / no view rig: ray keeps 100% (camera_step only local player).
- **Viewmodel kick separate**: CoD VM pivot spring (SubViewport) peaks
  2.243 deg pitch / 28.2 mm back at AK scale with zero camera/ray
  motion; combat camera kick alone does not drive the gun spring.
  Camera recovery 60% after 0.14 s delay at 9 deg/s; ray remainder
  decays at gun rate (6 deg/s) — independent clocks, by design.

## Gaps implemented (red 2/5 -> green 5/5, test/test_recoil_decouple.gd)
1. **Pitch-clamp leak**: at 88.9 deg look-up, only 0.10 of the 0.294
   camera share applied; the rest vanished (total climb 0.226 vs
   pattern 0.42, -46%) and recovery owed 60% of the *requested* kick,
   pulling camera to 88.824 — below pre-shot pitch.
   Fix: `PlayerMovement.add_recoil_kick_applied()` returns applied
   kick; combat routes unapplied share back to ray; recovery owed
   only on applied; recovery give-back also clamp-conserved.
   After: ray 0.320, total 0.420, recover 0.060, settles 88.94.
   Aim punch shares the applied/recovery fix.
2. **Prone ADS mult dead**: `PRONE_ADS_RECOIL_MULT 0.6` exposed but
   applied nowhere. Fix: `PlayerMovement.recoil_pose_mult(is_ads)`
   single source; combat scales pattern before the 70/30 split,
   `CodVmVariant.shot_visual_scale()` applies same mult to visual.
   After (AK prone ADS shot 1): camera 0.206->0.123, ray 0.088->0.053,
   visual scale 0.688->0.412. Hip/standing unchanged.
3. **Respawn inherited spray**: ray remainder 0.126, pattern index 1,
   bloom 0.12 and camera recovery 0.176 all survived `_respawn()`.
   Fix: combat resets spray state; `clear_recoil_recovery()` on
   respawn and on `snap_look()` (teleported look drops owed pull).

## Tests
- New `test_recoil_decouple` 5/5 (31 asserts), red before: 2/5.
- Regression: `test_bs_hit_gunfeel` 10/10, `test_movement_phase2`
  13/13, `test_guns_step3` 13/15 — 2 failures are SMG-rig GLB missing
  from the sparse checkout (asset not checked out), not recoil.
  Logs: gut-red.log / gut-green.log / gut-regress.log in scratch.

## Remaining gaps (reported, not changed — feel/verdict territory)
- **Dead pitch sway source**: `cod_vm_variant._process` reads pitch
  from `_camera.rotation.x` (always ~0; pitch lives on
  `view_rig.rotation.x`, yaw correctly read from rig). Gun never lags
  vertical look or camera recoil; fixing adds ~1.3 deg sway target
  per AK kick on top of the 2.24 deg shot spring — feel change.
- **Smooth-look lag**: camera kick moves `_look_target`; rig spring
  (omega 55, critically damped) reaches ~97% by next AK shot
  (0.10 s), ~92% by next MP5 shot (0.075 s), so ray basis at the
  next shot carries slightly less than the full 70% (catches up
  during spray; total transiently ~1-2% under pattern).
- **Visual kick ignores attachments/pattern step**: VmSpec static
  per-weapon scale + random yaw/roll; attachment recoil mods scale
  the pattern (GunData.from_stats) but not the visual impulse.
  ADS visual 0.55 vs pattern ads_mult 0.7 (all guns) — proportion
  differs by design, now prone-consistent.
- **Legacy viewmodel double camera layer (dormant)**:
  `TryHardsViewmodel._update_recoil` writes `_camera.rotation`
  (viewmodel_kick_rot x feel 0.7) — a second camera recoil on top
  of the 70% if ever re-wired. Not in live main (CoD VM is main;
  legacy only tests/tools/static GLB load), left untouched.
- Swap zeroes ray/index but camera climb + recovery persist
  (physical camera stays) — judged correct, not a leak.
