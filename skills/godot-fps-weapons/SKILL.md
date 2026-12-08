---
name: godot-fps-weapons
description: >
  Weapons for a Godot 4 FPS: weapon setup and positioning, fixing weapon
  clipping and FOV, a modular resource-driven weapon system, procedural
  weapon sway, idle and bobbing animation, hitscan shooting with raycasting,
  bullet decals, procedural rotational and positional gun recoil, muzzle
  flash, and reload states (half vs full reload by bullet count).
  Majikayo additions (M11–M17, M19): a manager/resource weapon system where the resource holds logic, a viewmodel clip shader with the Godot 4.3 Z-buffer fix and per-weapon FOV, pooled bullet decals, bullet tracers, CS-style recoil spray patterns, knife backstab and blood splatter, rocket launcher with explosion and rocket jump, and AnimationTree weapon-hold blending.

# Godot FPS Weapons

Merged from The Godot FPS Project (Make An FPS in Godot 4), Episodes E18–E28,
plus the Part 3 brief on procedural movement animations and reload states
(pasted by Patrick, no video link). Majikayo Games' "Godot FPS Tutorial"
playlist merged 2026-12-08 (episodes M11–M17, M19; see §§13–20) — where the
two series cover the same ground, the Majikayo sections are labelled as
alternatives or new weapon types, not duplicates. Each section cites its
source; where a source flagged a gap (values shown only on screen, not in
captions), the flag is preserved — never invent the missing values.

Related: godot-fps-controller — weapon bobbing and recoil are driven by its
movement states (the states call `sway_weapon()` / `weapon_bob()`); godot-fps-ui-debug
for the crosshair that pairs with shooting; blender-fps-arms-weapons for the
arms/weapons animation workflow.

## Overview: how the pieces fit

1. **Setup (E18–E20):** a `Weapon Rig` under the `Camera3D`, a fix for the
   FOV/clipping problems that setup creates, then a modular resource-driven
   system so weapons are data files, not new scripts.
2. **Procedural animation (E21–E23 + Part 3 brief):** look sway, idle motion,
   and movement bobbing, all layered on one weapon controller and driven by
   the movement states.
3. **Firing (E24–E28):** hitscan raycast shooting, bullet decals, two-part
   procedural recoil, and muzzle flash — the last three all triggered by one
   `weapon_fired` signal.
4. **Reload states (Part 3 brief):** half vs full reload chosen by bullet count.

---

## 1. Weapon Setup Positioning

Source: Episode E18 "Weapon Setup Positioning" — https://www.youtube.com/watch?v=LpAxXWBXlsw
Transcript: ~/workspace/try-hards-godot/references/godot-fps-project/transcripts/e18-weapon-setup-positioning.txt
Related: E19 (fixes the FOV and clipping problems this setup creates), E20 (replaces manual positioning with resource-driven placement).

### What to build

The first weapon in the player controller: a `Weapon Rig` container node
holding weapons as children of the camera, with a crowbar positioned in the
camera frame as the first melee weapon. This is a deliberately basic setup —
the positioning becomes data-driven in E20.

### Structure

- Weapons are part of the player controller scene, and every weapon must be a
  child of the camera system so its transform depends on the camera transform
  — always in frame, moving with the player and the mouse.
- Create a new `Node3D` parent container called **Weapon Rig** as a child of
  the `Camera3D` node, and add weapons inside it.

### First weapon: crowbar

