# Mobile FPS Engine Spec (Godot 4)

For Hollow's mobile battle-royale FPS. Paste sections into your AI as needed. Keep existing project constants (for example gravity 29.0, camera FOV 80, gl\_compatibility renderer) unless a measurement says otherwise.

## 0. Rules for the AI building this

- You cannot judge visuals by eye. Prove every target with numbers: headless Godot tests (`godot --headless --path . --script ...`), xvfb screenshots, Blender in background mode.
- Everything is data-driven. Adding a gun, outfit or animation set must not need new code.
- Use original assets only (own, CC0 or CC-BY). Never copy another game's models, UI art, logos or names.
- Target: 60 fps on a mid-range Android phone, Compatibility renderer, no volumetric fog, no SSAO/SDFGI/glow.
- Physics and gameplay logic run in `_physics_process` at 60 Hz. Visual-only effects run in `_process`.

## 1. Core architecture

- **Autoloads:** `GameConfig` (constants), `ItemDB` (guns, attachments, outfits), `Net` (network facade, stubbed offline), `Audio`, `Settings` (sensitivity, layout, graphics tier).
- **Player split:** `PlayerBody` (CharacterBody3D, authoritative simulation) with three children: `ViewRig` (first-person camera, own-player only), `WorldModel` (full-body third-person mesh seen by others, hidden from own camera), and `Hitboxes`.
- **Input layer:** touch UI produces an `InputFrame` struct each physics tick (move vector, look delta, buttons, tick number). Simulation reads only `InputFrame`, never touch events. This is what makes bots, replay and netcode possible later.
- **State machines:** one movement state machine, one weapon state machine, one stance/upper-body layer. They talk by signals, never by reading each other's internals.

## 2. Movement state machine

States: `IDLE, WALK, SPRINT, TAC_SPRINT, CROUCH_IDLE, CROUCH_WALK, SLIDE, PRONE, AIR, MANTLE, LADDER, DOWNED, DEAD`.

| Constant (starting value, tune by test) | Value |
| --- | --- |
| Walk speed | 4.0 m/s |
| Sprint speed | 5.8 m/s |
| Tac sprint speed | 6.6 m/s (stamina drain, 3 s max, 4 s recharge) |
| Crouch speed | 2.2 m/s |
| Prone speed | 1.1 m/s |
| ADS speed multiplier | 0.55 |
| Ground acceleration | 10.0, friction 3.5 (exponential approach, never set velocity directly) |
| Air acceleration | 3.0, air control 0.35 |
| Slide | entry needs speed above 5.0 m/s, entry boost x1.15, decays to 0 over 0.8 s, cooldown 0.5 s, cancels into jump or crouch |
| Capsule height | stand 1.8 m, crouch 1.2 m, slide 0.9 m, prone 0.5 m |
| Camera height | stand 1.6 m, crouch 1.1 m, slide 0.7 m, prone 0.35 m (lerp 12/s) |
| Mantle | forward ray 0.6 m, ledge height up to 1.4 m, 0.45 s lerp, input locked |

Transition rules:

- Sprint to slide: crouch pressed while speed is above the entry threshold.
- Slide to jump: allowed any time, keeps momentum.
- Any state to AIR when `is_on_floor()` is false for more than 0.08 s (coyote time).
- Landing: fall speed above 6 m/s triggers a landing dip (camera -0.08 m, 0.2 s) and above 12 m/s a brief slow.
- All transitions go through one `request_state()` function that checks a transition table. No state sets another state directly.

## 3. Animation blending engine

Use `AnimationTree` with three layers, all driven by parameters set from the state machines. No `AnimationPlayer.play()` calls from gameplay code.

**Layer A: Locomotion (lower body and root)**

- `BlendSpace2D` for stand movement: x = strafe (-1..1), y = forward (-1..1), speed-scaled, clips: idle, walk F/B/L/R, jog F/B/L/R.
- Separate `BlendSpace2D` for crouch.
- `AnimationNodeStateMachine` on top for: LOCOMOTION, SPRINT, TAC\_SPRINT, SLIDE, PRONE, AIR\_RISE, AIR\_FALL, LAND, MANTLE.
- Cross-fade times: ground to ground 0.15 s, to sprint 0.2 s, into slide 0.08 s (snappy), out of slide 0.2 s, into air 0.1 s, land 0.06 s.

**Layer B: Upper body (spine up, masked by bone filter)**

- Weapon states: HIP\_IDLE, ADS, RELOAD (tactical and empty variants), INSPECT, SWAP\_OUT, SWAP\_IN, FIRE (additive), MELEE, THROW.
- Fire is an additive clip, restarted each shot with a short 0.04 s fade.
- Reload and swap are one-shot nodes. They can be interrupted only by swap or sprint-cancel, defined by a table. Interrupting restores the magazine state exactly (no free ammo).
- Weapon-specific clips come from the gun's data resource, so two guns can share the rig but use different reload clips.

