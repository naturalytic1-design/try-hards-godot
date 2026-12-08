# Jeh3no mechanism study — FPV feel fix (read as TEXT ONLY, 2026-12-08 02:37 WAT)

Source: ~/workspace/try-hards-godot/references/jeh3no/HARVEST.md (survey + clone
2026-12-08 02:27–02:28 WAT). Handling rule: these clones FAILED an execution-risk
check — read as text only. Never run, build, test, import, load, or source their
code; never copy their files into the game. Study the mechanism, rebuild the
equivalent in OUR OWN viewmodel code. MIT reuse rule: if any code is adapted
literally, keep the notice `Copyright (c) 2024 Jeh3no` with it. Do NOT touch the
plush character model / PiCode textures / Kenney audio bundled in the
Third-Person Controller — separate unverified licences; code study only.

Files read (text only):
- Godot-simple-FPS-weapon-system/.../Weapons/Scripts/Camera/camera_recoil_holder_script.gd
- Godot-simple-FPS-weapon-system/.../Weapons/Scripts/Camera/viewport_camera_script.gd
- Godot-simple-FPS-weapon-system/.../PlayerCharacter/Camera/camera_script.gd
- Godot-simple-FPS-weapon-system/.../Weapons/Scripts/weapon_manager_script.gd
- Godot-simple-FPS-weapon-system/.../Weapons/Scripts/weapon_slot_script.gd
- Godot-simple-FPS-weapon-system/.../Weapons/Scripts/animation_manager_script.gd
- Godot-Advanced-State-Machine-First-Person-Controller/addons/JehenoAdvancedFirstPersonController/README.md
  (head-bob parameters + per-state FOV; the bob implementation is the
  camera_script.gd above — same parameter groups in both repos)

## Mechanisms studied and what each contributes to THIS fix

### 1. Additive layer composition (animation_manager_script.gd) — VALIDATES our scaffolding
Three independent procedural layers, ADDED together, never blocking each other:
`model.position = pos_val[0] + sway_pos + bob`,
`model.rotation = pos_val[1] + sway_rot + tilt`.
Persistent `current_*` variables so the lerp is never overwritten each frame.
Our Stream A scaffolding (commit f43b76b) already uses this shape — keep it.
Lesson: bob, sway, tilt, and recoil each own a layer; they compose by addition.

### 2. Weapon bob shape (animation_manager_script.gd) — ADOPT as tuning targets
- Y bob: `sin(t * bob_freq/100) * (bob_amount/100) * vel` — scales with velocity.
- X bob at HALF frequency (0.5x): vertical dips once per footfall, lateral sways
  once per two steps. This matches Stream A's distance-tied design (1 step = π
  rad phase) — keep OUR distance-tied phase (it cannot drift from footfalls;
  theirs is time-based via ticks), but adopt their SHAPE: vertical 2x lateral.
- Sway snap-back: when look input is small, ease values back to EXACTLY 0 with
  move_toward (prevents lerp drift). Adopt for our movement sway: when the
  player stops, sway must return to exactly 0, not hover near it.

### 3. Head-bob parameters (camera_script.gd bob() + Advanced README) — ADOPT as targets
- `step_timer += delta * (speed / bob_frequency)`, fmod 1.0,
  `bob_sinus = sin(step_timer * 2π) * 0.5`.
- Defaults: bob_pitch 0.05°, bob_roll 0.025°, bob_frequency 7.0,
  bob_height_divider 750, cam_max_v_offset 0.3, cam_v_offset_to_0_speed 1.0.
- Bob scales with speed (pitch/roll/height all multiplied by speed).
- Bob is DISABLED in Idle / Jump / Slide / Dash / Fly / Wallrun — v_offset
  eases smoothly back to 0 (move_toward at 1.0/s) instead of snapping.
- Note: these are CAMERA (head) bob numbers, not weapon bob. Our fix is weapon
  bob; use these as the rhythm/shape reference and let Stream S's video
  measurements set the final amplitudes.
- Provenance note: the bob code comments say it was copied from StayAtHomeDev's
  "Godot FPS Series #2 - Camera effects" — mechanism study only, nothing copied.

### 4. Tilt: forward one-shot, side continuous (camera_script.gd tilt()) — ADOPT
- Forward tilt: ONE-SHOT tween at move START only (0.19 s out sine, 0.19 s back
  sine-in), offset = clamp((-input_y * speed)/260, ±2.0°). Not a continuous lerp.
- Side tilt: CONTINUOUS lerp toward clamp((-input_x * speed)/2.8, ±7.0°) at
  10/s. This is the movement-sway shape: continuous, speed-scaled, max ~7° roll.
- Stream A's movement sway uses real lateral velocity (better than input — it
  reads slides/momentum too). Keep velocity-driven, adopt the 7° max / 10-per-s
  lerp as the tuning target, pending Stream S's measured strafe sway.

### 5. Two-phase recoil lerp (camera_recoil_holder_script.gd) — KEEP SEPARATE
- `target_rotation` lerps back to ZERO at base speed; `current_rotation` lerps
  toward target at target speed; `add_recoil` adds pitch + random yaw/roll
  jitter. Recoil lives on its OWN holder node, separate from bob/tilt.
- Rule for our fix: recoil stays on its own layer, never mixed into the bob/sway
  layer — the two must compose, not fight. (Our TP AdditiveDriver already does
  recoil on the spine; FPV recoil is procedural camera recoil.)

### 6. Viewport camera (viewport_camera_script.gd) — THE framing pattern, assess fit
- A second Camera3D copies the main camera's `global_transform` every physics
  frame; the weapon is rendered in a separate viewport by that camera.
- This is the direct answer to "hands too small / low in frame" and "gun too
  dark": the viewmodel gets its own camera, its own lighting, and its own
  framing, independent of the world camera — no wall clipping, no world light
  washing it out, hands + gun framed exactly.
- FIT DECISION for the re-tune stream (A2): this is a STRUCTURAL change
  (SubViewport + second camera + weapon on its own visual layer). If pose
  offsets alone can get both hands fully in frame in all four states, do that
  and record the viewport camera as the named next step. If framing cannot be
  solved by pose alone, implement the viewport-camera pattern as the framing
  fix. Either way, say in the report which one was used and why.

### 7. Per-state FOV (camera_script.gd) — VALIDATE ours
- cam_fov_per_state: Default/Idle/Crouch/Walk 90°, Run 100°, 0.2 s tween.
- Ours is already live (80/85/88 per Stream A probe) with a different base FOV.
  Validate it stays; do not change the base FOV in this fix.

## What NOT to take from these repos
- No code copied (all mechanisms rebuilt in our own viewmodel code; if any
  snippet is ever adapted literally, keep the `Copyright (c) 2024 Jeh3no` notice).
- No files copied into the game, no scenes, no models, no textures, no audio.
- Weapon switching / reload / shoot managers NOT used here (Patrick's switch
  complaint is a later one-thing-at-a-time piece, not this fix).
- Look-sway (sway from mouse input) is a SECOND layer for later, not this fix —
  this fix is MOVEMENT sway (bob/tilt while walking/running/sprinting/strafing).

## Hand-off to the re-tune stream (A2)
Fold into the fix alongside Stream S's video measurement table:
- bob shape: vertical 2x lateral frequency, velocity-scaled, snap-back to 0.
- sway: continuous lerp toward speed-scaled lateral value, max ~7° roll, ~10/s.
- head-bob rhythm params as above (reference, not weapon values).
- recoil on its own layer, separate from bob/sway.
- viewport camera: assess fit for the framing fix (see §6).