- The episode uses a free crowbar model from Sketchfab by **Superior**
  (Creative Commons attribution — attribute the creator if you use it; it is
  included in the series' Patreon source files). The 1K-texture GLB version
  drops straight into the project for Godot to import.
- Add the imported crowbar as a child of the Weapon Rig.

### Positioning

- Keep the Weapon Rig itself at the origin of its parent `Node3D`. Do **not**
  move the rig to position a weapon: weapons each have unique position and
  rotation needs, so those adjustments belong on the individual weapon, not on
  the shared container. (A fully rigged character with weapons attached to
  hands would complicate this further, but that is out of scope here.)
- Manually adjust the crowbar's position and rotation until it looks right,
  using the camera preview to see it through the camera. Real game
  screenshots are a good placement reference.
- General rule: keep the middle of the screen clear so the player has a good
  view of the action; experiment from there.

### Values

- ⚠️ **FLAG — values shown only on screen, not in captions:** the episode
  says its example position/rotation settings follow in the video, but the
  transcript does not include the actual numbers — position the weapon by eye
  with the camera preview. The final design (E20) stores these per-weapon in a
  custom resource instead of hard-coding them in the scene.

### Known problems (fixed in E19)

- **FOV distortion:** the weapon sits so close to the camera that changing
  FOV (used for slide effects, aim-down-sights, etc.) distorts it.
- **Depth/clipping:** the weapon disappears into nearby meshes when the
  player gets close to objects.

---

## 2. Fix Weapon Clipping and Custom FOV

Source: Episode E19 "Fix Weapon Clipping and Custom FOV" — https://www.youtube.com/watch?v=1WCibEaJFc0
Transcript: ~/workspace/try-hards-godot/references/godot-fps-project/transcripts/e19-fix-weapon-clipping-fov.txt
Related: E18 (the setup this fixes), E20 (builds the weapon scene this episode creates).

### The problem

The camera's FOV defines the viewing angle, and the episode already uses FOV
changes for effects (e.g. sliding). A weapon fixed close to the camera gets
distorted by those FOV changes, and it also clips into nearby objects when the
player stands close to them. Two solutions are shown; the author keeps the
shader one.

### Solution A: separate viewport and camera

1. Add a `SubViewportContainer` to the player controller, anchor preset full
   rect so it covers the screen, with a `SubViewport` child holding a
   `Camera3D`.
2. SubViewport settings: **transparent background** (it layers over the player
   camera and renders only the weapon) and **handle input disabled**.
3. Size the viewport via script: attach a script to the SubViewport, store a
   `Vector2` screen-size variable, and in `_ready()` set
   `screen_size = get_window().size` then `size = screen_size`.
4. Create two 3D render layers in Project Settings → General → Layer Names →
   3D Render: one for the world (default), one for the weapon.
5. Build a weapon scene: a `Node3D` parent with a `MeshInstance3D` for the
   weapon mesh. For the crowbar GLB, double-click the file, open import
   settings → Meshes, select the mesh, enable **Save to File**, save the mesh
   as a `.mesh` resource in the filesystem, and click Reimport — then assign
   that mesh resource to the MeshInstance3D.
6. Set the weapon's visual-instance render layers so it renders **only on the
   weapon layer**, not the world layer. Set the main camera to render only the
   world layer and the weapon camera to render only the weapon layer, so the
   weapon is always rendered last.
7. Match the weapon camera to the player camera: attach a script to the weapon
   camera that gets the main camera node and sets the weapon camera's
   `global_transform` to the main camera's `global_transform` every frame.
8. **Downsides:** an extra render pass costs performance, dynamic lighting must
   be set up for all layers, and the author could not get dynamic shadows
   working well with the weapon this way.

### Solution B: custom FOV/depth shader (the one the episode keeps)

1. With the viewport from Solution A disabled and the weapon mesh rendering on
   the world layer again, convert the mesh material to a shader and save it as
   a new resource.
2. In the shader, add a uniform `fov` (the episode uses **77**, or your
   preference). In the `vertex()` function, a `scale` float recalculates the
   projection from that FOV variable, and two lines set the projection-matrix
   values to separate the weapon's FOV from the player camera's FOV.
   ⚠️ **FLAG — shader lines shown only on screen, not in captions:** the
   episode does not print the exact shader lines in the captions — the
   mechanism is: rewrite the projection in `vertex()` from your own `fov`
   uniform. Do not invent the exact lines; write the shader from this
   description or consult the video frame.
3. Two further lines in the shader minimise clipping with the environment so
   the weapon mesh does not pass through walls.
4. Result: separate weapon FOV and no clipping, while keeping dynamic lighting
   and shadows — no extra render pass.

### Shader shadow workaround

- **Known issue:** with dynamic spotlights, the shadow appeared reversed, and
  the author could not find a fix.
- **Band-aid:** duplicate the `MeshInstance3D` and weapon mesh in the weapon
  scene as a dummy shadow mesh. The shader mesh has shadows turned off; the
  dummy mesh has `cast_shadow` set to **Shadows Only**. That gives an
  unaltered depth projection for the mesh and accurate dynamic shadows while
  keeping the custom FOV and depth shader.

### Note

The episode's author notes even Godot founder Juan Linietsky replied to his
post saying the engine should include a default option to separate FOV/depth
for FPS games — either solution is a workaround, not an engine feature.

---

## 3. Modular Weapon System with Custom Resources

Source: Episode E20 "Modular Weapon System with Custom Resources" — https://www.youtube.com/watch?v=SB0QrnI_-IQ
Transcript: ~/workspace/try-hards-godot/references/godot-fps-project/transcripts/e20-modular-weapon-system.txt
Related: E18, E19 (the weapon scene and shadow setup this system loads), E21 (adds sway parameters to this resource).

### What to build

A modular weapon system: one master weapon scene holding all the nodes any
weapon needs, plus a custom Resource acting as a blueprint/template per weapon.
Each unique weapon is a resource file storing its own values; loading a weapon
means loading its resource into the weapon scene. Changing how damage (or
anything else) works later means editing one script, not every weapon's script.

### 3.1 The custom resource

Create a new script with base type **Resource** (e.g. in a weapons folder),
named `weapons`:

- `class_name Weapons`, extending `Resource`.
- Export variables with **no default values** — each weapon resource fills them
  in later: `name` (unique weapon name), `reference`, `position`, `rotation`
  (default camera position/rotation), `mesh`, and `shadow` (model and whether
  shadows are on). More variables (damage, shooting sound, etc.) can be added
  later, and they automatically appear in every existing weapon resource ready
  for data.

### 3.2 The first weapon resource

- Create a folder for the weapon (e.g. `crowbar/` for its mesh, material,
  textures).
- Right-click the folder → Create New Resource → search for the `Weapons`
  resource type (it appears because of the `class_name`) → create and save.
  The inspector shows all the export variables from the script; fill them in
  for the crowbar and save. ⚠️ **FLAG:** the episode's exact crowbar values
  are stated in the video but **not included in the transcript** — set
  position/rotation by eye via the camera preview.

### 3.3 The weapon scene and loader script

- The weapon scene: a parent `Node3D` with a `MeshInstance3D` for the weapon
  mesh and its shadow duplicate (from E19).
- Attach an `initiate_weapon` script to the parent. It has:
  - An export variable of type `Weapons` to load and set the weapon reference
    (e.g. the crowbar resource).
  - Two `@onready` variables for the weapon mesh and shadow nodes, referenced
    by **unique name** (right-click the node → Access as Unique Name) with the
    `%NodeName` syntax.
  - A `load_weapon()` function that sets the weapon mesh, position, rotation
    in degrees, and shadow setting from the loaded resource's values. Call it
    in `_ready()`.

### 3.4 Editor live preview with @tool

So changing the resource updates the weapon in the editor (not only at runtime):

1. Add `@tool` to the top of the `initiate_weapon` script so it also runs in
   the editor (the script icon changes colour).
2. Give the `Weapons` export variable a **setter**: whenever the variable is
   set, set the value *and* run `load_weapon()` so the editor refreshes.
3. Guard the load call: the setter can run before the scene is ready and the
   nodes don't exist yet, so only run `load_weapon()` from the setter when in
   the editor (`Engine.is_editor_hint()`).

Then: load the mesh into the weapon resource, save and reload it, position the
weapon via the camera preview, transfer those transform settings into the
custom resource, and save.

### 3.5 Proof of concept: swapping weapons in game

Add two temporary inputs (keys `1` and `2`) that swap between the crowbar and
a left-handed crowbar resource (`crowbar_left` — a second Weapons resource with
the same mesh positioned on the left). Swapping is just changing the `Weapons`
resource variable on the weapon scene; the setter runs `load_weapon()` and the
new weapon appears.

### Pitfalls

- Without `@tool` + the setter, changing the resource in the inspector does
  nothing until you run the game.
- Without the editor-only guard, the setter's `load_weapon()` call errors
  because it runs before `_ready()` when the nodes aren't accessible yet.

---

## 4. Animating Weapons When Looking (Sway)

Source: Episode E21 "Animating Weapons When Looking" — https://www.youtube.com/watch?v=-XrBJhtFzE8
Transcript: ~/workspace/try-hards-godot/references/godot-fps-project/transcripts/e21-animating-weapons-when-looking.txt
Related: E20 (the resource and initiate-weapon script this extends).

### What to build

Procedural weapon sway: when the player looks around with the mouse, the weapon
follows the camera with a slight delay — as if the arms holding it don't move
exactly with the head. Both position and rotation lag, which makes aiming and
looking around feel less stiff and more realistic. The effect is driven by mouse
movement, smoothed with lerps, and tuned per weapon through the custom resource.

### 4.1 Sway parameters in the weapon resource

Add a new export category to the `Weapons` custom resource script (E20) with
six variables, so each weapon tunes its own sway:

- **Min and max sway amount** — clamps for the mouse movement.
- **Sway speed (position)** and **sway speed (rotation)** — the lerp alphas.
  Higher values lerp faster from A to B (quicker movement); lower values move
  more slowly.
- **Two adjustment variables** — multipliers that scale the raw mouse movement
  for position and for rotation.

### 4.2 Capture mouse movement

In the `initiate_weapon` script (which already loads weapon parameters on
load/switch), add a `mouse_movement` variable holding a `Vector2`, and in
`_input()` check for `InputEventMouseMotion` (fires whenever the mouse moves)
and set `mouse_movement = event.relative` — the same relative-movement value
used for camera movement in an earlier episode.

### 4.3 The sway function

Create `sway_weapon(delta)` and run it every frame in `_physics_process()`:

1. **Clamp** the mouse movement with the resource's min/max — use
   `Vector2.clamp()`, not the scalar `clamp()`; the vector version gives a
   better result here. The episode uses **-20 to 20**.
2. **Position X:** lerp from the current X position toward the default weapon
   position **minus** the mouse movement × the position adjustment variable.
   The episode's adjustment is **0.07** (to decrease intensity), and the lerp
   alpha is the sway-speed-position variable, set to **0.1** — every frame the
   position moves 10% closer to the desired value.
3. **Position Y:** same principle, but **add** instead of subtract to flip the
   movement direction.
4. **Rotation:** same process for the Y and X rotations — lerp every frame from
   the current value toward a mouse-movement-adjusted value, using the rotation
   adjustment and rotation sway-speed variables.
5. Run `sway_weapon()` every frame.

### Values given

- Mouse-movement clamp: **-20 to 20**.
- Position adjustment multiplier: **0.07**.
- Sway speed (position): **0.1** (10% closer per frame).
- ⚠️ The episode gives **no numeric values for the rotation adjustment or sway
  speed (rotation)** — tune them to match the position feel.

### Notes

- The episode notes a dedicated weapon state machine could be added later to
  run alongside the movement state machine; for now the sway function lives in
  the `initiate_weapon` script.
- The lag is the point: without it the weapon is static inside the camera and
  looks wrong when the player moves.

---

## 5. Weapon Idle Animation

Source: Episode E22 "Weapon Idle Animation" — https://www.youtube.com/watch?v=ARKJSJnwPMs
Transcript: ~/workspace/try-hards-godot/references/godot-fps-project/transcripts/e22-weapon-idle-animation.txt
Related: E21 (the sway function this hooks into), E23 (separates idle from movement sway).

### What it is

A procedural idle animation: the weapon mesh drifts slightly in position and
rotation while the player is not moving, built from two sine waves plus a
`NoiseTexture` sampled at the player's world position. Because it is code, not
a hand-made animation, the same setup scales to every weapon via per-weapon
parameters.

### Setup

Assumes the sway system from E21 exists: a `sway_weapon()` function in the
initiate-weapon script that lerps the weapon mesh's X/Y position and X/Y
rotation from mouse movement.

### 5.1 Per-weapon parameters (weapon resource script)

Add three export variables to the weapon resource so each weapon can tune its
own idle motion. The episode's defaults are:

- `idle_sway_adjustment` — scales the noise contribution. Default **10**.
- `idle_sway_rotation_strength` — scales the rotation contribution. Default
  **300**.
- `random_sway_amount` — scales the sine-wave strength. Default **5**.

(The episode also mentions a `scale` export that "should have been added
earlier"; it is loaded in the same place but is not part of the idle motion.)

### 5.2 Variables (initiate-weapon script)

- `sway_noise`: a `NoiseTexture` resource.
- `sway_speed`: overall idle animation speed.
- `random_sway_x`, `random_sway_y`: the computed wave values.
- `random_sway_amount`, `idle_sway_adjustment`,
  `idle_sway_rotation_strength`: copied from the weapon resource in
  `load_weapon()`.
- `time`: accumulated time driving the sine waves.

### 5.3 Noise from player position

```gdscript
func get_sway_noise() -> float:
    # Sample the noise texture at the player's world X/Y position.
    # Returns a value between -1 and 1.
    # Only run this in-game; running it in the editor spams warnings every frame.
    var player_position: Vector3 = player.global_position
    return sway_noise.get_noise_2d(player_position.x, player_position.y)
```

Sampling at the world position means the randomization changes as the player
moves around the level.

### 5.4 Two offset sine waves

Inside `sway_weapon()`, accumulate `time += delta`, then:

- Wave 1: `sin(time * 1.5 + noise / random_sway_amount)` — the `1.5`
  multiplier makes this wave quicker.
- Wave 2: `sin(time - noise / random_sway_amount)` — no speed multiplier, and
  the noise is subtracted instead of added.

The two waves are deliberately offset (different frequency and different noise
sign) so the result is not a predictable, repetitive loop. The noise value used
here is `get_sway_noise() * idle_sway_adjustment`.

### 5.5 Add the waves to the existing sway

Add `random_sway_x` / `random_sway_y` to the weapon's X/Y position lerp, and
add `random_sway_y * idle_sway_rotation_strength` (and the same for X) to the
rotation lerp. The mouse sway still runs on top of this; the idle motion is
purely additive.

### Tuning tip

Add a `reset` boolean to the initiate-weapon script that re-runs
`load_weapon()` when ticked in the editor, so you can tweak the three resource
values and reload them without restarting the game.

### Pitfalls

- The episode does not give numeric defaults for `sway_speed` — tune it by eye.
- The author notes this script will eventually become a weapon state machine
  and the code cleaned up; for now the idle logic lives in the initiate-weapon
  script.

---

## 6. Weapon Bobbing Animation

Source: Episode E23 "Weapon Bobbing Animation" — https://www.youtube.com/watch?v=a5ZZhNG6P2U
Playlist: The Godot FPS Project (Make An FPS in Godot 4)
Transcript: ~/workspace/try-hards-godot/references/godot-fps-project/transcripts/e23-weapon-bobbing-animation.txt
Related: E22 (idle motion this separates from), E21 (the sway function extended here), godot-fps-controller (the movement states that drive the bob).

### What it is

A procedural bob: while the player moves, the weapon sways left–right and
bounces up–down like a walking gait. The episode first refactors the E22 sway
code so idle and movement animation can be controlled separately from the
player movement states, then adds the bob on top.

Assumes the E21/E22 sway + idle setup exists in the initiate-weapon script,
and the player movement state machine (idle, walking, sprinting, crouching,
sliding, jumping, falling states extending a shared `player_movement_state`
base).

### 6.1 Split idle out of `sway_weapon()`

Add an `is_idle: bool` parameter to `sway_weapon(delta, is_idle)`:

- Mouse-look sway runs regardless of the flag.
- All idle logic (`get_sway_noise()`, the `time` accumulation, the random-sway
  waves, and adding them to the position/rotation lerps) moves inside
  `if is_idle:`, with an `else:` branch that runs the same position/rotation
  lerps minus the random-sway terms.
- Stop calling `sway_weapon()` every frame from the weapon script itself — the
  states will call it instead.

### 6.2 Give the states access to the weapon script

1. Add `class_name WeaponController` to the initiate-weapon script (the episode
   notes it should probably be renamed, since it now does far more than
   initiate the weapon). The class name gives typed autofill for its functions
   and variables.
2. In the FPS controller script, add
   `@export var weapon_controller: WeaponController` and assign the weapon node
   in the scene — the typed export filters the picker to only that node.
3. In the shared `player_movement_state` base script, add
   `var weapon: WeaponController` and set it in `_ready()` from
   `player.weapon_controller`, alongside the existing player and
   animation-player references. Every state extending the base then inherits
   the reference.

### 6.3 Call sway from the states

In each state's process/update function, call
`weapon.sway_weapon(delta, is_idle)`:

- Idle state: `is_idle = true` (idle + look sway run).
- Walking, sprinting, crouching states: `is_idle = false` (look sway only, no
  random idle motion).
- Sliding, jumping and falling are deliberately left out — the episode says
  they may want a different treatment of the sway, but adding the same line to
  those states works if you want it.

### 6.4 The bob function

Add `weapon_bob(delta, bob_speed: float, horizontal_bob_amount: float, vertical_bob_amount: float)`
to the weapon controller. It uses a `time` value accumulated with `delta`:

- Horizontal (left–right): `sin(time * bob_speed) * horizontal_bob_amount` —
  multiplying time by speed raises the wave frequency; multiplying the whole
  result by the amount raises the amplitude.
- Vertical (bounce): `abs(cos(time * bob_speed)) * vertical_bob_amount` —
  cosine (not sine) plus `abs()` turns the up–down wave into a bounce: the
  weapon is lowest when it is furthest left or right, and highest in the middle
  of the swing. Using sine for both axes would just move the weapon diagonally.

Do **not** set the weapon position directly from this function. Store the
result in a `weapon_bob_amount: Vector2` variable (default `Vector2.ZERO`) and
add `weapon_bob_amount.x` / `.y` into the existing position lerps in the
non-idle branch of `sway_weapon()`, so the bob composes with the sway and the
weapon's base position instead of fighting them.

### 6.5 Per-state tuning

Give each movement state three export variables — `weapon_bob_speed`,
`weapon_bob_horizontal`, `weapon_bob_vertical` (floats) — and pass them to
`weapon_bob()` instead of hard-coded values. The episode's stated defaults:

| State | Speed | Horizontal | Vertical |
|---|---|---|---|
| Walking | 6 | 2 | 1 |
| Sprinting | 8 | more than walking (no exact number given) | more than walking (no exact number given) |
| Crouching | 2 | less than walking (no exact number given) | less than walking (no exact number given) |

Idle gets no bob at all. The episode's exact sprint/crouch horizontal and
vertical values are not stated — only the speeds (8 and 2) and the direction
(sprint more, crouch less).

### Pitfalls

- A pure sine on both axes produces a diagonal slide, not a bob — the cosine +
  `abs()` on the vertical axis is what makes the bounce.
- The bob must be added inside the position lerp, not applied as a direct
  position set, or it will override the sway and base position every frame.

---

## 7. Procedural Movement Animation Hierarchy (Part 3 brief)

Source: "Godot FPS Tutorial: Animations and Movement Effects (Part 3)" — structured brief pasted by Patrick 2026-12-08 02:46 WAT (no video link given). Objective: adding procedural movement animations and weapon reload states to enhance game "juice" (weight and momentum). Environment: Godot 4.6.
Related: E21–E23 (same procedural viewmodel-motion pattern, different node shape), E26–E27 (recoil node placement).

### What it is

The Part 3 brief's approach to procedural movement animation: instead of
putting all motion on the weapon script, build an `Animations` node hierarchy
under the `Camera3D` — a `transform` node and a `recoil` node as children —
driven by a dedicated `weapons_animations` script. This is the same pattern as
the E21–E23 sway/idle/bob stack and the E26 recoil node, expressed as a node
hierarchy rather than a single controller script.

### Structure

```
Camera3D
└── Animations (Node3D)
    ├── Transform (Node3D)   # procedural movement motion (bob/sway)
    └── Recoil (Node3D)      # recoil kick
        └── WeaponRig → Weapon → weapon mesh
```

### Rules

- Keep procedural motion (bob/sway) and recoil on **separate nodes/layers** so
  they compose instead of fighting — the same layering rule as the E26 recoil
  node sitting above the camera while the E27 positional recoil sits under the
  weapon.
- The `weapons_animations` script is assigned to the animation node hierarchy
  and drives the procedural motion effects.
- Movement logic is refactored to `_physics_process` (the brief writes
  `physicsprocess`); `AnimationPlayer` nodes are assigned to weapon and hand
  objects within the player scene, with 'Editable Children' enabled for weapon
  and hand nodes (they are instanced scenes — without it the AnimationPlayer
  wiring cannot be edited in place).
- Godot 4.6 in the tutorial vs 4.7.2 in the Try Hards project — the concepts
  map directly.

---

## 8. Shooting Raycasting Setup

Source: Episode E24 "Shooting Raycasting Setup" — https://www.youtube.com/watch?v=uH6yeUUVQdE
Playlist: The Godot FPS Project (Make An FPS in Godot 4)
Transcript: ~/workspace/try-hards-godot/references/godot-fps-project/transcripts/e24-shooting-raycasting.txt
Related: E25 (turns the hit point into a bullet hole), godot-fps-ui-debug (the crosshair that pairs with shooting).

### What it is

A basic hitscan (raycast) shooting mechanic. When the player clicks, a ray is
cast from the centre of the screen through the camera; the engine reports what
it hit, where, and the surface normal. The alternative — physics projectiles —
is noted as much more complicated and is not covered here.

Assumes the weapon controller script from E21–E23 and the player state machine
exist. The shooting input is wired into the idle player state only in this
episode; other states do not shoot yet.

### 8.1 Input action

Project Settings → Input Map → add action `attack` (named `attack` rather than
`shoot` because melee weapons may use it later), bound to the left mouse button.

Test it first: in the idle player state,
`if Input.is_action_just_pressed("attack"): print("You attacked")` — the same
pattern the states already use for their other inputs.

### 8.2 The `attack()` function (weapon controller script)

The ray needs a space, an origin and an end point.

```gdscript
func attack() -> void:
    var camera: Camera3D = <your camera reference>
    var space_state: PhysicsDirectSpaceState3D = camera.get_world_3d().direct_space_state

    var screen_center: Vector2 = get_viewport().size / 2
    var origin: Vector3 = camera.project_ray_origin(screen_center)
    var end: Vector3 = origin + camera.project_ray_normal(screen_center) * 1000

    var query := PhysicsRayQueryParameters3D.create(origin, end)
    query.collide_with_bodies = true
    var result: Dictionary = space_state.intersect_ray(query)
```

Notes on each piece:

- **Camera reference:** the episode gets it through a Global singleton —
  `player` reference, then the player's `camera_controller`. In your own
  project, any valid `Camera3D` reference works.
- **Origin is the screen centre, not the gun.** The gun mesh is oddly
  positioned and rotated and moves with the player; the crosshair at the centre
  of the screen is the true aim point.
- **Ray length is 1000** (the episode's value, in metres).
- `collide_with_bodies = true` makes the ray hit physics/static bodies.
  `collide_with_areas` and a collision mask can also be set on the query; the
  episode does not use them.

Call `attack()` from the idle player state when the `attack` action is pressed,
replacing the test print.

### 8.3 Reading the result

`intersect_ray()` returns a Dictionary with (at least) these keys: `position`,
`normal`, `face_index`, `collider_id`, `collider`, `shape`, `rid`. If the ray
hits nothing, the result is empty.

**Guard against a miss:** only use the result when it is non-empty —
`if result:` — otherwise accessing `result["position"]` errors when you shoot
at the sky.

### 8.4 Visual test — spawn a marker at the hit point

To prove the ray works, the episode spawns a small red, unshaded sphere (a
`MeshInstance3D` in its own saved scene, "raycast test") at the hit position:

```gdscript
# Preload the marker scene once at the top of the script.
var raycast_test: PackedScene = preload("res://.../raycast_test.tscn")

func test_raycast(position: Vector3) -> void:
    var instance := raycast_test.instantiate()
    get_tree().root.add_child(instance)   # root of the scene, NOT the weapon
    instance.global_position = position
    await get_tree().create_timer(3.0).timeout
    instance.queue_free()
```

Call it from `attack()` with `result["position"]` (inside the `if result:`
guard).

Two gotchas the episode hits while testing:

- **Add the marker to the scene root, not to the weapon.** Added to the weapon
  it inherits the weapon's movement and follows the gun around.
- **A 3-second timer + `queue_free()`** keeps the level from filling up with
  markers. `await get_tree().create_timer(3.0).timeout` is the Godot 4 way to do
  a one-off delay in code.

### Pitfalls

- Objects with no collider are shot straight through — the ray only reports
  what it collides with, and only in the layers the query checks.
- The `intersect_ray` result is a Dictionary; access fields by key
  (`result.get("position")`), not as properties.
- This episode's shooting is idle-state only. Moving the `attack` call into the
  FPS controller or a weapon state machine is flagged as future work.

---

## 9. Easy Bullet Decals

Source: Episode E25 "Easy Bullet Decals" — https://www.youtube.com/watch?v=Xt1WsjM9_TI
Playlist: The Godot FPS Project (Make An FPS in Godot 4)
Transcript: ~/workspace/try-hards-godot/references/godot-fps-project/transcripts/e25-bullet-decals.txt
Related: E24 (the raycast and spawn function this builds on).

### What it is

Replaces the E24 test sphere with a real bullet-hole decal: a `Decal` node that
projects a 2D bullet-hole image onto whatever surface the ray hit, oriented to
that surface's normal, then fading out instead of vanishing.

Assumes the E24 setup: `attack()` raycasts from the screen centre and spawns a
scene at `result["position"]`.

### 9.1 The decal scene

Take the E24 "raycast test" scene and swap its contents:

1. Delete the sphere `MeshInstance3D`.
2. Add a `Decal` node as the scene root.
3. Add a bullet-hole texture to the decal's **albedo** slot. The episode uses a
   public-domain image from opengameart.org, dropped into the project's
   textures folder. A `Decal` can also take normal, emission, roughness and
   metallic textures — the episode uses albedo only.
4. Set the decal **size to ~0.1 m** (a Vector3 — the decal projects in three
   dimensions even though the image is 2D).

A `Decal` projects its image along its **Y axis** by default. That default
orientation is the source of the rotation fix in step 9.3 — keep it in mind.

### 9.2 Pass the surface normal

Rename `test_raycast()` to `bullet_hole()` and give it a second parameter, the
hit normal:

```gdscript
func bullet_hole(position: Vector3, normal: Vector3) -> void:
    var instance := bullet_hole_scene.instantiate()
    get_tree().root.add_child(instance)
    instance.global_position = position
    # ...orientation and fade below...
```

Call it from `attack()` with both `result["position"]` and `result["normal"]`.

### 9.3 Orient the decal to the surface

`look_at()` rotates a node to face a point. The point to face is the hit
position plus the surface normal — a point just in front of the surface, in the
direction the surface faces:

```gdscript
instance.look_at(instance.global_transform.origin + normal, Vector3.UP)
```

That alone is not enough, because of the decal's default Y-axis projection.
After the `look_at`, rotate the decal 90° around its local X axis:

```gdscript
instance.rotate_object_local(Vector3.X, deg_to_rad(90))
```

But only when the surface is **not** horizontal: if the normal points straight
up or straight down, the decal is already correct and the extra rotation breaks
it. So:

```gdscript
if normal != Vector3.UP and normal != Vector3.DOWN:
    instance.rotate_object_local(Vector3.X, deg_to_rad(90))
```

The episode verifies this on a sphere (whose normals point in every direction)
as well as on flat walls and floors.

### 9.4 Fade out instead of popping

Replace the E24 "wait 3 seconds, then free" with a fade:

```gdscript
await get_tree().create_timer(2.0).timeout
var fade: Tween = get_tree().create_tween()
fade.tween_property(instance, "modulate:a", 0.0, 1.5)
await get_tree().create_timer(1.5).timeout
instance.queue_free()
```

So: the decal sits fully visible for 2 seconds, its alpha tweens to 0 over 1.5
seconds, then it is freed. A `Tween` here is a one-off code animation — lighter
than an `AnimationPlayer` for this job.

### Pitfalls

- A decal rotated 90° from its surface shows the image edge-on (a stretched
  sliver) — that is the symptom the `look_at` + conditional X-rotation fixes.
- The decal scene must be added to the scene root, not the weapon (same as
  E24), or it moves with the gun.
- The episode notes you could cap the total number of live decals (freeing the
  oldest when over the cap) — it does not implement that.

---

## 10. Procedural Gun Recoil

Source: Episodes E26 "Procedural Gun Recoil" — https://www.youtube.com/watch?v=adbk8hTfRVM and E27 "Procedural Gun Recoil Part Two" — https://www.youtube.com/watch?v=hND2zO_tXQ4
Transcripts: ~/workspace/try-hards-godot/references/godot-fps-project/transcripts/e26-procedural-gun-recoil.txt and e27-procedural-gun-recoil-part-two.txt
Related: E28 (muzzle flash also listens to `weapon_fired`).

Two halves of one technique. Part 1 (E26) is **rotational** recoil — the whole
view kicks. Part 2 (E27) is **positional** recoil — the gun mesh kicks back.
Both use the same two-lerp pattern and the same `weapon_fired` signal.

### 10.1 The shared pattern

Per frame in `_process(delta)`:

```gdscript
target = target.lerp(ZERO, speed * delta)          # target decays back to centre
current = current.lerp(target, snap_amount * delta) # current chases the target
```

Multiply by `delta` so the behaviour is frame-rate independent. On a shot,
`add_recoil()` does `target += <randomized kick>` — `+=`, not `=`, so rapid fire
accumulates and the gun recovers from wherever it is rather than snapping home
first.

### 10.2 Part 1 — rotational recoil (E26)

**The Recoil node.** In the FPS controller scene, insert a `Node3D` named
`recoil` between the camera controller and the `Camera3D`:

```
CameraController
└── Recoil (Node3D, new)
    └── Camera3D
        └── WeaponRig → Weapon → weapon mesh
```

Rotating the recoil node rotates everything under it — camera and weapon
together — which is exactly the view-kick effect. Zero its transform after
reparenting.

**The recoil script.** Attach a new script, `weapon_recoil`, to the recoil node.

Export variables:

- `recoil_amount: Vector3` — how far the node rotates per shot, per axis.
- `snap_amount: float` — how quickly the current rotation snaps toward the
  target rotation (lerp weight).
- `speed: float` — how fast the target rotation returns to centre (lerp weight).

Internal state: `current_rotation: Vector3`, `target_rotation: Vector3`.

Per-frame loop:

```gdscript
target_rotation = target_rotation.lerp(Vector3.ZERO, speed * delta)
current_rotation = current_rotation.lerp(target_rotation, snap_amount * delta)
basis = Basis.from_euler(current_rotation)
```

The node's rotation is applied via its `basis` from the Euler angles in
`current_rotation`.

**The shot impulse:**

```gdscript
func add_recoil() -> void:
    target_rotation += Vector3(
        randf_range(-recoil_amount.x, recoil_amount.x),
        randf_range(-recoil_amount.y, recoil_amount.y),
        randf_range(-recoil_amount.z, recoil_amount.z)
    )
```

`randf_range(-amount, amount)` per axis gives a different random rotation every
shot — that randomness is the "procedural" part.

**Tuning (E26).** The demo values `recoil_amount` starting at roughly X 1,
Y 0.5, with `snap_amount = 8` and `speed = 4`, proved far too strong and too
random, so they were refined to:

- **X (pitch, up/down): 0.15**, and changed to use the set value directly rather
  than a ± random range — the kick should go *up*, not randomly up *or* down.
- **Y (yaw, left/right): 0.05** — a small random sideways wobble is fine.
- **Z (roll): 0** — the episode drops roll entirely.

The exact demo Z value is not clearly stated in the transcript. The point of
the technique is that these are freely tunable per weapon — the episode stresses
you can dial in any feel without re-animating anything.

**Pitfalls (E26):**

- If all values are zero, nothing visibly happens — set values before testing.
- Randomizing the pitch axis both ways looks wrong (the gun dips down as often
  as it kicks up); keep the vertical kick one-directional.

### 10.3 Part 2 — positional recoil (E27)

**The RecoilPosition node.** In the **weapon scene** (not the FPS controller
scene), add a `Node3D` named `recoil_position` and put the weapon meshes under
it as children, so moving the node moves the mesh (and its shadow mesh). The
episode names it differently from the E26 `recoil` node deliberately, to keep
the two apart.

**The script.** Attach a new script to `recoil_position`. Same shape as E26,
but for position instead of rotation. Export variables:

- `recoil_amount: Vector3`, `snap_amount: float`, `speed: float` — same roles
  as E26.
- `weapon: WeaponController` — reference to the weapon controller, so the
  script can connect to its signal. An export variable works here because the
  node lives in the same scene as the weapon; reaching a node in a *different*
  scene would need a different approach.

Internal state: `current_position: Vector3`, `target_position: Vector3`.

Per-frame loop:

```gdscript
target_position = target_position.lerp(Vector3.ZERO, speed * delta)
current_position = current_position.lerp(target_position, snap_amount * delta)
position = current_position
```

**The shot impulse:**

```gdscript
func add_recoil() -> void:
    target_position += Vector3(
        randf_range(recoil_amount.x, recoil_amount.x * 2),
        randf_range(recoil_amount.y, recoil_amount.y * 2),
        randf_range(-recoil_amount.z, recoil_amount.z)
    )
```

**Local-space axes matter.** The weapon mesh is rotated, so the node's local
axes do not match the global ones. In the episode's setup, local **X is
up/down, Y is back (toward the player), Z is left/right**. Your weapon's axes
may differ — check with the "Use Local Space" toggle in the 3D viewport.
Because of that mapping, X and Y use a **one-directional** range (`amount` to
`amount * 2`) — the gun should kick *up* a little and *back* a set amount, not
randomly forward — while Z (left/right) uses a symmetric range (`-amount` to
`amount`).

**Tuning (E27).** With `snap_amount = 10` and `speed = 20`:

- **X (vertical): 0.1** — keep small; the episode notes you do not want much
  vertical variation.
- **Y (backward): 0.5** — the main kickback.
- **Z (left/right): 0.1**.

Raising Y and Z makes the kick visibly stronger; the episode demonstrates this
by exaggerating both to show the effect, then settling back near the values
above.

**Pitfalls (E27):**

- Do not assume global axes: if your weapon mesh is oriented differently, the
  X/Y/Z roles in `add_recoil()` will be wrong — verify in local space first.
- The episode's recoil values are tuned to its own weapon mesh and scale;
  treat them as a starting point, not a universal preset.

### 10.4 The `weapon_fired` signal (shared by E26, E27, E28)

The weapon is a *child* of the recoil node, so the communication goes child →
parent: use a signal.

1. In the weapon controller script, declare a custom signal (after
   `class_name`, before variables): `signal weapon_fired`. Signals are
   conventionally named in the past tense — the weapon *has fired*.
2. Emit it at the start of `attack()`: `weapon_fired.emit()`.
3. In the recoil script, add `@export var weapon: WeaponController` (the typed
   export from E23) and assign the weapon node in the scene. An export variable
   is the easy way to grab a child node from a parent script.
4. In `_ready()`, connect it: `weapon.weapon_fired.connect(add_recoil)` — note
   the callable has **no parentheses**; you pass the function reference, not a
   call. (Signals can also pass arguments into the connected function; the
   episode does not use that.)

One signal can drive both recoil scripts (and the muzzle flash in §11); each
listener just adds its own callable.

---

## 11. Gun Muzzle Flash

Source: Episode E28 "Gun Muzzle Flash" — https://www.youtube.com/watch?v=K43KQfJlHa4
Playlist: The Godot FPS Project (Make An FPS in Godot 4)
Transcript: ~/workspace/try-hards-godot/references/godot-fps-project/transcripts/e28-gun-muzzle-flash.txt
Related: E26 and E27 (the `weapon_fired` signal this listens to; the muzzle node lives in the same weapon scene as the E27 `recoil_position` node).

### What it is

A muzzle flash with two parts: an `OmniLight3D` that blinks on for a fraction
of a second, and a `GPUParticles3D` burst that gives the flame/flare look. Like
the E26/E27 recoil scripts, it is a small single-purpose component script that
listens to the `weapon_fired` signal — no `_process()` needed.

Assumes the E26 `weapon_fired` signal exists in the weapon controller and is
emitted in `attack()`.

### 11.1 The node structure

In the weapon scene, add a `Node3D` named `muzzle_flash`, positioned just in
front of the muzzle (the light and particles must originate at the barrel
opening, slightly ahead of it, so the flash lights the gun and the flame pops
out of the muzzle). Give it two children:

- `OmniLight3D`
- `GPUParticles3D`

### 11.2 The script

Attach a `muzzle_flash` script to the node. Export variables:

- `weapon: WeaponController` — reference to the weapon controller.
- `flash_time: float` — how long the light and particles flash. Default
  **0.05** seconds.
- `light: OmniLight3D` — the light node.
- `emitter: GPUParticles3D` — the particle node.

The episode prefers export-variable references over `@onready` path references:
if you move a node later, an export reference survives while a hard-coded path
breaks. Assign them in the inspector (the typed exports filter the picker to
the right node types).

The flash function:

```gdscript
func add_muzzle_flash() -> void:
    light.visible = true
    emitter.emitting = true
    await get_tree().create_timer(flash_time).timeout
    light.visible = false
```

In `_ready()`: `weapon.weapon_fired.connect(add_muzzle_flash)` — same pattern
as E26/E27, callable without parentheses. Note the light is **not** turned back
off by a second timer on the emitter: the particles are a short burst (see
§11.4), so `emitting = true` just retriggers the burst each shot.

**The light must start off** (`visible = false` in the scene), or it will be
lit when the game starts.

### 11.3 The light

Position it just in front of the muzzle. The episode uses a warm orange-yellow
colour (the default white is too cold) and suggests raising the range/energy to
taste — no numeric values are given for colour, energy or range. Test it with
the emitter commented out first to confirm the blink works before building the
particles.

### 11.4 The particle burst

This is the fiddliest part; the settings live in several different places.

**Draw pass:** In the `GPUParticles3D` Draw Passes, set Pass 1 to a `QuadMesh`
(a plane that always faces the camera — a camera-facing sprite), size **0.05**.

**Process material:** Create a `ParticleProcessMaterial` and set:

- **Gravity: 0** (default 9.8 makes particles rain down).
- **Initial velocity:** minimum **0.5** (the episode does not state a maximum
  value). Direction: in the episode's rotated local space, X −1 moves the
  particles *up*; set "Local Coords" on so the direction follows the gun's
  orientation.
- **Spawn angle:** add a spread between a negative and positive angle (the
  episode does not state the range) so the particles do not all leave at the
  same angle.
- **Explosiveness: 1** — all particles emit at once instead of trickling out.
- **Lifetime: 0.05** — matched to `flash_time`, so the burst lasts exactly as
  long as the light.

**Material (on the QuadMesh):** Create a `StandardMaterial3D` and set
**Billboard → Particle Billboard** so each quad faces the camera. For the flash
look, use a `GradientTexture2D` as the albedo texture: fill set to square (the
episode prefers this over radial for the pointed corners), centred, orange,
with the alpha faded at the edges and **Transparency → Alpha** enabled. Copy
the same gradient texture into the **emission** texture slot and raise the
emission energy (no value given), and set **roughness to 0** for extra shine.
You can substitute any downloaded or hand-made flash texture.

**One-shot:** the episode notes the emitter *should* eventually be one-shot
(fire once per trigger, then stop) but does **not** set that in this episode —
it leaves the emitter running while tuning, and relies on the short lifetime
plus re-triggering `emitting = true` per shot.

### Pitfalls

- The particle settings are scattered across the draw pass, process material
  and quad material — easy to miss one (especially the billboard mode, which
  lives in the quad's material, and gravity, which lives in the process
  material).
- If the emitter is left emitting continuously while you tune, particles spray
  constantly — that is deliberate during setup, but confirm the burst only fires
  on shots when you are done.
- The episode's velocity direction (X −1 = up) depends on its own weapon
  orientation; check yours in local space.

---

## 12. Reload States (Half vs Full Reload)

Source: Part 3 brief — "Godot FPS Tutorial: Animations and Movement Effects (Part 3)", structured brief pasted by Patrick 2026-12-08 02:46 WAT (no video link given). Objective: adding procedural movement animations and weapon reload states to enhance game "juice" (weight and momentum). Environment: Godot 4.6.
Related: §7 (the same brief's procedural animation hierarchy).

### What it is

Reload logic driven by bullet count: two reload animations — `reloadhalf`
and `reloadfull` — with associated audio samples, chosen by how many bullets
remain when the reload starts.

### The rule

Use conditional checks on the bullet count (`if count > 0`) to determine which
reload animation/sound to play:

- **Half reload (`reloadhalf`)** — bullets remain in the weapon (a tactical
  reload; rounds are still in the chamber). Play the `reloadhalf` animation
  and its audio sample.
- **Full reload (`reloadfull`)** — the weapon is empty (`count == 0`). Play the
  `reloadfull` animation and its audio sample.

### Implementation

- Script variables hold the `reloadhalf` and `reloadfull` animations (mapped
  from `AnimationPlayer` nodes assigned to the weapon and hand objects — see
  §7 for the 'Editable Children' requirement on instanced weapon/hand nodes).
- Configure the associated audio samples alongside each animation.
- The brief gives no numeric values (reload durations, bullet counts, audio
  clip names) — wire the animations and sounds by name and tune durations in
  the AnimationPlayer.
- In Try Hards terms this maps to: tactical reload (rounds still in the
  chamber) vs full reload (empty). It is a later one-thing-at-a-time piece,
  not part of the live FPV fix.

---

## 13. Majikayo Weapon Manager & Weapon Resource (M11)

Source: Majikayo M11 "Godot Modular Weapon System Tutorial | Weapon Manager & Resource Setup" — https://www.youtube.com/watch?v=d_563u7JTL8
Playlist: Godot FPS Tutorial (Majikayo Games) — https://youtube.com/playlist?list=PLbuK0gG93AsHID1DDD1nt4YHcdOmJvWW1
Transcript: ~/workspace/research_notes/majikayo-fps-20261208/transcripts/11-d_563u7JTL8.en.srt
Related: §3 (the E20 resource system — same idea, different shape), §14 (the clip shader this manager calls on equip), §19–§20 (the melee and projectile subclasses), §21 (the AnimationTree hold states this manager drives).

### What it is

Majikayo's alternative to the E20 system. Same core idea — one weapon scene,
one Resource per weapon — but with three differences that matter:

1. **The manager is a separate plug-in node**, not part of the player script:
   a `WeaponManager` (`Node3D`) added as a child of the `CharacterBody3D`,
   so weapon logic stays out of the character controller (separation of
   concerns). It reaches what it needs through `@export` variables
   (`bullet_raycast`, `player`), so it can be dropped onto another
   controller as long as those exports are filled.
2. **The resource holds logic, not just data.** `WeaponResource`
   (`class_name weapon_resource`, extends `Resource`) stores damage,
   models, poses, animation names and sounds — *and* functions like
   `on_trigger_down()`, `on_trigger_up()`, `on_equip()`, `on_unequip()`,
   `fire_shot()`, `reload_pressed()`. The author models this on Garry's Mod
   scripted weapons: a base weapon defines default behaviour, and a subclass
   (melee, projectile) overrides just the functions it changes.
3. **View model AND world model are both first-class.** The view model is the
   hands+gun the player sees; the world model is the gun other players (and
   mirrors/third-person cameras) see.

### 13.1 Structure

- `WeaponManager` scene: `Node3D` root + an `AudioStreamPlayer` child (all
  weapon sounds play through this one player).
- On the player: a `Node3D` **view model container** as a child of the
  `Camera3D`, and a **world model container** — a `BoneAttachment3D` on the
  player model's `Skeleton3D`, attached to the `hand_r` bone.
- A `RayCast3D` named `bullet_raycast` as a child of the camera, pointing
  `-Z`. Its `target_position` is set in code (see §13.5).
- The manager's exports: `bullet_raycast: RayCast3D`, `player`,
  `current_weapon: WeaponResource`, `allow_shoot: bool` (default `true` —
  set it false while the player is clicking on HUD elements so a HUD click
  doesn't fire the gun), and `view_model_container` / `world_model_container`
  (`Node3D`).

### 13.2 The weapon resource

`weapon_resource.gd`, `class_name weapon_resource`, extends `Resource`.
Exports (Deagle example values where stated):

- `damage` — default **10**.
- `view_model` / `world_model` — the PackedScenes (the Deagle view model is
  the hands+gun GLB; the world model is the gun-only GLB).
- `view_model_pose` / `view_model_rotation` / `view_model_scale` and the same
  three for the world model — per-weapon placement. Workflow: spawn the model
  into the container by hand in the editor, position/rotate it with the camera
  preview (or from outside first person, which is easier for rotation), then
  right-click → Copy Value on the transform and paste it into the resource
  fields. Scale for the Deagle is **1, 1, 1**.
- Animation-name exports: `view_idle_anim`, `view_equip_anim`,
  `view_shoot_anim`, `view_reload_anim`. The Deagle's are **"idle"**,
  **"unholster"** (equip), **"shoot"**, **"Reload"** (capital R).
- Sound exports: `shoot_sound`, `reload_sound`, `unholster_sound` (CC0
  sounds from freesound.org, collected in the author's weapons asset pack).
- Ammo exports (see §13.6): `current_ammo`, `magazine_capacity`,
  `reserve_ammo`, `max_reserve_ammo`, `auto_fire: bool`,
  `max_fire_rate` in **milliseconds**, default **50**.

Create a weapon by right-clicking a folder → Create New Resource → pick the
`weapon_resource` type → save (e.g. `deagle.tres`) and fill in the exports.

### 13.3 Equipping: `update_weapon_model()`

Called in `_ready()` and whenever `current_weapon` changes. It:

1. Instantiates `current_weapon.view_model` into the view model container
   and `world_model` into the world model container (both guarded: skip if
   the container or the model is unset), and stores the instances in
   `current_weapon_view_model` / `current_weapon_world_model`.
2. Applies the resource's pose/rotation/scale to each spawned model.
3. Sets `current_weapon.weapon_manager = self` so the resource can call back
   into the manager (sounds, animations, muzzle flash, tracers).
4. Sets `current_weapon.is_equipped = true` (the setter fires
   `on_equip()` — see §13.4).
5. Plays the equip animation, then queues idle (see §13.4).
6. Re-applies the view/world model layer masks (see §13.7) — equip is the
   moment a new model appears, so masks must be refreshed here, not only in
   `_ready()`.

⚠️ **FLAG — values shown only on screen, not in captions:** the Deagle's
exact pose/rotation numbers are copy-pasted on camera and never spoken —
position by eye with the camera preview, as in E20.

### 13.4 Trigger, equip and animation hooks (setter-driven)

The resource tracks two booleans with setters:

- `trigger_down` — setter: if the value changed, store it, then call
  `on_trigger_down()` (now true) or `on_trigger_up()` (now false).
- `is_equipped` — setter: same pattern, calling `on_equip()` /
  `on_unequip()`.

The manager drives them from `_unhandled_input()`:

```gdscript
# Input actions: "shoot" (left mouse button), "reload" (R) — add in
# Project Settings → Input Map.
if event.is_action_pressed("shoot"):
    current_weapon.trigger_down = true
if event.is_action_released("shoot"):
    current_weapon.trigger_down = false
if event.is_action_pressed("reload"):
    current_weapon.reload_pressed()
```

Guard both with `current_weapon != null` and `is_inside_tree()`.

**Animation helpers** (live on the manager, called by the resource):

- `play_anim(name, finished_callback, cancelled_callback)` — safety-checks:
  return (treating the animation as instantly finished) if there is no
  `AnimationPlayer` on the view model or it has no animation of that name.
  Otherwise it records the last-played animation and the two callbacks,
  clears the queue, and plays. If an animation is already playing when a new
  one is requested, the old one is cancelled and its `cancelled_callback`
  fires.
- `queue_anim(name)` — wrapper around `AnimationPlayer.queue()`: plays the
  named animation when the current one finishes.
- `current_anim_changed()` — connected to the view model's
  `AnimationPlayer.animation_changed` signal; when the animation switches to
  the queued one, the finished callback of the previous animation fires.
- `get_animation()` — returns the player's current animation name, or `""`
  if there is no player / nothing playing.

Typical flow: `on_equip()` plays `view_equip_anim` then queues
`view_idle_anim`; `fire_shot()` plays `view_shoot_anim` then queues idle.
Because `play_anim` cancels, shooting mid-reload cancels the reload
animation — and the reload's cancelled callback is what stops the ammo from
being granted (see §13.6).

**Sound helpers** (manager): `play_sound(sound)` sets the `AudioStreamPlayer`
stream only if it isn't already that sound, then plays; `stop_sounds()`
stops it. The resource calls `weapon_manager.play_sound(shoot_sound)` from
`fire_shot()`.

### 13.5 Shooting: raycast, impulse, damage

The bullet raycast is a `RayCast3D` child of the camera:

- Set `target_position = Vector3(0, 0, -abs(raycast_distance))` — the episode
  uses a distance of **9999**, and warns that very large distances can hit
  floating-point precision issues in the physics engine.
- After changing the target position, call `force_raycast_update()` — the
  raycast otherwise only updates on the next physics step, so a changed range
  (different guns) would not take effect immediately.

On `fire_shot()`, after the raycast updates:

```gdscript
if bullet_raycast.is_colliding():
    var collider = bullet_raycast.get_collider()
    var normal = bullet_raycast.get_collision_normal()
    var point = bullet_raycast.get_collision_point()
    if collider is RigidBody3D:
        collider.apply_impulse(point - collider.global_position,
                               -normal * 5.0 / collider.mass)
    if collider.has_method("take_damage"):
        collider.take_damage(damage)
```

- **Impulse:** applied at the hit point relative to the body, in the
  negative-normal direction, scaled by `5 / mass`. The author keeps the
  force at **5** — higher felt ridiculous, especially with automatic weapons
  flinging objects around.
- **Damage is duck-typed:** anything with a `take_damage(amount)` method can
  be hurt — the same `has_method` pattern as E24, but with the method on the
  target rather than a health component. The episode's test dummy is a
  `RigidBody3D` (mass **10**, centre of mass lowered so it bobbles instead of
  toppling) with `take_damage(amount)`: `hp -= amount`, `queue_free()` at
  `hp <= 0`, and a `Label3D` above its head showing the HP (remember to cast
  the number to a string). Dummy HP in the demo is **50** against the Deagle's
  10 damage.

### 13.6 Ammo, fire rate, reload

- Fire gate in `on_trigger_down()`: fire only if
  `Time.get_ticks_msec() - last_fire_time >= max_fire_rate` **and**
  `current_ammo > 0`. `last_fire_time` starts at **9999** (never fired).
  Each shot sets `last_fire_time` and decrements `current_ammo`.
  Deagle: magazine capacity **7**, starting ammo **7**, reserve ammo **999**.
- `on_process()` hook: the resource defines `on_process(delta)`; the manager
  calls it every frame from its own `_process()` when a weapon is equipped.
  It handles **auto-fire**: if `trigger_down` and `auto_fire` and the fire
  rate has elapsed and ammo remains, fire; if the trigger is down and ammo is
  0, call `reload_pressed()` (auto-reload on empty, like most shooters).
- `get_amount_can_reload()`:
  `min(magazine_capacity - current_ammo, reserve_ammo)` — if the player only
  has 3 reserve rounds, a 7-round mag only gets 3. An `infinite ammo` option
  fills the mag without subtracting from reserve.
- `reload_pressed()` guards: if already playing the reload animation, return
  (spamming R must not restart the reload); if `get_amount_can_reload()`
  is 0, return. Otherwise:
  `play_anim(view_reload_anim, finished_callback = reload, cancelled_callback = stop reload sound)`,
  then `queue_anim(view_idle_anim)` and play the reload sound.
- `reload()` (the finished callback): `current_ammo += amount_can_reload`;
  `reserve_ammo -= amount_can_reload`. Ammo is granted **only when the
  animation finishes** — shooting mid-reload cancels the animation, the
  cancelled callback fires, and no ammo is granted (Counter-Strike-style
  reload cancel).
- Trying to shoot with 0 ammo also triggers `reload_pressed()` automatically.

### 13.7 Hiding view/world models from the wrong cameras (layers)

Visual instances have a render layer (default 1); cameras have a layer mask.
Majikayo's scheme, applied recursively with
`find_children("*", true, false)` (recursive, `owned = false` — GLB meshes
are not "owned") from the player `_ready()` and on every equip:

- **World model → layer 2 only.** The first-person camera has layer 2
  disabled, so the player never sees the gun at their feet; third-person
  cameras have it enabled.
- **View model → layer 9 only.** The third-person camera (and any mirror
  camera) has layer 9 disabled, so the floating first-person gun never shows
  up in mirrors or in the third-person view.
- View models have shadows disabled (`cast_shadow` off) — a view model
  shouldn't cast a shadow into the world, since the world model already does.

⚠️ The layer numbers (2 and 9) are the author's constants; any free layers
work as long as every camera's mask matches. Remember every extra camera
(mirrors, security cameras) needs the view-model layer disabled too.

### 13.8 Majikayo vs E20 — which shape to use

| | E20 (§3) | Majikayo M11 |
|---|---|---|
| Manager | `initiate_weapon` script on the weapon scene | Separate `WeaponManager` node, child of the player |
| Resource | Data only | Data **+** behaviour (hooks, `fire_shot`, reload) |
| Subclassing | Swap resource values | Subclass the resource and override functions (melee §19, projectile §20) |
| Animations | Played by the manager | Played through the resource via manager helpers, with finished/cancelled callbacks |
| Shooting | Raycast from screen centre in code | `RayCast3D` node on the camera, `force_raycast_update()` |

Use M11's shape when you want per-weapon behaviour (a knife that slashes, a
rocket that spawns a projectile) without branching in one big manager script;
use E20's when a single data-driven weapon script is enough.

---

## 14. Majikayo Viewmodel Clip Shader (M12)

Source: Majikayo M12 "Godot 4.3 Weapon View Model Clip Shader Tutorial + Shader Transform Pipeline Overview" — https://www.youtube.com/watch?v=v6lKjUHjH4c
Transcript: ~/workspace/research_notes/majikayo-fps-20261208/transcripts/12-v6lKjUHjH4c.en.srt
Related: §2 (E19 Solution B — the same idea; M12 is the fuller explanation
with the Godot 4.3 Z-buffer change and the FOV rewrite), §13 (the manager
calls this on equip).

### What it is

Majikayo's alternative to the E19 shader fix, with two upgrades: it handles
the **Godot 4.3 Z-buffer flip**, and it can rewrite the weapon's **FOV**
independently of the camera. The author ships a ready-made helper plus the
shader file (linked in the video description — the exact shader lines are
**not** in the captions, so copy them from the description/GitHub rather than
reconstructing from this section).

### 14.1 The drop-in helper

`apply_clip_and_fov_shader_to_view_model(view_model_node, fov = -1)`:

- Takes the spawned view-model `Node3D` and an optional FOV. Pass **-1** to
  leave the FOV at the camera's default.
- Replaces **all** materials in the view model with a `ShaderMaterial` using
  the author's `weapon_clip_and_fov_shader.gdshader`, copying the original
  materials' properties over to the new shader material. Call it whenever a
  weapon is equipped (from `update_weapon_model()`, §13.3).
- This is the practical route: the manual route below is only needed if your
  materials are unusual or you want to understand the shader.

### 14.2 Manual route (one mesh)

1. On the imported model, **Make Local**, then **Make Unique** on the mesh.
2. In the mesh's Surfaces, find the `StandardMaterial3D`, right-click →
   **Convert to Shader Material**, open the shader.
3. Edit `vertex()` as in §14.3–14.4. Repeat for every mesh in the model —
   which is why the helper in §14.1 exists.

### 14.3 The Z-clip fix (the core of it)

The vertex pipeline, in order: **model space** (VERTEX as authored, e.g. in
Blender) → multiply by `MODEL_VIEW_MATRIX` → **view/camera space** → multiply
by `PROJECTION_MATRIX` → **clip space** → perspective division
(`clip.xyz / clip.w`) → **normalized device coordinates** (NDC, -1 to 1;
anything outside is clipped).

The fix, in `vertex()` after computing the clip-space position:

```glsl
POSITION.z = mix(POSITION.z, POSITION.w, 0.9);
```

- Mixing `z` toward `w` means after the perspective division (`z / w`) the
  depth becomes ~1 — the near plane — so the weapon draws in front of
  everything and never clips into walls.
- **Godot 4.3+ mixes toward `POSITION.w`; Godot 4.2 and below mixed toward
  `0.0`.** Godot flipped the Z-buffer (1 is now near, 0 is far) for precision
  / Z-fighting benefits. Using the old `0.0` target on 4.3+ puts the weapon
  *behind* everything.
- **Mix factor 0.9, not 0.999:** the author found higher values produced
  visible artifacts on the model; 0.9 was the sweet spot in practice.
- The author notes the same trick can be done in the fragment shader
  (compute NDC from the view-space vertex, mix depth toward 1.0), but he saw
  weird lighting artifacts around the edges that way — the vertex version is
  the one to use.

### 14.4 The FOV rewrite

The projection matrix stores the FOV in its `[0][0]` and `[1][1]` entries:

- `[0][0] = 1 / (aspect * tan(fov / 2))`
- `[1][1] = 1 / tan(fov / 2)`

Add a `uniform float view_model_fov` to the shader; only rewrite the matrix
when the passed value is **> 0** (hence the -1 default meaning "don't
change"). The rewrite computes `tan(fov / 2)` from the uniform (converting
degrees to radians, halving for the half-angle) and the aspect ratio from the
viewport size (`viewport_size.x / viewport_size.y`), then writes the two
entries. Demo value: the knife at **54** FOV looks different from the
camera's FOV while still never clipping.

⚠️ **FLAG — shader lines shown only on screen / in the description file,
not in captions:** the exact `vertex()` code and the FOV-rewrite lines are
not printed in the transcript. Use the author's shader file from the video
description; the mechanism above is the description to implement from, not
the literal code.

### 14.5 Majikayo vs E19

E19 §2 Solution B does the same Z-squish but predates the 4.3 Z-buffer flip
and gives no FOV rewrite; M12 is the version to use on Godot 4.3+, and it
adds the per-weapon FOV uniform. The dummy-shadow-mesh workaround from E19
still applies if you use dynamic spotlights (reversed shadows were not
re-tested in M12).

---

## 15. Majikayo Bullet Decals with Object Pooling (M13)

Source: Majikayo M13 "Godot 4.3 Bullet Decals Tutorial: Object Pooling" — https://www.youtube.com/watch?v=CJe86ymMVoY
Transcript: ~/workspace/research_notes/majikayo-fps-20261208/transcripts/13-CJe86ymMVoY.en-orig.srt
Related: §9 (E25 simple decals — M13 replaces the spawn-and-fade approach
with a reusable pool and adds debris particles), §19 (knife decals reuse the
texture override).

### What it is

Majikayo's alternative to E25. Two differences: decals are **pooled and
reused** instead of spawned and freed (with a cap, so a long session can't
accumulate thousands of nodes), and each decal carries a **one-shot debris
particle burst**. Decals are also **parented to the object hit**, so a decal
on a moving car or crate moves with it.

### 15.1 The decal scene

Root `Decal` node + a `GPUParticles3D` child for debris:

- **Decal:** bullet-hole PNG (author's weapons asset pack) in the albedo
  slot. Size **0.086** — deliberately very thin, so the projection doesn't
  bleed onto neighbouring objects. The texture fades to transparent toward
  its edges, which also helps.
- **Debris particles:** `QuadMesh` draw pass, `StandardMaterial3D` with
  Billboard → **Particle Billboard**, colour grey **(59, 59, 59)**.
  Process material: spawn angle **0–360°**, velocity direction **(0, 1, 0)**
  (up and out), initial velocity **0.1–1**, gravity **-2** (down from the
  default 9.8 — the debris should barely fall), angular velocity max **31**,
  **one_shot = true**, amount **3**, explosiveness **0.69**, lifetime
  **0.43 s**.
  ⚠️ **FLAG:** the transcript's quad-size numbers are garbled by the auto
  captions ("decrease it to 04 025") — the size is small (a few centimetres);
  set it by eye.

### 15.2 The pool: `bullet_decal_pool`

A plain class (not a Node — no scene, no `_ready`):

```gdscript
class_name bullet_decal_pool
static var decal_pool: Array = []
static var max_bullet_decals: int = 5  # demo value; use ~1000 in a real game
static func spawn_bullet_decal(global_position, normal, parent, basis,
                               texture_override = null) -> void:
```

Static vars/functions mean any script can call
`bullet_decal_pool.spawn_bullet_decal(...)` without an instance. Logic:

1. **Pool full:** if `decal_pool.size() >= max_bullet_decals` and the oldest
   entry (`decal_pool[0]`) is still a valid instance, `pop_front()` it,
   `push_back()` it (now the newest), `reparent()` it to the new parent, and
   reuse it at the new position.
2. **Room in the pool:** instantiate the preloaded decal scene, add it as a
   child of `parent`, `push_back()` it.
3. **Stale entry:** if the oldest entry is *not* a valid instance (its node
   was freed elsewhere), remove it from the pool so invalid entries don't
   clog it up.
4. Set the decal's global transform (see §15.3), set
   `particles.emitting = true` (one-shot, so it fires once on spawn), and
   apply `texture_override` to the decal's albedo texture if one was passed.

The cap is the point: without it, a player shooting for 20 minutes builds an
enormous node array and the game lags. With the pool, old decals are recycled
and decals otherwise stay forever.

### 15.3 Orientation

**Version 1 (bullet holes):** build the rotation from a quaternion arc:

```gdscript
var q := Quaternion(Vector3.UP, normal)  # rotate from "up" to the surface normal
decal.global_transform = Transform3D(Basis(q), global_position)
```

The decal's natural "up" is rotated onto the wall normal, so it lies flush
on the surface.

**Version 2 (direction-dependent decals — knife slashes):** a plain
bullet-hole looks the same at any rotation, but a slash must align with the
camera/swipe direction. So `spawn_bullet_decal` also takes the shooter's
**basis** (the bullet raycast's `global_basis` — the camera basis works too):

1. Rotate the decal basis 90° about X so it faces +Z.
2. Set the decal's global transform from the passed basis + hit position —
   now it is aligned with the camera.
3. Multiply by `Basis(Quaternion(current_global_basis.y, normal))` — rotate
   the decal's current up direction onto the surface normal, preserving the
   camera alignment.
4. If `texture_override` is set, assign it to the decal's albedo texture.

Call site (from the weapon's raycast hit): pass the raycast collision point,
the collision normal, the collider (as parent), and
`bullet_raycast.global_basis`.

### 15.4 Majikayo vs E25

| | E25 (§9) | Majikayo M13 |
|---|---|---|
| Lifetime | Fade out after 2 s, then free | Permanent until recycled by the pool |
| Count | Unbounded (a cap is suggested, not built) | Hard cap via the pool (`max_bullet_decals`) |
| Parent | Scene root (stays put) | The object hit (moves with it) |
| Orientation | `look_at` + conditional 90° X-rotation | Quaternion arc UP → normal; v2 adds camera-basis alignment |
| Extra | — | One-shot debris particle burst per decal |
| Variants | One texture | `texture_override` per call (knife slashes, §19) |

---

## 16. Majikayo Muzzle Flash & Bullet Tracers (M14)

Source: Majikayo M14 "Godot 4.3 Muzzle Flash & Bullet Tracers Tutorial" — https://www.youtube.com/watch?v=vWHHXq8NAYw
Transcript: ~/workspace/research_notes/majikayo-fps-20261208/transcripts/14-vWHHXq8NAYw.en.srt
Related: §11 (E28 muzzle flash — particles + light; M14 is particles-only,
plus tracers, which E28 does not cover), §13 (the manager functions that
spawn these).

### What it is

Two effects, both spawned from the weapon's **muzzle** — a marker node at the
barrel opening (see §16.1). The muzzle flash is a one-shot particle burst
(no light, unlike E28); the tracer is a `RibbonTrailMesh` that flies from the
muzzle to the hit point and deletes itself.

### 16.1 Marking the muzzle

The Deagle view model has a node called **`muzzle`** inside it. The author
made it in Blender as a plane scaled to zero (an empty marker that exports
cleanly in GLB). Alternative in Godot: open the GLB as an inherited scene,
add a `Node3D` named `muzzle` at the front of the barrel, save over the GLB.

On equip, the manager finds it:

```gdscript
current_weapon_view_model_muzzle = view_model_container.find_child("muzzle", true, false)
```

`find_child(pattern, recursive=true, owned=false)` — `owned=false` because
GLB-instanced nodes aren't "owned". Every `_process`, the manager moves its
muzzle-flash particle node to the muzzle's current position so the flash
tracks the gun (including recoil). `show_muzzle_flash()` just sets
`emitting = true` on that node. The flash node lives on the `WeaponManager`
and starts non-emitting.

### 16.2 Muzzle flash (GPUParticles3D scene)

- **Draw pass:** `QuadMesh`, size **0.3**. `StandardMaterial3D`: Billboard →
  **Particle Billboard**, Transparency → **Alpha**, albedo colour white at
  low alpha (⚠️ the transcript's alpha number is garbled — "make my 10
  transparency"; treat as ~10% opacity and tune by eye), emission enabled
  with colour **FFC300** and emission energy **4.1**.
- **Texture:** Kenny white smoke texture (CC0, in the author's asset pack).
- **Process material:** gravity **0**, spawn angle **0–360°** (random
  orientation each shot so it never looks identical), **Local Coords ON** —
  without this the particles lag behind the recoiling gun; with it they
  follow the gun.
- **Emitter:** amount **1**, explosiveness **0**, lifetime **0.1 s**,
  **one_shot = true**. Deliberately subtle — one quick puff, not a fireball.

### 16.3 Bullet tracer (`RibbonTrailMesh` scene)

Root `MeshInstance3D` with a `RibbonTrailMesh`:

- **Mesh:** section segments **2** (the minimum for a flat ribbon), section
  length **0.5** — so the ribbon is 1 m long. Mesh size **0.13**
  (transcript: "0.03 or actually 0.13"). Offset the mesh in **-Z** from the
  scene origin — that end is the front of the tracer.
- **Material:** `StandardMaterial3D`, transparency enabled, cull mode
  **disabled**. Albedo = a vertical `GradientTexture2D`, height **256**:
  yellow **FFFF6E** on one side, orange **D27200** on the other, edges fully
  transparent (add gradient points at the ends and zero their alpha) so it
  reads as a glowing wisp. Copy the same gradient into the **emission**
  slot.
- **Script** (built-in, on the scene root):

```gdscript
@export var target_position: Vector3
@export var speed: float
@export var tracer_length: float = 1.0   # 2 sections × 0.5 m
@export var max_lifetime_ms: int = 5000
@onready var spawn_time: int = Time.get_ticks_msec()

func _process(delta):
    var diff: Vector3 = target_position - global_position
    var step: Vector3 = diff.normalized() * speed * delta
    step = step.limit_length(diff.length())  # never overshoot the target
    global_position += step
    if (target_position - global_position).length() <= tracer_length \
       or Time.get_ticks_msec() - spawn_time > max_lifetime_ms:
        queue_free()
```

  The 5-second lifetime is a safety net so a tracer fired into the sky
  doesn't fly forever. Speed in the worked example is **75 m/s** (⚠️ stated
  as an example in the narration, not necessarily the author's final value —
  tune to taste).

### 16.4 Spawning the tracer: `make_bullet_trail(target_position)`

On the `WeaponManager`, called from the weapon resource's `fire_shot()`:

1. Only run if the current weapon has a muzzle marker — a tracer appearing
   from the middle of the screen instead of the barrel looks wrong.
2. `direction = (target_position - muzzle.global_position).normalized()`;
   `start = muzzle.global_position + direction * 0.25` — start a quarter
   metre ahead of the muzzle; appearing exactly at the muzzle looked
   unnatural to the author.
3. Only spawn if the target is a reasonable distance ahead (Half-Life does
   this too — no tracer for point-blank shots at a wall right in front of
   you; a tiny blip looks worse than none).
4. Instantiate the tracer scene, add it as a **sibling of the player**
   (`player.get_parent().add_child(...)`), set `global_position = start`,
   `target_position = target`, then `look_at(target_position)` — the
   tracer's -Z must point at the target, which is why the mesh is offset in
   -Z in §16.3.
5. **Target position:** if the raycast hit something, the collision point;
   otherwise the raycast's far end (`raycast.global_transform *
   target_position`).

**Every-other-shot rule:** keep a `num_shots_fired` counter on the weapon;
only spawn the tracer when `num_shots_fired % 2 == 0`. The author copied
this from Half-Life: a tracer on every shot (especially on SMGs) becomes a
constant stream of yellow lines; every other shot reads as more realistic
and less noisy.

### 16.5 Majikayo vs E28

E28 (§11) pairs an `OmniLight3D` blink with a particle burst and has no
tracers; M14 is particles-only for the flash (no light — simpler, cheaper)
and adds the whole tracer system. The `weapon_fired`-signal wiring from E28
still applies — in Majikayo's shape the calls go through the manager's
`show_muzzle_flash()` / `make_bullet_trail()` from `fire_shot()` instead.

---

## 17. Majikayo Recoil & Spray Pattern (M15)

Source: Majikayo M15 "Godot 4.3 Recoil & Spray Pattern Tutorial" — https://www.youtube.com/watch?v=5ZDX_abdrHk
Transcript: ~/workspace/research_notes/majikayo-fps-20261208/transcripts/15-5ZDX_abdrHk.en.srt
Related: §10 (E26/E27 procedural recoil — M15 is a different model: it
rotates the actual player view along a designed spray pattern instead of
kicking separate recoil nodes), §13 (the manager's `apply_recoil()`).

### What it is

Counter-Strike-style recoil: each gun has a **designed spray pattern**
(a `Curve2D` traced from a reference image), and firing walks the player's
view along that pattern, plus a small random component. The recoil lives in
the **character controller script, not the weapon manager** — the author
wants non-weapon events (e.g. an explosion) to be able to recoil the view
too.

### 17.1 The recoil state (character controller)

```gdscript
var target_recoil: Vector2
var current_recoil: Vector2
var recoil_apply_speed: float
var recoil_recovery_speed: float
```

- `add_recoil(pitch: float, yaw: float)` — `target_recoil += Vector2(pitch, yaw)`.
  Sign conventions on this controller: **positive yaw rotates left**
  (positive Y is left, not right, as you might expect) and **positive pitch
  is up**.
- `update_recoil(delta)` — called every frame from `_process()`:
  1. `target_recoil = target_recoil.lerp(Vector2.ZERO, recoil_recovery_speed * delta)`
     — when the player stops shooting, the target drifts back to zero.
  2. `current_recoil = current_recoil.lerp(target_recoil, recoil_apply_speed * delta)`
     — the actual view chases the target.
  3. `recoil_difference = current_recoil - previous_recoil` (saved before
     step 2) — the amount the view moved *this frame*.
  4. Rotate the `CharacterBody3D` by `recoil_difference.y` (yaw) and the
     `Camera3D` by `recoil_difference.x` (pitch). Clamp the camera's X
     rotation to **±90°** (the same clamp as mouse look) so recoil can't flip
     the view behind the player. Mirror the pitch onto the third-person
     camera if you have one.
- `get_current_recoil() -> Vector2` — accessor so the weapon manager can
  read the recoil without depending on the controller's internals (the
  manager checks `player.has_method("get_current_recoil")` first, keeping
  the manager portable to other controllers).
- Basic use: the weapon's `fire_shot()` calls
  `player.add_recoil(0.1, 0)` — a straight-up kick of **0.1** pitch. On its
  own this looks wrong (a perfectly straight vertical line), which is why
  the spray pattern exists.

### 17.2 The spray pattern (`Curve2D` on the weapon resource)

1. Make a throwaway 2D scene, add a `Path2D`, click **Add Points** and trace
   the pattern — the author traced the Counter-Strike P90 pattern from a
   Google image (up, then sideways at the top, then back toward centre).
   Any pattern works; make your own per gun.
2. Add `spray_pattern: Curve2D` as an export on the weapon resource, then
   copy the `Path2D`'s curve and paste it into the resource. The 2D scene
   can then be deleted; to edit later, paste the curve back into a `Path2D`.
3. **Y is inverted:** in 2D, +Y is down, so a pattern that goes "up" has
   *negative* Y values — and positive pitch is up for the player. The
   application code must negate the Y (see §17.3).

### 17.3 `apply_recoil()` (weapon manager)

```gdscript
var heat: float = 0.0  # rises per shot, decays when not shooting

# every _process:
heat = maxf(0.0, heat - delta * 10.0)

func apply_recoil() -> void:
    var spray := Vector2.ZERO
    if current_weapon.spray_pattern:
        var idx := int(heat) % current_weapon.spray_pattern.get_point_count()
        spray = current_weapon.spray_pattern.get_point_position(idx)
        spray *= SMALL_VALUE  # pattern is in pixel space (e.g. -71, 116)
    var random := Vector2(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0)) * SMALL_VALUE
    var total: Vector2 = spray + random
    player.add_recoil(-total.y, -total.x)  # negate both (see below)
    heat += 1.0
```

- **Heat** indexes the pattern: `int(heat) % point_count` cycles through the
  curve's points as the player keeps firing, looping forever. Heat decays at
  **10 per second** when not shooting, so a pause resets the pattern.
- **Scale:** the curve is drawn in pixel space, so its values are huge in
  angular terms — multiply by a very small value before applying.
  ⚠️ **FLAG — the exact multipliers are shown only on screen, not in
  captions:** both the spray-pattern scale and the random-recoil scale are
  described only as "a very small value". Do not invent numbers; read them
  off the video frame or tune by eye.
- **Negations:** X is negated because positive yaw is left on this
  controller (pattern +X should kick right); Y is negated because 2D +Y is
  down while positive pitch is up.
- **No pattern = pure random recoil.** And a simple straight-up recoil is
  just a `Curve2D` with a single point at **(0, -200)** in Y (which negates
  to +pitch), plus the random component. The author suggests exposing the
  randomness as an export multiplier per weapon; he leaves it a constant.
- Call `apply_recoil()` from the weapon resource's `fire_shot()`.

### 17.4 Recoiling the bullet direction too

Source games also deflect the *shot*, not just the view: set the bullet
raycast's rotation to `get_current_recoil()` (via the manager wrapper, which
returns `Vector2.ZERO` if the player has no recoil). As recoil builds, the
ray strays a little and accuracy drops — a small touch the author says feels
better. This is optional.

### 17.5 Majikayo vs E26/E27

| | E26/E27 (§10) | Majikayo M15 |
|---|---|---|
| What moves | Separate `recoil` / `recoil_position` nodes (camera + gun mesh) | The player body + camera themselves rotate |
| Pattern | Random kick per shot (two-lerp decay) | Designed `Curve2D` spray pattern + small random, indexed by heat |
| Recovery | Target lerps to zero | Same two-lerp shape (target → zero, current → target) |
| Bullet spread | None | Raycast rotated by current recoil |
| Scope | Weapon-only | Controller-level, so explosions etc. can use `add_recoil()` too |

---

## 18. Majikayo Knife Weapon: Backstab & Blood Splatter (M16)

Source: Majikayo M16 "Godot 4.3 Knife Weapon Tutorial | Backstab & Blood Splatter Effects" — https://www.youtube.com/watch?v=Ixi3dQb5HTI
Transcript: ~/workspace/research_notes/majikayo-fps-20261208/transcripts/16-Ixi3dQb5HTI.en.srt
Related: §13 (the base `WeaponResource` this subclasses), §15 (the decal
texture override), §20 (the same subclass pattern for projectiles).

### What it is

The first subclass of `WeaponResource`: a melee weapon that reuses the base
shooting code (raycast, damage, sounds) but strips out everything a knife
doesn't need, adds hit/miss sounds, a short range, a knife-slash decal, a
**backstab** check (dot product against the victim's facing), and a
procedural **blood splatter** particle effect.

### 18.1 `melee_weapon_resource`

New file `melee_weapon_resource.gd`, `class_name melee_weapon_resource`,
extends `weapon_resource` (the M11 base class). New exports:

- `max_hit_dist: float` — default **2.3** for the knife (the base raycast
  distance is 9999; a melee weapon only reaches arm's length). Adjust per
  melee weapon.
- `miss_sound` — the whoosh played when the swing hits nothing. Guns play
  the same sound hit or miss; melee weapons need a separate miss sound.

Override `fire_shot()` by copying the base version and pruning:

- **Remove:** recoil, muzzle flash, ammo handling (a knife has no ammo).
- **Keep:** raycast update, impulse/damage, animation, `last_fire_time`.
- **Sound logic changes:** the hit sound plays only *inside* the
  `is_colliding()` branch; the miss branch plays `miss_sound`.
- **Fire rate:** set `max_fire_rate` to roughly the swing animation's
  duration — **500 ms** for the knife — otherwise the knife becomes a
  machine gun. (The author caught this by testing: it "didn't look right"
  until the rate matched the animation.)
- **Animations:** the author's knife model (public domain, in the asset
  pack) has three animations — idle/wait, strike/shoot, draw/equip. Set the
  three animation-name exports accordingly.
- **Knife decal:** when spawning the bullet decal (§15), pass the preloaded
  knife-slash PNG as `texture_override` so a slash leaves a knife wound,
  not a bullet hole.

The knife resource is created like any other weapon resource (same view /
world model pose workflow as §13.2); the world model is the same knife GLB.
⚠️ **FLAG:** the knife's exact view/world pose numbers are shown only on
screen ("pause the video and copy them") — not in the captions.

### 18.2 Backstab

On the victim (the M11 test dummy / any NPC), add `take_backstab_damage(amount)`
alongside `take_damage(amount)`. The demo implementation just multiplies by
**10** and calls the normal damage function — front hit **10** damage, backstab
**100** (dummy HP 70: a front hit leaves 60, a backstab kills).

Detection, in the melee `fire_shot()` after the raycast hits:

```gdscript
var ray_direction: Vector3 = (hit_position - raycast.global_position).normalized()
var facing: Vector3 = -collider.global_basis.z  # -Z is forward (Blender default)
var alignment: float = ray_direction.dot(facing)
if alignment > 0.4 and collider.has_method("take_backstab_damage"):
    collider.take_backstab_damage(damage)
else:
    collider.take_damage(damage)  # normal hit
```

- **Dot product refresher** (the episode explains it): for normalized
  vectors, the dot product is 1 when they point the same way, 0 when
  perpendicular, -1 when opposite. The attacker's ray direction and the
  victim's facing coincide only when the attacker is behind the victim (the
  ray had to travel in the victim's facing direction to hit them from
  behind).
- **Threshold 0.4:** counts as a backstab when the vectors are "mostly"
  aligned — the author describes it as roughly a 45° cone behind the
  victim; lower it for a more generous backstab, raise it for stricter.
  Anything above 0 still means "behind-ish".
- **Optional stricter check:** transform the raycast's global position into
  the victim's local space —
  `collider.global_transform.affine_inverse() * raycast.global_position` —
  and require local Z > 0 (since -Z is forward, +Z is behind). This proves
  the shooter is physically behind, not just facing the same way.
- **Convention warning:** this assumes **-Z is forward** for your
  characters (Blender default, and the author's setup). If your characters
  face +Z, flip the sign.
- The `has_method` guard means some enemies (e.g. zombies) can simply not
  implement `take_backstab_damage` and never be backstabbed.
- A CS-style right-click heavy attack (different animation) is mentioned as
  a natural extension but **not implemented** in the episode.

### 18.3 Blood splatter (procedural Visual Shader)

A `GPUParticles3D` scene (`blood_splatter.tscn`), triggered on a backstab
hit (preloaded in the melee resource, instantiated, added as a child of the
hit object, positioned at the raycast hit point):

- **Draw pass:** `QuadMesh`.
- **Material:** `ShaderMaterial` with a **Visual Shader**. Vertex: a
  Billboard node set to **Particle Billboard**, model-view matrix connected.
  (Quirk: the billboard sometimes doesn't update in the editor until the
  node is resized — the author suspects a Godot bug.)
- **Fragment (the blood texture, built from nodes):**
  1. Radial `GradientTexture2D` — white centre fading to black at the edge
     (a soft circle).
  2. `FastNoiseLite` noise texture, fractals **off**.
  3. Multiply circle × noise, with the spot texture first raised to the
     **power of 5** (darkens/sharpens the blotch).
  4. Multiply the result (vec3) by a red colour constant.
  5. Alpha: float constant **0.943** → through a "minus one" (invert) node
     → into the **alpha scissor threshold**, blend mode **multiply**.
  The result is an irregular dark-red blotch. Noise frequency controls the
  blotch size.
- **Process material:** spawn angle **0–360°**, gravity reduced, speed
  spread at maximum, explosiveness at maximum.
  ⚠️ **FLAG — most particle numbers are shown only on screen, not in
  captions:** the gravity value, the exact speed spread and the quad size
  are never spoken. The episode's values are "maximum" / "reduced" only —
  tune by eye.
- **Self-cleanup:** `one_shot = true`; in `_ready()`, connect the
  `GPUParticles3D.finished` signal to `queue_free` (the signal only fires
  with one-shot on), and set `emitting = true` so it fires once on spawn.
  The author credits an earlier Visual Shader tutorial for the blood-texture
  construction (linked on screen in the video).

---

## 19. Majikayo Rocket Launcher & Explosion (M17)

Source: Majikayo M17 "Godot 4.3 Rocket Launcher & Explosion Effect Tutorial | Rocket Jump Mechanics" — https://www.youtube.com/watch?v=kDQ8Ks9AHQw
Transcript: ~/workspace/research_notes/majikayo-fps-20261208/transcripts/17-kDQ8Ks9AHQw.en.srt
Related: §13 (the base `WeaponResource`), §18 (the same subclass pattern),
§15 (the explosion's decal uses the same fade idea).

### What it is

The second subclass of `WeaponResource`: weapons that fire a **physics
object** instead of a raycast hit — a rocket launcher and (briefly, at the
end) a grenade. The episode builds the projectile resource, the rocket
`RigidBody3D`, and a reusable **explosion effect** scene (decal + sound +
two particle systems + an `Area3D` that shoves bodies away — which is what
makes **rocket jumping** work).

### 19.1 `projectile_weapon_resource`

New file `projectile_weapon_resource.gd`, `class_name
projectile_weapon_resource`, extends `weapon_resource`. New exports:

- `projectile: PackedScene` — the scene to spawn (rocket, grenade, ...).
- `projectile_relative_velocity: Vector3` — launch velocity, relative to the
  aim direction; **-Z is forward**.
- `projectile_relative_spawn_position: Vector3` — where the projectile
  appears, relative to the aim; set slightly **in front** of the player so a
  `RigidBody3D` rocket doesn't spawn inside/touching the player and explode
  immediately.
- `projectile_relative_spawn_rotation: Vector3` — usually zero.

Override `fire_shot()` by copying the base version and pruning:

- **Remove:** bullet tracers, direct `take_damage` / `apply_impulse`,
  bullet decals (the projectile does all of that when it explodes).
- **Keep:** recoil (optional — the author keeps it for the RPG), ammo,
  sounds, animations.

### 19.2 Spawn safety: the raycast becomes a feeler

The bullet raycast is repurposed — it no longer shoots, it checks whether
the intended spawn point is safe:

1. Set the raycast's `target_position` to the intended relative spawn
   position (not just its Z — the whole vector).
2. If the raycast collides, the spawn point is inside/behind a wall. Clamp
   the relative spawn position to the collision point converted back into
   raycast-local space:
   `raycast.global_transform.affine_inverse() * collision_point`, then
   shorten its length by **0.5** as a buffer so the projectile doesn't clip
   the wall.
3. Spawn: instantiate the projectile, add it as a **sibling of the player**,
   then:
   ```gdscript
   projectile.global_transform = raycast.global_transform * Transform3D(
       Basis.from_euler(projectile_relative_spawn_rotation),
       relative_spawn_position)
   projectile.linear_velocity = raycast.global_basis * projectile_relative_velocity \
       + player.velocity
   ```
   Adding the player's velocity matters: a sprinting player shouldn't run
   into their own rocket.

### 19.3 The RPG resource and the rocket

- RPG resource: current ammo **11**, magazine capacity **11**,
  `auto_fire` off, max fire rate increased a lot (longer between shots —
  ⚠️ the exact value is shown only on screen).
- Rocket scene: `RigidBody3D` with the missile GLB (model scale **0.258**),
  a capsule collision shape fitted around it, `gravity_scale = 0` (rockets
  fly straight), **continuous collision detection ON** (predicts impacts
  instead of correcting after the fact — important for small fast bodies),
  **contact monitoring ON**, `max_contacts_reported = 1`.
- Rocket script: in `_integrate_forces(state)` (a
  `PhysicsDirectBodyState3D`), if `state.get_contact_count() > 0`, call
  `explode_projectile(normal, collider)`. A `_process` timer explodes the
  rocket after **10 seconds** regardless, so a rocket fired into the sky
  doesn't fly forever.
- ⚠️ `get_contact_local_normal()` / `get_contact_local_position()` return
  **global** coordinates despite the "local" names (the author verified
  this; his test bodies weren't rotated, so treat it as observed-on-his-
  setup, not guaranteed).

### 19.4 The explosion effect scene (reusable)

`Node3D` root, used by both the rocket and the grenade:

- **Decal:** explosion texture, size **2** wide × **0.1** thin. An
  `AnimationPlayer` animation **`fade_out_decal`**, **5 s** long: decal
  modulate alpha stays 1 until **3.5 s**, then fades to 0 by 5 s — the scorch
  mark lingers ~4 s, then fades.
- **AudioStreamPlayer:** explosion sound (Freesound, in the asset pack).
- **Area3D** + sphere `CollisionShape3D`, radius **3.5 m** — the blast
  radius. The area's mask must include the layers of everything the blast
  should affect (the author's player is on layer 2).
- **Smoke particles** (`GPUParticles3D`): `QuadMesh` **4×4**,
  `StandardMaterial3D` particle billboard, Kenny white smoke texture,
  normal map = `NoiseTexture2D` + `FastNoiseLite`, bump strength **2.7**,
  noise scale **0.42**, colour grey **(0.3, 0.3, 0.3)**, vertex colour
  **"use as albedo" ON** (required for colour-over-lifetime). Process
  material: spawn rotate-Y **0–360°**, velocity spread max, velocity
  **0.5–1.5**, angular velocity **9–11**, gravity **0**, linear accel
  **0.1, 1.2** (⚠️ the transcript's numbers here are garbled by auto
  captions — "linear Excel .1.2" — treat as approximate), alpha curve
  (`CurveTexture`) fading out over the particle lifetime, amount **32**,
  lifetime **2.3 s**, explosiveness max, randomness increased,
  **one_shot = true**.
- **Fire particles:** duplicate the smoke system, **Make Unique (recursive)**
  on the quad mesh and process material so edits don't affect the original.
  Quad **2×2** (smaller — it's the core), albedo pure white, colour ramp
  gradient **yellow → red** over lifetime (fire is yellow at its hottest,
  then red), alpha curve starting opaque then fading out, amount **12**,
  lifetime **0.5 s**, spawn velocity **0.35–0.75**, one_shot.
- **Script** (`_ready`): play `fade_out_decal`, set both emitters
  `emitting = true`, play the explosion sound, then:
  ```gdscript
  await get_tree().physics_frame
  await get_tree().physics_frame   # TWO frames — see below
  push_away_objects()
  get_tree().create_timer(<lifetime>).timeout.connect(func(): queue_free())
  ```
  The double `await physics_frame` is load-bearing and unexplained: with
  zero or one frame, `Area3D.get_overlapping_bodies()` returns nothing
  because the area hasn't registered overlaps yet; the author tested that
  two frames are needed and doesn't know why (possibly a Godot quirk/bug).

### 19.5 `push_away_objects()` — blast force, rocket jump, damage

```gdscript
for body in area_3d.get_overlapping_bodies():
    var fake_pos := body.global_position
    if body is CharacterBody3D:
        fake_pos.y += 1.0  # bias the blast upward so victims go up, not sideways
    var force_div: float = body.mass if body is RigidBody3D else 4.0
    force_div = maxf(force_div, 0.01)  # never divide by ~zero
    var direction: Vector3 = (body.global_position - global_position).normalized()
    var distance: float = (body.global_position - global_position).length()
    var falloff: float = clampf(1.0 - distance / max_explosion_distance, 0.0, 1.0)
    var blast: Vector3 = direction * lerpf(0.0, explosion_force, falloff) / force_div
    if body is RigidBody3D:
        body.apply_impulse(blast)
    elif body is CharacterBody3D:
        body.velocity += blast
    if body.has_method("take_damage"):
        body.take_damage(explosion_damage)
```

- `max_explosion_distance` is an export, **3.5** (matches the `Area3D`
  sphere radius) — at 3.5 m the falloff reaches 0, closer is stronger.
- `explosion_damage` is an export, **10**.
- `explosion_force` — ⚠️ **shown only on screen, not in captions**; tune it
  (it's the master scale for the whole blast).
- Heavier `RigidBody3D`s get less push (divided by mass); character bodies
  use a fixed divisor of **4** (they have no mass). The +1 m Y-bias is what
  makes rocket jumping launch the player upward.
- **Rocket jumping works** from this alone: aim at your feet, fire, the
  blast adds upward velocity to the player.

### 19.6 Grenade (sketched, not fully shown)

Same `projectile_weapon_resource`, different projectile scene. Differences
from the rocket: it explodes on a **timer** rather than on impact, and it
**blinks green/red** as the timer runs down. The episode does not walk
through the grenade's script on camera — the script is in the GitHub repo
only. Treat the grenade as "same pattern, timer fuse + blink", not as a
verified recipe.

### 19.7 Practical notes

- **Make Unique for shared scenes:** the RPG's view model and world model
  are the same scene; if you apply the clip shader (§14) to the view model,
  Godot's shared-scene behaviour applies it to the world model too. Right-
  click → **Make Unique** on the world model to break the sharing.
- The author edits GLBs inside Godot (duplicate a fin, mirror its Z
  position/rotation, re-export as GLB) — Godot can round-trip simple mesh
  edits without Blender.

---

## 20. Majikayo AnimationTree Weapon & Movement Blending (M19)

Source: Majikayo M19 "Godot 4.3 AnimationTree for Weapon & Movement Blending | Dynamic Hold Animations" — https://www.youtube.com/watch?v=VIqA0mqmOG8
Transcript: ~/workspace/research_notes/majikayo-fps-20261208/transcripts/19-VIqA0mqmOG8.en.srt
Related: godot-animation-tree (the other skill owns the general
AnimationTree mechanics — M10 in that skill covers the same series' earlier
AnimationTree episode; this section covers only the weapon-hold layering
from M19), §7 (the Part 3 procedural hierarchy — M19 is the
AnimationTree-native way to do the same job), §13 (the manager drives this
tree), §18–§19 (the hold types).

### What it is

The **third-person** side of the weapon system: the player character model
holds each weapon correctly while walking, running, jumping and crouching.
The trick is layering a weapon-hold animation over the movement animation
with a filtered `Blend2`, inside nested state machines — and keeping every
crossfade time identical so the arms never desync from the body.

### 20.1 Restructuring the tree: state machine → BlendTree root

A state machine as the `AnimationTree` root can't layer a second animation
on top. Fix, without rebuilding anything:

1. Right-click the root state machine → **Copy**, clear the root, add a
   **BlendTree** as the new root, paste the state machine inside it.
   Everything keeps working.
2. The reverse works too: select a state machine inside a BlendTree,
   inspector → **⋯ → Copy Resource**, paste it as the tree root.
   Resources can be rearranged freely — the author didn't know this at first
   and flags it as the key workflow tip.

### 20.2 The Blend2 layer

BlendTree root → a **`Blend2`** node with two inputs:

- **Input A:** the movement state machine (walk/run blend spaces, jump,
  crouch — from M10).
- **Input B:** the weapon-hold state machine (§20.3).

Blend amount **0** = movement only, **1** = full weapon hold. The amount is
a tree parameter — right-click the Blend2 node → **Copy Property Path** —
and the manager sets it from code: **0 when no weapon is equipped**, 1
otherwise. Enable **Edit Filters** on the Blend2 and select **only the arm
bones** (hands up through both shoulders) so the hold animation overlays the
arms while the legs and torso keep the movement animation.

**Known limitation:** the arms don't follow the torso when crouching — the
filtered overlay keeps the hands at standing height while the body drops.
The author couldn't find a fix, so he made **separate crouched hold
animations** for every weapon instead.

### 20.3 The weapon-hold state machine (nested)

Three levels, all with matching names so code can address them generically:

```
weapon_hold (state machine)
├── knife / bazooka / pistol / smg / grenade   (one state machine per hold type)
│   ├── standing (state machine)
│   │   ├── wait        (idle hold animation)
│   │   └── shoot       (firing animation)
│   └── crouched (state machine)
│       ├── wait
│       └── shoot
```

- Five hold types in the author's project: **knife, bazooka (rocket
  launcher), pistol, SMG, grenade**. Each weapon resource gets a
  `hold_style` enum with one of these values.
- Every level uses the same state names (`standing`/`crouched`,
  `wait`/`shoot`) in every weapon — the generic shoot-trigger code (§20.6)
  depends on that.
- The movement state machine is restructured the same way (see §20.5) so
  both machines switch stand↔crouch under the same condition.

### 20.4 Conditions vs expressions — use expressions

- A **condition** on a transition (e.g. `is_crouched`) is **local to that
  one state machine**: an `is_crouched` in the knife machine is a different
  property from one in the grenade machine. With five nested machines you'd
  set the same fact five times.
- **Advanced expressions** can read variables from the AnimationTree's own
  script. Add an inline script to the `AnimationTree` with exported
  variables, e.g. `@export var is_crouched: bool = false`,
  `@export var is_sprinting: bool = false`,
  `@export var is_in_air: bool = false`,
  `@export var hold_type: String = ""`. Transitions then use expressions
  like `self.is_crouched == true` / `self.is_crouched == false`,
  `self.is_sprinting == true`, `self.is_in_air == true` — the same variable
  is visible in every nested machine. Update them from the
  `CharacterBody3D` each frame:
  `animation_tree.is_crouched = is_crouched`, etc. (This also replaces a
  big if/else block in the character script that used to pick animations by
  hand.)
- **Hold-type routing** is also expressions, on the transitions *out of*
  each hold-type machine: leaving the bazooka machine when
  `self.hold_type != "bazooka"`, and so on — plus a guard
  `self.hold_type != ""` so an unset hold type defaults to the knife
  machine instead of looping forever.
- The manager drives it: `update_weapon_hold_animations()` (called every
  `_process` from the WeaponManager) reads the current weapon's `hold_style`
  enum and sets the tree's `hold_type` string to match; it also sets the
  Blend2 amount to 0 when unarmed.

### 20.5 The crossfade-sync rule (the episode's main lesson)

**Set the transition/crossfade time to 0.25 s everywhere** — movement
stand↔crouch, weapon-hold stand↔crouch, walk/run blend spaces, jump in/out.
If the times differ, the machines desync: the arms switch to crouch while
the body is still mid-transition (or vice versa) and the hands bend in
impossible directions — worst on jump and on the bazooka, where the author
demonstrates the glitch on camera.

To make sync achievable, the author **restructured the movement state
machine to mirror the weapon-hold one**: only two top states, `standing`
and `crouched`, switching on `self.is_crouched`. Inside `standing` live
the walk and run blend spaces (switching on `self.is_sprinting`) and the
jump state (on `self.is_in_air`); inside `crouched` live the crouch-walk
blend space and crouch jump. Both machines now have exactly two states
switching under the same condition at the same 0.25 s — so they can never
drift apart. (Moving the blend spaces means updating their parameter paths
in code — the blend-position updates move to the new locations.)

### 20.6 Triggering the shoot animation from code

No direct transition is needed for shooting. The manager exposes
`trigger_weapon_shoot_world_animation()`, called from every weapon
resource's `fire_shot()` (base, melee and projectile):

1. Get the root weapon-hold machine's `AnimationNodeStateMachinePlayback`.
2. Get the current node name as a string — that's the active hold type
   (e.g. `"knife"`).
3. Descend to the current `standing`/`crouched` machine (same names
   everywhere), get *its* playback, and `travel("shoot")`.
4. The `shoot → wait` transition is set to **"at end"** (automatic): when
   the shoot animation finishes it returns to `wait` on its own.

Because every weapon's machines share the same state names, one function
triggers the right shoot animation for whatever is equipped.

---

## Source map

| Section | Source |
|---|---|
| §1 Weapon Setup Positioning | E18 — e18-weapon-setup-positioning.txt |
| §2 Fix Clipping and FOV | E19 — e19-fix-weapon-clipping-fov.txt |
| §3 Modular Weapon System | E20 — e20-modular-weapon-system.txt |
| §4 Sway (looking) | E21 — e21-animating-weapons-when-looking.txt |
| §5 Idle Animation | E22 — e22-weapon-idle-animation.txt |
| §6 Bobbing Animation | E23 — e23-weapon-bobbing-animation.txt |
| §7 Procedural Animation Hierarchy | Part 3 brief (pasted, no video link) |
| §8 Shooting Raycasting | E24 — e24-shooting-raycasting.txt |
| §9 Bullet Decals | E25 — e25-bullet-decals.txt |
| §10 Procedural Gun Recoil | E26 + E27 — e26/e27-procedural-gun-recoil(-part-two).txt |
| §11 Muzzle Flash | E28 — e28-gun-muzzle-flash.txt |
| §12 Reload States | Part 3 brief (pasted, no video link) |
| §13 Majikayo Weapon Manager & Resource | M11 — 11-d_563u7JTL8.en.srt |
| §14 Majikayo Viewmodel Clip Shader | M12 — 12-v6lKjUHjH4c.en.srt |
| §15 Majikayo Bullet Decals (Pooling) | M13 — 13-CJe86ymMVoY.en-orig.srt |
| §16 Majikayo Muzzle Flash & Tracers | M14 — 14-vWHHXq8NAYw.en.srt |
| §17 Majikayo Recoil & Spray Pattern | M15 — 15-5ZDX_abdrHk.en.srt |
| §18 Majikayo Knife (Backstab, Blood) | M16 — 16-Ixi3dQb5HTI.en.srt |
| §19 Majikayo Rocket Launcher & Explosion | M17 — 17-kDQ8Ks9AHQw.en.srt |
| §20 Majikayo AnimationTree Weapon Blending | M19 — 19-VIqA0mqmOG8.en.srt |

All transcripts under ~/workspace/try-hards-godot/references/godot-fps-project/transcripts/ (E-series) and ~/workspace/research_notes/majikayo-fps-20261208/transcripts/ (M-series).