**Layer C: Procedural and additive (no clips needed)**

- Pitch aim offset: look up/down bends the spine over 3 spine bones (blend of up, center, down poses) so enemies see where you aim.
- Lean (optional): spine roll up to 12 degrees.
- Hit reaction: small additive flinch, 0.15 s.
- Hands IK: left hand snaps to the gun's `Foregrip` marker, right hand to `Grip`, using `SkeletonIK3D` or a two-bone IK. Disable left-hand IK during reload and inspect (the clip drives it), re-enable with a 0.1 s blend.

Rules:

- Every transition has an explicit blend time. No default values.
- Root motion is off. Movement comes from the simulation, animations follow it.
- Animation speed is scaled by actual speed divided by the clip's authored speed, so feet don't skate. Test: foot slide under 3 cm per step at walk and sprint.
- Retarget all clips to one skeleton. Run a headless test listing every animation track whose bone path fails to resolve. It must print 0.

## 4. Guns

One `GunData` resource per gun (`.tres`):

- Identity: id, display name, category (AR, SMG, LMG, sniper, shotgun, pistol), rarity, model scene, icon.
- Fire: modes (auto, burst, semi), rpm, burst count, mag size, reserve cap, chambered round (true/false), reload times (tactical, empty), ADS time, swap time, sprint-out time.
- Damage: base damage, falloff table (distance: multiplier), headshot, torso, limb, and armor multipliers, penetration depth.
- Recoil: vertical and horizontal pattern as a Curve or array per shot index (so patterns are learnable), recovery rate, ADS recoil multiplier, kick on the viewmodel (position and rotation).
- Spread: hip base, ADS base, movement penalty, jump penalty, per-shot bloom, recovery.
- Handling: movement speed multiplier, ADS move multiplier, sway amount.
- Hit type: hitscan (default) or projectile (speed, gravity drop) for snipers and launchers.
- Audio: fire (near and far), reload steps, dry fire.
- Attachment slots: optic, muzzle, barrel, underbarrel, magazine, stock. Each attachment is data: stat modifiers plus optional mesh and marker offsets.
- Markers required on every gun model: `Muzzle`, `EjectPort`, `MagBone` (or magazine node), `Grip`, `Foregrip`, `Sight`.

Weapon state machine: `READY, FIRING, RELOADING, SWAPPING, SPRINTING_LOWERED, INSPECTING, EMPTY`. Fire only in READY or FIRING. Sprint lowers the gun. Fire press cancels inspect.

Shot pipeline (server-authoritative, runs offline the same way):

1. Compute spread cone, apply the recoil pattern offset for shot N.
2. Raycast from the camera on the hitbox layer, ignoring the shooter.
3. Resolve hit zone, apply falloff, zone multiplier, armor.
4. Emit `shot_fired`, `hit_confirmed` and `damage_dealt` signals. The client plays tracer, muzzle flash, hit marker and sound from those.

Pool all effects (muzzle flashes, impact decals, tracers, shell casings). No instantiating during fire.

## 5. First-person view (FPV)

- The viewmodel (arms and gun) renders in the own-player camera only, on render layer 2. The world camera culls layer 2. Keep it camera-child unless a measurement shows clipping problems.
- World FOV default 80 and adjustable (65 to 120). Viewmodel FOV is fixed separately if a SubViewport is ever enabled, otherwise use a shader or scale to counter distortion.
- Slots: `GunRoot` under the camera, holding Arms and Gun. All sway, bob, kick, cant and ADS offsets apply to `GunRoot` only, never to the camera.
- Per-state pose table (position, rotation, FOV delta, lerp rate) for: hip, walk, sprint, tac sprint, slide, ADS, reload, inspect, pistol, swap.
- Procedural motion: sway from look delta (spring), bob from speed (sine, amplitude scales with speed, off in ADS), recoil kick (spring that returns), landing dip, slide cant (roll 12 to 20 degrees plus gun shifted sideways), FOV kick on sprint and slide (+8 to +12, rate 8/s).
- Camera: slide drops height to 0.7 m with up to 0.15 rad roll. Legs mesh is visible only in slide, mantle and prone (own render layer, visible to the own camera only).
- Arms mesh budget: 6,000 tris for both hands. Gun viewmodel: 8,000 tris or fewer. Textures 512 x 512 max, one atlas.
- Measurement targets (from rendered frames, never from the editor viewport): hands visible size, muzzle screen position, barrel line within 5 px of target, no clipping into walls at 0.3 m (needs near plane 0.01 to 0.05).

## 6. How enemies see us (third-person representation)

The enemy view of a player is the `WorldModel`, separate from the viewmodel.

