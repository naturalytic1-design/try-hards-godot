# UE5 shooter principles — Godot equivalents audit (2026-12-13)

1. **Aim offset** — was pitch-only. Now 2D yaw+pitch, 9-pose bilinear
   weights (`AdditiveDriver.aim_offset_weights`), spine-up graded
   0.2/0.35/0.45 (LayeredBlendPerBone equivalent), driven by camera
   heading relative to body in `CharacterAnimation.drive()`.
   Gap: poses are procedural deltas, not authored 8-direction clips.
2. **Two-handed grip** — right hand BoneAttachment3D+WeaponGripOffset
   drives weapon; left SkeletonIK3D to foregrip marker. Palm errors
   <0.1mm CAR-15/D9/1911. Visual gap: pistol hands oversized,
   fingers over slide; CAR-15 front hand low. AK74U authored perfect.
3. **Recoil additive** — already delta-only (AdditiveDriver kick +
   viewmodel spring impulse), all states. Verified decay test.
4. **Reload notifies** — was seat-timer only. Now `mag_released`
   (25%) + `mag_seated` (80%) signals + sound events; fire locked
   by RELOADING state. Gap: timeline fractions, not method tracks
   on the clip itself.
5. **FPS vs TPS** — separate: FPV modular rig (hand fidelity) vs
   UAL third-person body (silhouette); not one capture adapted.
