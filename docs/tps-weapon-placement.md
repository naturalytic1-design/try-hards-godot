# TPS weapon placement (2026-12-13, Patrick: free packs only)

## Fix shipped in character_animation.gd
- Rifle hangs off BoneAttachment3D (hand_r) > WeaponGripOffset (Node3D) > Rifle.
- Grip-on-origin socket principle (Toolbench CC0 kit, measured 0 offset):
  pivot at grip origin, palm contact never moves.
- Per-state arc correction of muzzle direction (skeleton space, UAL +Z fwd):
  idle low-ready, walk/sprint diagonal-down, tac raised, strafe level,
  crouch, ADS weak (clip aims), reload muzzle up-left controlled,
  slide/prone/death off (authored). Left-hand IK foregrip target
  follows the same correction.
- Measured muzzle dirs (headless probe): idle (0.04,-0.24,0.97),
  walk (0.04,-0.15,0.99), sprint (0.08,-0.28,0.96), tac (0.11,0.41,0.90),
  ADS (0,0,1), reload (0.21,0.26,0.94).

## Free candidates
- Toolbench Low-poly Squad Kit CC0: DOWNLOADED (5.2 MB zip), 53 anims
  incl idle_rifle/walk_rifle/run_rifle/aim_rifle/reload_rifle, rifle in
  Socket_Hand_R at 0 offset, off-hand on fore-end within 45 mm.
  figure.glb + weapon_rifle.glb + LICENSE kept in
  assets/characters/toolbench-squad/ (.gdignore: reference, not shipped;
  22-bone rig does not retarget cleanly onto 65-bone UAL yet).
- Kevin Iglesias Human Soldier Animations FREE: 128 files, rifle aim/
  shoot/reload, Blender files, royalty-free commercial. NOT downloaded:
  itch.io download needs live-browser click (generic subagent cannot).
  Parent: browser task to fetch, then retarget via Godot tutorial.
- Soresa free survivor / Cosindra rifle aim walk / Mixamo: not downloaded
  (itch/Adobe account gates); Quaternius UAL CC0 already in game
  (pistol grip source only, no rifle clips).
- No purchases made.