- **Mesh:** full-body modular character on the shared skeleton. Slots: head, hair or helmet, torso, legs, gloves, boots, backpack. Weapon attached to the right-hand bone via `BoneAttachment3D`, positioned by the same `Grip` marker.
- **Own-player visibility:** WorldModel is on render layer 1 but shadow-only for the owner (`cast_shadow = SHADOWS_ONLY`), so you see your shadow but not your body in FPV.
- **Animation:** same AnimationTree as section 3, fed by replicated state (not input). Remote players are driven from snapshots: position, yaw, pitch, movement state, weapon state, stance, speed.
- **Smoothing:** remote players are interpolated 100 ms behind. Never snap. Extrapolate up to 150 ms on packet loss, then freeze.
- **Aim visibility:** pitch is shown through spine aim-offset so enemies can see which way you're looking, and the gun muzzle flash and tracer originate from the real muzzle marker.
- **Hit detection:** hitbox capsules or boxes on a dedicated layer: head, chest, abdomen, upper and lower limbs, scaled to stance (crouch and prone shrink the set). Hitboxes follow animated bones.
- **Visibility rules:** line-of-sight uses raycasts from the viewer's camera to 3 body points (head, chest, feet). Players beyond 150 m use a low-detail mesh (LOD) and a reduced animation rate (30 Hz, then 15 Hz past 80 m).
- **Audio visibility (what enemies hear):** footsteps by surface and speed (walk 20 m, sprint 35 m, crouch 8 m, slide 25 m), gunshots (suppressed or unsuppressed radius), reload and mantle sounds. Spatial audio with distance attenuation and a low-pass filter behind walls.
- **Outfits:** every outfit item is a mesh part plus a material, same skeleton, so it appears identically in the lobby preview, in-match and in the kill-cam.

## 7. Bot perception (so bots "see" players the same way)

- Vision: field of view 110 degrees, range 120 m, checked every 0.1 s (not every frame), staggered across bots.
- Sees a player if a raycast from the bot's eyes reaches any of head, chest or feet, with a recognition delay (0.3 to 0.8 s by difficulty) that shrinks with distance and movement speed.
- Hearing: reacts to sound events within the radii in section 6, with a noise-direction estimate that has some error.
- Memory: keeps last-known position for 8 s and searches there.
- Difficulty levers: reaction time, aim error, burst discipline, cover use. Bots use the exact same `InputFrame` and shot pipeline as players.

## 8. Networking hooks (build these seams now, add the transport later)

- Server-authoritative simulation. Clients send `InputFrame` with a tick number. Server replies with snapshots at 20 to 30 Hz.
- Client prediction for own movement with reconciliation. Lag compensation for hits (server rewinds hitboxes up to 200 ms).
- Replicated player state: position (quantized), yaw, pitch, movement state, weapon id and state, ammo, health, armor, outfit ids, alive state.
- Offline mode runs the same loop with `Net` as a local loopback, so no gameplay code changes when real networking arrives.

## 9. Performance budgets

| Item | Budget |
| --- | --- |
| Frame time | 16.6 ms at 60 fps (graphics tier: low 30 fps, medium 45, high 60) |
| Draw calls | under 150 in a typical view |
| Triangles on screen | under 250,000 |
| Player model (third-person) | 12,000 tris high, 6,000 mid, 2,000 far |
| Textures | ETC2/ASTC compressed, 1,024 max for characters, 512 for viewmodel |
| Simulated players | 100 max, with far players on reduced tick |
| Static props | merged or `MultiMesh`, no per-prop nodes at scale |
| RAM | under 1.5 GB on device |

## 10. Headless verification (the AI must run these and print PASS or FAIL)

- Movement: each state's speed within 5% of the table, slide decays to 0 in 0.8 s, mantle completes in 0.45 s.
- Animation: 0 unresolved tracks, foot slide under 3 cm, every transition has an explicit blend time.
- Guns: rpm within 2% of data over a 5 s test, recoil pattern repeats identically for the same seed, reload restores exact ammo, damage falloff matches the table at 3 distances.
- FPV: hands, muzzle and barrel-line measurements from rendered frames match targets, no clipping at 0.3 m.
- Visibility: own WorldModel not visible in own camera (render check), remote player interpolation smooth (no position jump over 0.1 m between frames).
- Perf: 60 s soak with 20 bots, average frame time and worst frame logged.

## 11. Build order

1. Input layer and movement state machine, with tests.
2. AnimationTree layers and viewmodel pose table.
3. `GunData` and weapon state machine, shot pipeline, effects pooling.
4. WorldModel, hitboxes and hit feedback.
5. Bots, using the same input and shot pipeline.
6. Match loop (drop, circle, loot) and customization.
7. Netcode and backend.

Do not start a later step until the earlier step's tests pass. After each step report: files changed, measured numbers, and anything not verifiable without seeing it.
