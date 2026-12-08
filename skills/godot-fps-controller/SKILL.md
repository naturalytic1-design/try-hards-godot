---
name: godot-fps-controller
description: >
  Build a complete Godot 4 FPS movement controller: CharacterBody3D base
  controller (2 m capsule, nested camera, ±90° pitch clamp), crouching with a
  headroom check, and a full finite state machine for idle, walking, sprinting,
  crouching, sliding, jumping, double jump, variable jump strength, jump
  animations, and falling. Merged from The Godot FPS Project episodes E01–E02
  and E07–E17 plus the FPS Controller blueprint. Use as the single reference
  for first-person movement in Try Hards or any Godot 4 FPS.
---

# Godot FPS Controller

Merged from The Godot FPS Project video series and the FPS Controller
Development blueprint. One skill, in the order the series teaches the
techniques: base controller first, then crouching, then the state machine
(E07–E17) in episode order.

**Series source:** The Godot FPS Project — transcripts under
`~/workspace/try-hards-godot/references/godot-fps-project/transcripts/`
(`e01-base.txt`, `e02-crouching.txt`, `e07-state-machine-intro.txt`,
`e08-state-machine-walking.txt`, `e09-state-machine-sprinting.txt`,
`e10-state-machine-optimization.txt`, `e11-state-machine-crouching.txt`,
`e12-sliding.txt`, `e13-basic-jump.txt`, `e14-double-jump.txt`,
`e15-jump-strength.txt`, `e16-jump-animations.txt`,
`e17-state-machine-falling.txt`).

**Blueprint source:** "FPS Controller Development in Godot 4" outline pasted
by Patrick 2026-12-08 (video timestamps kept as given). It covers the same
ground as E01 (CharacterBody3D, 2 m capsule, nested camera, ±90° clamp) —
folded into §1 below as one merged account, not duplicated.

**Majikayo source (added 2026-12-08):** Majikayo Games, "Godot FPS
Tutorial" playlist — https://youtube.com/playlist?list=PLbuK0gG93AsHID1DDD1nt4YHcdOmJvWW1 —
transcripts under `~/workspace/research_notes/majikayo-fps-20261208/transcripts/`.
This is a *sourcelike* (Quake-style accel/friction/air-control) controller,
not a state machine. Its episodes are labelled **M01–M19** below (§14–§20
cover the controller/movement episodes M01–M05, M08, M09); where a feature
already exists in the E-series above, the Majikayo section is a short
"sourcelike alternative" note or cross-reference, not a second full
treatment. All Majikayo code is CC0 public domain per the author.

**Related skills:** `godot-fps-weapons` (weapon bobbing and recoil driven by
these movement states); `godot-fps-ui-debug` (the E06 debug panel used to
watch the current state); `blender-fps-arms-weapons` (FPS arms/weapon rigs
that sit on top of this controller).

---

## 1. Base controller — E01 + blueprint

Sources: E01 "Make An FPS in Godot 4" —
https://www.youtube.com/watch?v=N-jh8qc8tJs —
`~/workspace/try-hards-godot/references/godot-fps-project/transcripts/e01-base.txt`;
FPS Controller blueprint (§1–§4: Scene Architecture 0:23–2:15, Camera &
Input Logic 2:16–3:38 and 4:31–5:25, Scripting & Physics 3:39–4:30 and
6:37–12:01, Visual & Workflow Polish 5:26–6:36).

### Scene setup

Build a test level first: a floor mesh, at least one collidable object mesh,
and a WorldEnvironment node with an Environment/Sky plus a DirectionalLight.
Every level mesh needs a StaticBody3D + CollisionShape3D alongside its
MeshInstance3D, or the player will fall through it / walk through it.

Player controller scene, root node **CharacterBody3D**, with children:

- **CollisionShape3D** — CapsuleShape3D, height **2 m**, radius **0.5 m**
- **MeshInstance3D** — placeholder capsule mesh so you can see the player
  (episode uses a red albedo with lowered roughness)
- **CameraController** (Node3D) — container for the camera; set its height to
  **1.5 m** for eye level (adjust to taste)
  - **Camera3D** — keep its local position at (0, 0, 0); move the controller,
    not the camera, or rotation will behave wrongly
  - **ReflectionProbe** — child of the camera, update mode set to **Always**
    so reflections update every frame as the camera moves

Instance the player scene in the test level and set the level as the scene
to run.

### Input actions (Project Settings → Input Map)

`move_forward`, `move_backward`, `move_left`, `move_right` (WASD), `jump`
(Space), and `exit` (Escape, for quitting during testing).

### Controller script

Attach a script to the CharacterBody3D root, starting from the built-in
**basic movement template**, which already provides gravity, a jump action,
and movement code. Update its input references to match the action names
above.

- In `_input`, if the event matches the `exit` action, call
  `get_tree().quit()`.
- Set mouse mode to captured (`Input.MOUSE_MODE_CAPTURED`) so the cursor is
  hidden and centred.
- In `_unhandled_input`, when the event is mouse motion and the mouse is
  captured, accumulate `rotation -= relative.x` and `tilt -= relative.y`
  (the episode multiplies each relative value by a `mouse_sensitivity`
  export, default **0.5**).
- Every frame, an `update_camera(delta)` function applies the accumulated
  input: pitch (`mouse_rotation.x`) is clamped with tilt limits of **±90°**
  (via `deg_to_rad`), yaw goes to the player, roll stays **0**.

The split matters: yaw rotates the whole player body (so movement stays
relative to where you look), pitch rotates only the camera controller (so
the player stays perpendicular to the ground). Rotating the player itself on
pitch would tilt "forward" up or down. The blueprint states the same rule
as: horizontal rotation on the character body, vertical rotation on the
camera controller, vertical clamped (e.g. 90° up/down) to prevent gimbal
lock.

Expose `speed` and `jump_velocity` as `@export` variables so they are
tunable in the Inspector. The episode does not give numeric values for
these — they are the template defaults.

### Try Hards notes (from the blueprint skill, not in the source blueprint)

- The live player controller already uses `CharacterBody3D`; use this
  blueprint when the controller, camera, or input mappings are rebuilt or
  fixed — not as a reason to rebuild working code.
- **Touch-look mapping:** Try Hards is touch-first. Mouse capture in the
  script above maps to touch/analog look on the phone; keep the rotation
  split (horizontal on the body, vertical on the camera) and the vertical
  clamp either way.
- **ReflectionProbe cost on mobile:** the game targets a 2019 low-end
  phone. A `ReflectionProbe` set to update "always" is expensive on
  mobile — use it only where the frame budget allows, or bake it.

### Pitfalls

- Black screen on run: you are missing a camera, a WorldEnvironment, or a
  DirectionalLight.
- Falling through the floor / walking through objects: the level meshes lack
  StaticBody3D + CollisionShape3D.
- Camera drifting when rotating: the Camera3D's local position is not
  (0, 0, 0) — move the CameraController instead.

---

## 2. Crouching — E02

Source: E02 "Crouching" — https://www.youtube.com/watch?v=qzncNwdSIkA —
`~/workspace/try-hards-godot/references/godot-fps-project/transcripts/e02-crouching.txt`
Related: §7 (E11 rebuilds this as a state machine state).

### Setup

Assumes the §1 base controller exists. Add a test level with two platforms
to verify against: a high platform **2 m** above the floor (you can crouch
under it) and a low one **1.5 m** above the floor (you cannot), both box
meshes roughly 6 x 5.5 m.

Add an Input Map action `crouch` (episode uses the **C** key; Ctrl is the
other common choice).

### Crouch animation (AnimationPlayer)

Add an AnimationPlayer node to the player controller and create an animation
named **Crouch**, length **1 second**, with keyframes at 0 s (standing
values) and 1 s (crouched values) for three property tracks:

| Track | Standing | Crouched (1 s) |
|---|---|---|
| CollisionShape3D capsule height | 2 m | **1.5 m** |
| CollisionShape3D position Y | (standing) | **0.75 m** |
| CameraController position Y | 1.5 m | **1 m** |

Set interpolation to **cubic** instead of linear for smoother motion.
Scrubbing the timeline should show the controller crouching.

### Toggle vs hold

Add an `@export` bool `toggle_crouch`: true = press once to crouch, again
to stand; false = hold the key to stay crouched. Add a bool `is_crouching`
tracking the current state, and a `toggle_crouch()` function that plays the
animation forward when starting to crouch and in reverse when standing.

Add an `@export` float `crouch_speed` (range **5–10**, step **0.1**, default
**7**) used as the animation playback speed multiplier — the 1 s animation
plays 7x faster by default. Uncrouching plays the same animation with speed
`-crouch_speed` and `from_end = true`.

### Headroom check (ShapeCast3D)

A single centre RayCast3D is not enough — it misses overhang edges. Use a
**ShapeCast3D** node on the player controller with a **sphere** shape,
target position **0.5**, position **1.5** (episode values; tune to your
capsule). In `_ready`, add the player CharacterBody3D itself as an
exception (`add_exception`) or the cast will always report a collision with
the player.

Gate uncrouching on `!shape_cast.is_colliding()`. In hold mode, releasing
the key while something is overhead must not stand the player up: run an
`uncrouch_check()` that re-checks every **0.1 s** (`await` a short timer,
then check again) until the headroom is clear, then uncrouches. Checking
every frame in `_process` would work but wastes resources; the 0.1 s poll
is the episode's approach.

Track `is_crouching` from the animation player's `animation_started`
signal (flip the bool only when the Crouch animation actually starts), not
from the key press, so rapid presses can't desync the state.

### Movement speed and jumping

Add three speed variables: `speed_default` = **5**, `speed_crouch` = **2**,
and a current `_speed` used by the movement code (set to default in
`_ready`). A `set_movement_speed(state)` function takes the string
`"default"` or `"crouching"` and matches it to the right value; call it
from the crouch/uncrouch function.

Disable jumping while crouched: in the jump input check, require
`!is_crouching` as well. (The episode notes some games allow
crouch-jumping; this one does not, for now.)

### Pitfalls

- Jittering when uncrouching under a low ceiling: you skipped the
  ShapeCast3D headroom check.
- ShapeCast always colliding: you forgot to add the player itself as an
  exception in `_ready`.
- Crouch state flipping on rapid key presses: track `is_crouching` from the
  animation signal, not the input event.

---

## 3. State machine introduction — E07

Source: E07 "State Machine Introduction" —
https://www.youtube.com/watch?v=VtJXqRsFezY —
`~/workspace/try-hards-godot/references/godot-fps-project/transcripts/e07-state-machine-intro.txt`
Related: §4 (refines the Walking state); `godot-fps-ui-debug` (Global
autoload / debug panel this uses for the player reference); §1 (controller
whose movement logic is being reorganised).

### Why a state machine

All player logic currently sits in one controller script. A finite state
machine categorises that logic: each behaviour (idle, walking, sprinting,
...) becomes its own state script, and one generic StateMachine script
handles which state is active and how transitions happen. The payoff is
that transition rules live in one place and each state only describes what
happens on enter, exit, and each frame.

Node layout: a parent node (e.g. `PlayerStateMachine`) whose children are
the state nodes, named `<State>PlayerState` (e.g. `IdlePlayerState`,
`WalkingPlayerState`).

### Generic State script

Create a base script with `class_name State` so every later state extends
it. It defines:

- A **signal** used to communicate transitions back to the state machine
  (states emit it with the target state's name; the episode does not state
  the signal's name in the transcript — name it clearly, e.g.
  `transitioned`).
- Four placeholder functions every state implements: `enter()`, `exit()`,
  `update(delta)` (per-frame, i.e. `_process`), and `physics_update(delta)`
  (i.e. `_physics_process`). They can be empty in the base class.

### StateMachine script

Attach `state_machine.gd` (its own class) to the parent StateMachine node:

- `@export` variable `initial_state` — the state to start in.
- A `states` Dictionary holding every child state, keyed by name.
- In `_ready`: iterate the children; if a child extends the State class,
  add it to `states` (and warn if a child is not a state). Connect the
  State signal to the machine's transition handler, then enter
  `initial_state`.
- `_process` / `_physics_process` simply forward to the current state's
  `update` / `physics_update`.
- The transition handler (the episode's `on_child_transition(state_name)`):
  look the name up in `states`; if found and it is not already the current
  state, call `exit()` on the current state, `enter()` on the new state,
  then set it as current. This guarantees exactly one active state at a
  time and that enter/exit logic always runs.

### Player reference via Global

States need the player. Rather than an `@export` reference in every state
(repetitive), the episode reuses the E06 pattern: add a `player` variable to
the Global autoload script, and in the player controller's `_ready` set
`Global.player = self`. States then read `Global.player` from anywhere.
(E10 later replaces this with the `PlayerMovementState` middle class — see
§6.)

### Idle and Walking states

Create two child state nodes with scripts extending State, each with its own
class name matching the node:

- **IdlePlayerState**: in `update`, if `Global.player.velocity.length() > 0`,
  emit the transition signal with `"WalkingPlayerState"`.
- **WalkingPlayerState**: in `update`, if
  `Global.player.velocity.length() == 0`, emit the transition signal with
  `"IdlePlayerState"`.

Set the state machine's `initial_state` to Idle. To verify, use the E06
debug panel: add the current state as a debug property from the state
machine script and watch it change as you move and stop.

### Known limitation (fixed in §4)

Velocity alone is a rough test: jumping also makes velocity non-zero, so
jumping currently switches to the Walking state. The next episode adds an
`is_on_floor()` check to the transition.

### Pitfalls

- Transition to a state that never fires: the emitted name does not match a
  child state's name in the `states` dictionary (check spelling).
- Two states active at once: the transition handler must exit the old state
  before entering the new one — never switch `current_state` directly from
  a state script.

---

## 4. State machine walking — E08

Source: E08 "State Machine Walking" —
https://www.youtube.com/watch?v=BxBmHNh4j10 —
`~/workspace/try-hards-godot/references/godot-fps-project/transcripts/e08-state-machine-walking.txt`
Related: §3 (state machine and Idle/Walking states this refines); §5
(reuses this animation-speed pattern for sprinting).

### Fix the idle → walking transition

In §3, any non-zero velocity triggered Walking — including jumping. Add an
`is_on_floor()` check alongside the velocity check in the Idle state:
transition to Walking only if the player is moving **and** on the floor. A
proper Jump state will replace this patch later, but it shows how cheaply
transition rules change in a state machine.

### Acceleration and deceleration

The §1 movement sets velocity directly to `input_direction * speed` —
instant full speed, which feels like skating. Add two `@export` variables
to the player controller:

- `acceleration` = **0.1** (alpha between 0 and 1; a gradual ramp up)
- `deceleration` = **0.25** (a faster ramp down)

Then in the movement code, replace the direct assignment with a **lerp**
from current velocity toward `direction * target_speed`, using acceleration
as the alpha. For deceleration keep **move_toward** toward zero, passing
deceleration as the step — move_toward guarantees you actually reach zero,
while the lerp alone would only approach it. The result is a gradual
speed-up and a quicker (but still gradual) slow-down.

### Walking headbob animation

Headbob here is done by animating the camera, not the gun (weapon bob comes
later — see `godot-fps-weapons`). In the player controller's
AnimationPlayer, create an animation named **Walking**:

- Add a **Bezier curve track** for the CameraController node's `position`
  property — the Bezier track gives more control over the curve between
  keyframes (open the curve editor from the small Bezier button; Ctrl+Alt
  zooms the graph).
- Keyframes at **0.5, 1, 1.5, and 2 seconds**; Z stays at 0, X shifts
  slightly left/right, Y follows a sine-like wave with a sharper bounce at
  the bottom.
- Set the animation to **loop**.

**FLAG — values shown only on screen, not in captions:** the transcript
does not record the exact X/Y keyframe values — set them by eye for the bob
feel you want; the episode treats its own values as a starting foundation,
not a spec. Do not invent values for them.

Wire it up in the state scripts (each needs an `@export` reference to the
AnimationPlayer):

- On entering Walking: `animation.play("Walking")`.
- On entering Idle: `animation.pause()` — pausing (not stopping) avoids
  glitching when walking resumes. A dedicated idle animation with blending
  is a future step.

### Animation speed follows movement speed

A fixed-rate bob looks wrong at different speeds, so tie playback speed to
velocity. In the Walking state script:

- `@export` variable `top_animation_speed` — the fastest the walking
  animation should play. The episode gives no numeric value.
- Function `set_animation_speed(speed)`: sets the AnimationPlayer's
  `speed_scale` to a lerp from 0 to `top_animation_speed`, where the alpha
  is the current speed remapped from the range (0, `speed_default`) to
  (0, 1). Call it every frame from the Walking state's `update`, passing
  the player's current velocity.

As the player accelerates to top walking speed, the headbob accelerates
with them.

### Pitfalls

- Bob plays at a constant rate regardless of speed: `set_animation_speed`
  is not being called every frame, or `top_animation_speed` was never set.
- Animation glitches when stopping/starting: Idle must `pause()` the
  animation rather than stopping it (and see §7 for the related
  speed_scale reset bug).
- Player still "skating": the movement code still assigns velocity directly
  instead of lerping with acceleration/deceleration.

---

## 5. State machine sprinting — E09

Source: E09 "State Machine Sprinting" —
https://www.youtube.com/watch?v=GcQTw0IqF4U —
`~/workspace/try-hards-godot/references/godot-fps-project/transcripts/e09-state-machine-sprinting.txt`
Related: §4 (animation-speed pattern and Walking state this mirrors); §3
(state machine this adds a state to).

### Setup

Add a new child node `SprintingPlayerState` to the player state machine and
attach a script extending the State class, with class name
`SprintingPlayerState`. Add an Input Map action `sprint` bound to the
**Shift** key.

### Sprint state script

Mirror the Walking state script:

- `@export` variables: `animation` (AnimationPlayer reference) and
  `top_animation_speed` (playback-rate cap; episode gives no value).
- On `enter`: play the sprint animation, and set the player controller's
  max speed to the sprint speed (see below).
- `set_animation_speed(speed)`: same as Walking — remap current velocity to
  a 0–1 alpha and lerp the AnimationPlayer's `speed_scale` from 0 to
  `top_animation_speed`. Call it every frame from `update`. The difference
  from Walking is the remap range: use the **sprint** speed, not the default
  walking speed.
- `input` function: on **release** of the sprint action, transition back to
  `WalkingPlayerState`.

### Sprint speed

In the player controller script add a sprint speed variable = **7** (vs the
default walk speed of 5 from §2). Set the player's speed to this value in
the Sprinting state's `enter`, and reset it to the default speed in the
Walking state's `enter` — speed is now owned by the states, not the
controller.

### Walking ↔ sprinting transitions

In the Walking state, add an `input` function: on **press** of the sprint
action, transition to `SprintingPlayerState`. (§6 later moves these input
checks into `update`, because `_input` in a state script fires even when
that state is not active.)

### Sprint animation

In the AnimationPlayer add an animation named **Sprint**, following the same
procedure as the §4 walking animation: a **Bezier track** animating the
**Camera3D** node's position (note: the camera itself here, where §4
animated the CameraController), forming roughly **two sine waves — a
figure-eight motion**.

**FLAG — values shown only on screen, not in captions:** the episode gives
no keyframe values or duration; adjust the curve to taste. Other approaches
to a sprint feel are fine — the figure-eight is the episode's choice, not a
requirement. Do not invent the keyframe values.

### Verify

Run the scene and check the state in the debug panel (§3 / E06–E07):
pressing Shift while walking should switch to sprinting — faster movement,
sprint animation playing, smooth transitions both ways.

### Pitfalls

- Sprint animation plays at walking pace: `set_animation_speed` is still
  remapping against the default speed instead of the sprint speed.
- Player stays at sprint speed after releasing Shift: the Walking state's
  `enter` does not reset the speed to default.

---

## 6. State machine optimization — E10

Source: E10 "State Machine Optimization" —
https://www.youtube.com/watch?v=_sVXjXLK74o —
`~/workspace/try-hards-godot/references/godot-fps-project/transcripts/e10-state-machine-optimization.txt`
Related: §3 (state machine this refactors); §7 (first state built on the
refactored structure).

### Goal

Cleanup pass, not a new feature: make the state logic modular enough to
reuse for non-player characters (e.g. enemies) later, and move speed
ownership out of the player script into the states.

### PlayerMovementState middle class

Insert a class between `State` and the individual states, named
**PlayerMovementState**:

- In `_ready`, first `await` until the **owner** (the scene's parent node)
  is ready — otherwise child nodes may not be loaded yet and the first
  state throws errors. The state machine script needs the same await in
  its `_ready`.
- Set a `player` variable to the `owner`, typed to the FPS controller
  script's class name — so the same state machine works in any scene by
  taking whatever parent node owns it (an enemy scene would just supply
  its own parent).
- Set an `animation` variable (AnimationPlayer type) to the animation
  player node reference held in the player script.

Idle, Walking, and Sprinting states now extend `PlayerMovementState`
instead of `State`, inheriting `player` and `animation` — no more per-state
`@export` animation references and no more `Global.player` lookups
(replace those with the local `player` variable).

### Slim down the player script

With the state machine in place, deprecate (comment out) in the player
controller script:

- All crouching logic (moves to a state in §7).
- All jump logic (moves to a state later).
- `set_movement_speed` — the state machine now handles speed.

What remains is roughly **95–98 lines**: mouse movement, camera movement,
and input movement. (The episode notes even camera movement could move out
eventually.)

Then reorganise the remaining movement code into three callable functions
the states can use:

- `update_gravity(delta)` — `velocity.y -= gravity * delta`.
- `update_input(...)` — the input-direction code.
- `update_velocity()` — just `move_and_slide()`.

States call these from their `update` as needed.

### Per-state speed, acceleration, deceleration

Instead of holding every speed value in the player script, each state gets
its own `@export` speed, acceleration, and deceleration variables, passed
as parameters to `update_input` when the state calls it. That lets each
state accelerate/decelerate differently. `set_animation_speed` likewise
uses the state's own speed variable rather than a player-script variable.

### Fix the state input bug

Input checks written as `_input` functions in state scripts run **all the
time**, even when that state is not active. Fix: check inputs inside
`update()` instead — `update` only runs for the current state. (This
changes how the §5 sprint press/release checks should be written.)

### Pitfalls

- First state throws errors on load: the state machine or
  PlayerMovementState `_ready` is missing the `await owner ready` — nodes
  are not loaded yet when the first state enters.
- A state still references `Global.player`: after the refactor, states must
  use the inherited `player` variable.
- Animation transitions still feel rough: the episode flags this as
  unfinished — animation blending is deferred to later episodes.

---

## 7. State machine crouching 2.0 — E11

Source: E11 "State Machine Crouching 2.0" —
https://www.youtube.com/watch?v=vH7vFVKpn80 —
`~/workspace/try-hards-godot/references/godot-fps-project/transcripts/e11-state-machine-crouching.txt`
Related: §2 (original crouch animation and headroom check this reuses);
§6 (PlayerMovementState structure this builds on).

### Context

§6 deprecated the original §2 crouching code, so crouching is broken until
this episode re-adds it as a state. The Crouch animation from §2 already
exists and is reused as-is.

### CrouchingPlayerState

Add a child node to the state machine with a script extending
**PlayerMovementState** (§6) and class name `CrouchingPlayerState`, giving
it the inherited `player` and `animation` variables.

`@export` variables on the state: `speed`, `acceleration`, `deceleration`
(per-state movement tuning, per §6), and the crouch animation speed.
Reference the overhead-check **ShapeCast3D** via a unique name (`%`) plus
an `@onready` variable — the same sphere ShapeCast3D from §2, with the
player added as an exception.

Behaviour:

- On `enter`: play the **Crouch** animation at the set crouch speed.
- In `update` (every frame): run `update_gravity`, `update_input`, and
  `update_velocity` like the other movement states.
- On **release** of the crouch key (hold-style only for now — the §2 toggle
  option is not rebuilt here): run `uncrouch()`.

### Uncrouch logic

`uncrouch()`:

1. If the ShapeCast3D is **not** colliding **and** the crouch key is not
   still pressed (covers the case where the player re-presses crouch
   mid-uncrouch): play the Crouch animation in **reverse** — negative
   animation speed with `from_end = true` — then check if the animation is
   still playing; if so, `await` the `animation_finished` signal and then
   transition to `IdlePlayerState`.
2. Else if the ShapeCast3D **is** colliding (something overhead): wait
   **0.1 s** (`await` a short timer) and run `uncrouch()` again. The player
   stays crouched until the headroom is clear.

### Transitions into crouching

Add a crouch input check (in `update`, per the §6 input fix) plus an
`is_on_floor()` check to both:

- **IdlePlayerState** → CrouchingPlayerState
- **WalkingPlayerState** → CrouchingPlayerState

Sprinting → crouching is deliberately left out: the episode plans a
separate Sliding state for sprint-to-crouch (§8).

### Animation speed_scale bug fix

`set_animation_speed` (§4–§5) scales the AnimationPlayer by velocity — so
if the player stops while walking/sprinting, `speed_scale` sits at **0**,
and the crouch animation then won't play at all. Fix: in the `exit()`
functions of both the Walking and Sprinting states, reset the
AnimationPlayer's `speed_scale` to **1**.

### Pitfalls

- Crouch animation never plays after stopping from a walk/sprint: the
  `speed_scale = 1` reset in Walking/Sprinting `exit()` is missing.
- Player stands up into a ceiling: the ShapeCast3D exception for the player
  itself (§2) is missing, or `uncrouch()` is not re-checking every 0.1 s
  while blocked.
- Crouch triggers while airborne: the `is_on_floor()` check is missing from
  the Idle/Walking transition.

---

## 8. Sliding — E12

Source: E12 "Sliding" — https://www.youtube.com/watch?v=Ao--ALtrZZg —
`~/workspace/try-hards-godot/references/godot-fps-project/transcripts/e12-sliding.txt`
Related: §7 (crouching state this settles into), §5 (sprinting state this
builds on), §10–§14 (later movement states).

### What to build

A new `sliding` state in the movement state machine, entered only from
sprinting when the player presses crouch, and exited only into crouching.
The slide starts at the player's current speed and decelerates to crouch
speed, with a camera tilt in the direction of the turn and an FOV kick for
feel.

### Structure

- New state-machine child node with a sliding player state script extending
  the base `player_movement_state` script.
- Export variables (same pattern as other states): `speed`,
  `acceleration`, `deceleration`, plus `tilt_amount` (base camera tilt)
  and a sliding animation speed multiplier.
- A reference to the `ShapeCast3D` node.
- The state machine's `enter()` gains a `previous_state` parameter so a
  state can know where it came from — add the parameter to every state's
  `enter()`, and pass the current state when the state machine calls
  `enter()` on the new state.

### Steps

1. **Track player rotation.** In the player script, add a
   `current_rotation` variable and set it in the camera-update function to
   the rotation of the input (the raw rotation input is reset each frame,
   so it must be captured this way).
2. **Enter the slide.** On `enter()`, call `set_tilt(current_rotation)`,
   set the speed and animation keyframes (below), force the animation speed
   scale back to 1 as a precaution, and play the `sliding` animation.
3. **Tilt.** `set_tilt()` takes the player rotation, computes
   `tilt = tilt_amount * rotation` clamped between -0.1 and 0.1 (with a
   minimal-tilt fallback if tilt is zero), then writes that value into the
   sliding animation's camera-rotation keyframes via `AnimationPlayer`
   track/key `set_key_value()` calls. Find a track index with `find_track()`
   / the track's node path; key index runs left to right starting at 0.
4. **Update.** Run the usual update-gravity and velocity functions. Running
   the input function is optional: skip it and the player is locked into
   the slide direction (they can still look and aim); run it to allow
   steering mid-slide.
5. **Finish.** When the sliding animation finishes, a method track calls
   `finish()`, which transitions to the crouching state, where the usual
   uncrouch check runs.

### The `sliding` animation (9 tracks, AnimationPlayer)

- **CollisionShape3D:** height keys 0s = 2 m, 1s = 1.5 m; position Y 0s =
  1, 1s = 0.75.
- **Camera controller:** position Y 0s = 1.5 m, 1s = 1 m; rotation keys at
  0, 0.5, 3 and 4.9 s (values stay 0 in the animation — the script sets
  them for tilt).
- **ShapeCast3D:** position Y 0s = 1.5 m, 1s = 1 m.
- **Sliding state `speed`:** keys at 1s = 6 and 5s = 4 (the first value is
  reset via script to the player's current speed on entry, so the slide
  starts at sprint speed and bleeds down).
- **Method track:** calls `finish()` at the end of the animation.
- **Camera FOV (feel):** keys at 0, 0.3 and 4.3 s going from 75 (or your
  default) to 84 and back to default.

### Transitions in other states

- **Sprinting:** add a check for the crouch button press, plus a velocity
  check so the slide only triggers once the player has gained enough speed
  (the episode gives no numeric threshold — pick one that feels like a real
  sprint).
- **Crouching `enter()`:** use the new `previous_state` parameter. If not
  coming from sliding, play the crouch animation normally. If coming from
  sliding, the player is already crouched, so set the current animation to
  crouch and `seek()` to the end of the animation instead of replaying it.
- **Crouching update:** add a `released` boolean. Keep the normal
  transition for releasing the crouch button, then an `else if` for "not
  pressing crouch AND `released` is still false" that sets `released = true`
  and runs `uncrouch()` once (this covers the case where the player
  released crouch during the slide). Reset `released = false` in the
  crouching state's `exit()`.

### Pitfalls

- The tilt keyframe values must be written by script at entry — leaving
  them at 0 in the animation means no tilt.
- Without the `previous_state` check, entering crouch from a slide replays
  the full crouch-down animation.
- Without the `released` flag, `uncrouch()` can fire every frame after a
  slide.

---

## 9. Basic jump — E13

Source: E13 "Basic Jump" — https://www.youtube.com/watch?v=4HI_iOM5LfI —
`~/workspace/try-hards-godot/references/godot-fps-project/transcripts/e13-basic-jump.txt`
Related: §10, §11, §12, §13 (build directly on this state).

### What to build

A `jumping` state in the movement state machine. Pressing jump while on the
floor applies one upward velocity impulse; gravity brings the player back
down; landing transitions to idle, which re-sorts into walking, sprinting,
or whatever within one frame.

### Structure

- New state-machine child node with a jumping player state script extending
  the base `player_movement_state` script. Assumes the state machine and
  its base state script from the earlier episodes exist.
- Export variables: `speed`, `acceleration`, `deceleration` (as in other
  states), plus two new ones: `jump_velocity` (the upward force) and
  `input_multiplier` (how much air control the player keeps).

### Steps

1. **Create the jump input.** Add a new `jump` action in Project Settings
   → Input Map before wiring transitions.
2. **Enter.** In `enter()`, add `jump_velocity` to the Y of the player's
   velocity for the upward push, and pause any currently playing animation.
   No jump animation is added in this episode — that comes in §12.
3. **Update.** Run the gravity, input, and velocity functions. For the
   input function, multiply the speed value by `input_multiplier` so the
   player can steer mid-air but less than on the ground. Commenting the
   input call out entirely is a valid alternative — the player then jumps
   in whatever direction they started and cannot adjust until landing —
   but games normally allow some air control.
4. **Exit.** When the player is back on the floor (`is_on_floor()`),
   transition to idle.
5. **Transitions in.** In idle, walking, sprinting (and crouching, if you
   want), add a check: if the jump input is pressed AND the player is on
   the floor, transition to the jumping state.

### Values

- Gravity: Godot's default is 9.8; the episode uses **12** in the player
  script because 9.8 felt slow. Tune to taste.
- The episode gives **no numeric value for `jump_velocity` or
  `input_multiplier`** — tune `jump_velocity` up or down for a smaller or
  bigger jump, and `input_multiplier` for how much air steering you want.

### Pitfalls

- Forgetting the `is_on_floor()` check on the entry transition lets the
  player jump from mid-air (that is what §10's double jump formalises —
  don't get it by accident).
- Transitioning to idle on landing (rather than directly to
  walking/sprinting) keeps the landing logic in one place.

---

## 10. Double jump — E14

Source: E14 "Double Jump" — https://www.youtube.com/watch?v=pO2N8wNMlSM —
`~/workspace/try-hards-godot/references/godot-fps-project/transcripts/e14-double-jump.txt`
Related: §9 (the state this extends), §11, §13 (reuses the same
double-jump pattern in the falling state).

### What to build

A double jump added to the existing jumping state from §9 — no new state.
Pressing jump again mid-air gives one extra upward boost, then the player
cannot double jump again until they land and jump again.

### Why not a new state

The player can only double jump if they have already jumped, and
functionally all that is needed is a check for a second jump press plus one
more Y-velocity application. A separate state would add complexity for no
benefit.

### Steps

1. **Add two variables to the jumping state script:**
   `double_jump_velocity` and a `double_jump` boolean (whether the double
   jump has already been used).
2. **In `update()`, check:** if the player presses the jump key again AND
   `double_jump` is false, set `double_jump = true` and set the player's Y
   velocity to `double_jump_velocity`.
3. **Set, don't add.** Use `velocity.y = double_jump_velocity`, not `+=`.
   If the player is falling, their Y velocity is negative, so adding would
   shrink the actual boost; setting guarantees the boost is always the full
   value.
4. **In `exit()`, reset** `double_jump` to false so it is ready for the
   next jump.

### Values

- The episode gives **no numeric value for `double_jump_velocity`** — tune
  it relative to `jump_velocity` from §9.

### Pitfalls

- Forgetting the `exit()` reset leaves the double jump permanently spent
  after the first use.
- Adding instead of setting makes the double jump weak or useless when
  triggered while falling fast.

---

## 11. Jump strength — E15

Source: E15 "Jump Strength" — https://www.youtube.com/watch?v=4Fwp7A6eiQg —
`~/workspace/try-hards-godot/references/godot-fps-project/transcripts/e15-jump-strength.txt`
Related: §9, §10 (the jump state this modifies).

### What to build

Variable jump height controlled by how long the player holds the jump
button. A tap gives a short hop; holding gives the full jump. Three lines
in the jumping state script, borrowed from Sonic's approach: apply the
upward velocity on press, let gravity reduce it, and cut it short on early
release.

### Steps

In the jumping state script (from §9/§10), add a check for when the player
**releases** the jump key:

1. If the jump key was just released, check that the player is not already
   falling: `velocity.y > 0`.
2. If still rising, halve the current Y velocity:
   `velocity.y = velocity.y / 2`.

That is the whole mechanic. Dividing by the current velocity (rather than
setting a fixed smaller value) makes the cut proportional to where the
player is in the jump arc, so the strength feels dynamic.

### Tuning

- Raise `jump_velocity` to make the effect more pronounced — a bigger base
  jump makes the difference between a tap and a hold easier to feel.
- The episode gives **no numeric divisor other than 2** and no new
  parameter values; the `/ 2` is the whole tuning knob.

### Pitfalls

- Skipping the `velocity.y > 0` guard would also cut velocity while
  falling, which would slow the fall and feel wrong.
- This only works because the base jump (§9) applies a single impulse and
  lets gravity do the rest — it does not apply to a jump driven by a held
  force.

---

## 12. Jump animations — E16

Source: E16 "Jump Animations" — https://www.youtube.com/watch?v=dtBdJzSQ4FY —
`~/workspace/try-hards-godot/references/godot-fps-project/transcripts/e16-jump-animations.txt`
Related: §9 (the state this animates), §13 (reuses the jump-end animation
on landing).

### What to build

Two short, play-once animations in the AnimationPlayer that give the jump
weight by moving the camera, emulating the camera movement of Titanfall 2's
jump: a slight dip as the jump starts and a slightly earlier dip when
landing. Only two properties are animated — camera controller X rotation
and camera controller Y position.

### Animation setup

Rotate the **camera controller**, never the camera itself — camera rotation
is always controlled by the mouse. Position can be animated on the
controller or the camera; the episode uses the controller because no
zero-centred movement (as in head bobbing) is needed.

- **`jump_start`** (plays when the jump begins), keys at 0, 0.2, 0.55 s:
  - X rotation: 0 → **-0.015** → 0.
  - Position Y: **1.5 m → 1.45 m → 1.5 m** (a small dip, as if prepping the
    jump).
- **`jump_end`** (plays when hitting the ground), keys at 0, 0.085, 0.4 s:
  - X rotation: 0 → **-0.024** → 0.
  - Position Y: **1.5 m → 1.45 m → 1.5 m** (the downward action happens a
    bit earlier than in `jump_start`).
- Neither animation auto-plays. Amounts and timing are the author's example
  — adjust the dip depth and speed to taste.

### Script changes

1. In the jumping state script, replace the `pause animation` line in
   `enter()` with playing the `jump_start` animation, so it fires as soon
   as the jump key is pressed.
2. When the player hits the floor again, play the `jump_end` animation,
   then transition to idle as normal.

### The idle-state problem and its fix

The idle state pauses all animations on entry, which would kill the
`jump_end` animation before it plays. Waiting (`await`) for the animation
to finish before transitioning to idle works but introduces new bugs. The
episode's solution: in the idle state's `enter()`, check if an animation is
currently playing — if it is the `jump_end` animation, let it finish and
then pause; if nothing is playing, force a pause as before. This lets the
landing animation complete while the player still transitions to idle
immediately and can walk, crouch, and jump without delay.

### Also worth doing

- The same "let it finish if it's `jump_end`" check can be applied to the
  walking and sprinting states.
- Set blend durations between the jump animations and other animations in
  case they overlap.

---

## 13. State machine falling — E17

Source: E17 "State Machine Falling" —
https://www.youtube.com/watch?v=p_rFuArPSKs —
`~/workspace/try-hards-godot/references/godot-fps-project/transcripts/e17-state-machine-falling.txt`
Related: §9, §10 (double-jump pattern reused here), §12 (the jump-end
animation played on landing).

### What to build

A `falling` state in the movement state machine. The character already
falls via gravity, so this state exists for control: it distinguishes "on
the ground" from "falling", letting you set unique behaviour while airborne
(shooting accuracy, camera movement, and in this episode, a landing
animation and a double jump after falling).

### Structure

- New state-machine child node with a falling state script extending the
  base `player_movement_state` script.
- Export variables: `speed` (max speed), `acceleration`, `deceleration`,
  and `double_jump_velocity`.
- A `double_jump` boolean tracking whether the player has already double
  jumped.

### Steps

1. **Enter.** Pause the AnimationPlayer so no leftover head-bobbing
   movement carries into the fall.
2. **Update.** Run the usual update, gravity, input, and velocity
   functions.
3. **Double jump.** Same pattern as §10: if the player presses jump and
   `double_jump` is false, set it to true and set the player's Y velocity
   to `double_jump_velocity` (set, not add — see §10).
4. **Land.** Once the player is on the floor again, play the `jump_end`
   animation (created in §12) and transition back to idle. The idle
   state's existing check (§12) lets the `jump_end` animation finish
   instead of pausing it.
5. **Exit.** Reset the `double_jump` boolean to false.

### Transitions in

Add a check to idle, walking, and sprinting (any state you want the player
to be able to fall from — the episode leaves sliding untouched):

```
if velocity.y < -3 and not is_on_floor():
    transition to falling
```

- **Why -3:** if the player only drops a short distance or hasn't been
  falling long, an exaggerated falling response doesn't make sense, so the
  transition requires falling fast enough first. Checking fall distance is
  an alternative; Y velocity is the easier check here.
- `not is_on_floor()` is written with `!` in the episode's code — shorthand
  for "not true".

### Values

- Fall-speed threshold: **velocity.y < -3**. The episode gives no numeric
  value for `double_jump_velocity` or the speed/acceleration/deceleration
  exports — tune to match your jump state.

---

## State map (summary)

```
Idle ──(moving + on floor)──▶ Walking ──(Shift press)──▶ Sprinting
 │                              │                            │
 │ crouch (on floor)            │ crouch (on floor)          │ crouch + speed
 ▼                              ▼                            ▼
Crouching ◀────────────────────┘                    Sliding ──(anim finish)──▶ Crouching
 │
 │ jump (on floor) from Idle / Walking / Sprinting (/ Crouching)
 ▼
Jumping ──(land)──▶ Idle        Jumping: 2nd jump press = double jump;
 │                              release early while rising = velocity.y / 2
 │ walk off ledge: velocity.y < -3 and not on floor
 ▼
Falling ──(land, play jump_end)──▶ Idle   (double jump available here too)
```

Speeds: walk 5, crouch 2, sprint 7, slide bleeds from current speed toward
crouch speed. Gravity 12 (episode) vs Godot default 9.8. Acceleration 0.1,
deceleration 0.25 (lerp / move_toward).

---

## Majikayo sourcelike controller — M01–M05, M08, M09

The sections below (§14–§20) come from Majikayo Games' "Godot FPS
Tutorial" playlist. Same game genre, opposite architecture to §1–§13:
instead of a state machine, one CharacterBody3D script with separate
`handle_ground_physics(delta)` / `handle_air_physics(delta)` /
`handle_noclip(delta)` / `handle_water_physics(delta)` /
`handle_ladder_physics(delta)` functions, each returning (or gated by) a
bool so `_physics_process` runs exactly one of them, then `move_and_slide()`.
Quake/Source movement recipe throughout: accelerate toward a wish
direction with a dot-product speed cap, apply friction on the ground, and
let air strafing add speed without a cap in the strafe direction — that
uncapped strafe gain is what makes bhop and surf possible.

**Caption caveat for the whole Majikayo block:** M01, M02, M04, M05, M08,
M09 have AUTO captions only. Numbers the author shows on screen without
saying aloud are flagged "on screen only" and are NOT reproduced here.
M03 has manual captions; its translation occasionally says "ladder" where
it means "stairs".

---

## 14. Sourcelike base controller — M01

Source: M01 "Godot 4 Sourcelike FPS Character Controller Tutorial | Smooth
Movement, Bhop, Surf, And More" —
https://www.youtube.com/watch?v=ZJr2qUrzEqg —
`~/workspace/research_notes/majikayo-fps-20261208/transcripts/01-ZJr2qUrzEqg.en-orig.srt`
Related: §1 (same scene skeleton, different movement math); §9–§11
(jump/double-jump/variable jump in the state-machine series — M01 has a
single impulse jump plus auto-bhop only); §4 (headbob, done here with
sine/cosine code instead of an AnimationPlayer).

### Scene setup (differs from §1 in the details)

- Root **CharacterBody3D** + CollisionShape3D (CapsuleShape3D); set the
  CollisionShape3D's Y position to half the capsule height so its base sits
  at the body's origin.
- **WorldModel** (Node3D) holding a MeshInstance3D capsule plus any
  cosmetic meshes (the episode adds hair/glasses so forward is obvious).
  In `_ready`, loop `WorldModel.find_children("*", "VisualInstance3D")`
  and set each one's layer mask to layer 1 off, layer 2 on; disable layer 2
  on the Camera3D's cull mask so the player never sees their own body in
  first person (verify with a mirror in the test level).
- **Head** (Node3D) at eye height, **Camera3D** as its child at local
  (0, 0, 0) — move the Head node, never the camera, so the camera pivots
  around the head origin. **FLAG — head height discrepancy between
  captions:** M01's auto captions say 0.79; M03's manual captions say the
  head is at 1.79. 1.79 is the plausible eye height for this controller;
  treat 0.79 as a caption error.
- Input actions: `left` / `right` / `up` / `down` (WASD), `jump`, `sprint`
  (Shift). Gamepad: bind the same actions to the left stick + A for jump,
  and add `look_left` / `look_right` / `look_up` / `look_down` for the
  right stick.

### Look

- `_unhandled_input` (not `_input` — so UI elements still receive input):
  mouse click captures the mouse; `ui_cancel` (Esc) releases it. While
  captured, mouse motion rotates the body with `rotate_y(-relative.x *
  look_sensitivity)` and pitches the Camera3D with
  `rotate_x(-relative.y * look_sensitivity)`, clamped to **±90°**.
  **FLAG — value on screen only:** the mouse `look_sensitivity` number is
  never spoken in the captions.
- Gamepad look: a `handle_controller_look_input(delta)` in `_process`
  builds a target look vector from the look actions and lerps the current
  look vector toward it (`lerp(cur, target, 5 * delta)` — the `5` is
  spoken) for smoothing; controller look sensitivity is **0.05** (spoken).
  If the target look length drops below the current one (stick released),
  snap to the target instead of lerping.

### Movement values (spoken in the episode)

- `jump_velocity` = **6**, `auto_bhop` = **true** (default),
  `walk_speed` = **7**, `sprint_speed` = **8.5**.
- Gravity: read from Project Settings (`physics/3d/default_gravity`) and
  set to **12** (Godot default 9.8 "felt slow") — same choice as §9.
- `get_move_speed()` returns sprint speed if sprinting, else walk speed;
  every movement function calls it instead of hard-coding a speed.

### Wish direction

- Each physics frame: `input_dir = Input.get_vector(left, right, up,
  down).normalized()`, then `wish_dir = (global_transform.basis *
  Vector3(input_dir.x, 0, input_dir.y))` — multiplying by the body's basis
  rotates the input to face the character's direction. (Negate axes if your
  model faces the other way; the episode's own controller came out
  backwards and had to be flipped.)
- Store `wish_dir` in a member variable — several functions (ladder, water)
  reuse it instead of recomputing it.

### Ground physics — accelerate + friction (the Quake recipe)

`handle_ground_physics(delta)`:

1. **Accelerate** (same dot-product pattern as air, below): current speed
   in the wish direction = `velocity.dot(wish_dir)`; `add_speed_till_cap
   = get_move_speed() - current_speed`; if positive, `accel_speed =
   min(ground_accel * get_move_speed() * delta, add_speed_till_cap)`,
   then `velocity += wish_dir * accel_speed`.
   Values: `ground_accel` = **14**, `ground_decel` = **10**,
   `ground_friction` = **6**.
2. **Friction** (only when not pressing movement, per the episode's
   ordering — the accel step above adds nothing with no input, so friction
   is what stops you): `control = max(velocity.length(),
   ground_decel)`; `drop = control * ground_friction * delta`;
   `new_speed = max(velocity.length() - drop, 0)`; if
   `velocity.length() > 0` (guards the divide-by-zero), `new_speed /=
   velocity.length()` and `velocity *= new_speed`. This scales the whole
   velocity vector down by the friction ratio, preserving direction.

### Air physics — air control, bhop enabler

`handle_air_physics(delta)`:

1. Gravity first: `velocity.y -= gravity * delta`.
2. Dot-product accel, same shape as ground but with air constants:
   `current_speed = velocity.dot(wish_dir)`; `cap_speed = air_move_speed
   * wish_dir.length()` (zero when no input is pressed, so no speed is
   added); `add_speed_till_cap = cap_speed - current_speed`; if positive,
   `accel_speed = min(air_accel * air_move_speed * delta,
   add_speed_till_cap)`; `velocity += wish_dir * accel_speed`.
   **FLAG — values on screen only:** `air_cap`, `air_accel`, and
   `air_move_speed` are shown in the editor but never spoken in the
   captions. Do not guess them; copy from the episode's GitHub source.
3. Why this enables bhop/surf: the cap only limits speed **in the wish
   direction**. A player already moving fast forward who strafes left/right
   has ~0 speed in that strafe direction, so the accel still adds speed —
   repeatable forever, hence unbounded strafe-gain. This is the same
   mechanic §9's `input_multiplier` approximates; here it falls out of the
   recipe rather than being a separate parameter.
4. Jump: in ground physics, `if is_on_floor() and
   (Input.is_action_just_pressed("jump") or (auto_bhop and
   Input.is_action_pressed("jump"))): velocity.y = jump_velocity`.
   Holding jump with `auto_bhop` true re-jumps the instant you land.
   Note the `is_action_just_pressed` quirk the episode flags: it is
   context-sensitive (physics frame vs process frame) in the engine source
   — call it from the same context consistently.

### Surf — clip_velocity + too-steep handling

- `clip_velocity(normal, overbounce, delta)`: `backoff =
  velocity.dot(normal) * overbounce` (overbounce defaults to 1); if
  `backoff >= 0` (already moving away from the wall) return; else
  `change = normal * backoff`, `velocity -= change`. Run the same
  adjustment **twice** (`adjust` variable) per the original Source recipe
  to doubly ensure no velocity into the wall remains.
- In air physics: `if is_on_wall(): clip_velocity(get_wall_normal(), 1,
  delta)`. Surfaces steeper than `floor_max_angle` count as walls, so this
  is what makes surf ramps work.
- `is_surface_too_steep(normal)`: rotate the up vector by
  `floor_max_angle`, dot it with up, and compare with
  `normal.dot(Vector3.UP)` — if the surface normal is less aligned with up
  than the max-angle vector, the surface is too steep.
- In air physics, if on a too-steep surface, set `motion_mode =
  MOTION_MODE_FLOATING`, else `MOTION_MODE_GROUNDED`. Floating mode has no
  ground concept, so the player stays in air physics on steep ramps
  instead of jittering or getting stuck; touching a non-steep floor sets it
  back to grounded. The episode found this swap essential for smooth surf.
- Surf ramp construction (level-building tip): Path3D + CSGPolygon3D child
  in `MODE_PATH`, path assigned, `path_local` on, delete one vertex of the
  default square to make a triangle, scale the **Path3D** (not the CSG
  node) when resizing, enable **Use Collision** on the CSGPolygon3D.
  Surfing technique (player-side): do NOT press W on the ramp — only A/D
  into the ramp.

### Headbob — sine/cosine, no AnimationPlayer

- Variables: `headbob_move_amount` = **0.06**, `headbob_frequency`
  (**FLAG — value on screen only**), `headbob_time` (accumulator).
- `headbob_effect(delta)`: `headbob_time += delta * velocity.length()`
  (bob rate scales with speed); set the Camera3D's `transform.origin` to
  `Vector3(cos(headbob_time * headbob_frequency * 0.5) *
  headbob_move_amount, sin(headbob_time * headbob_frequency) *
  headbob_move_amount, 0)` — X (side-to-side) at half frequency, Y
  (up-down) at full frequency. Works because the camera sits at local
  (0, 0, 0) under the Head node and pivots around it. Called from ground
  physics only.
- Contrast with §4: §4 animates a Bezier track and scales playback with
  speed; here the bob is pure code and the frequency is baked into the
  sine wave. Either works; the code version needs no AnimationPlayer.

### Pitfalls

- Movement not relative to facing (W always moves world-forward): the
  `global_transform.basis *` multiplication is missing from the wish
  direction.
- Air accel values missing from captions — copy them from the GitHub
  source, do not invent them.
- Surf jitter / getting stuck on steep ramps: the
  floating-vs-grounded `motion_mode` swap is missing.

---

## 15. Noclip — M02

Source: M02 "Noclip For FPS Character Controllers - Godot 4 Tutorial" —
https://www.youtube.com/watch?v=4g3iYo1WqH4 —
`~/workspace/research_notes/majikayo-fps-20261208/transcripts/02-4g3iYo1WqH4.en.srt`
Related: M01 (the controller this extends); M05/M08 (same
`handle_*_physics` returns-bool pattern).

### What to build

A dev-only fly mode toggled with a key, for teleporting around the level
while testing instead of walking back. Deliberately kept modular so it
drops into any controller.

### Setup

- Input action `_noclip`, bound to **V**.
- Variables: `cam_aligned_wish_dir` (wish direction relative to the
  **camera** basis, not the body — this is what lets you fly up by looking
  up), `noclip_speed_mult`, `noclip` (bool, current state).

### `handle_noclip(delta) -> bool`

Gate the toggle with an optional `OS.has_feature("debug")` check so the
released game has no noclip while the editor run keeps it (other useful
feature tags: `web`, `linux`, `android`, …). Toggle on
`Input.is_action_just_pressed("_noclip")`: `noclip = !noclip`.

- On entering noclip: disable the CollisionShape3D (`disabled = true`).
  **FLAG — value on screen only:** whether the shape is re-enabled on exit
  is not spoken in the captions; re-enable it when leaving noclip or the
  player falls through the floor.
- Reset `noclip_speed_mult` to **3** (its default) every time noclip
  starts, so each flight begins at the same speed.
- Speed: `speed = get_move_speed() * noclip_speed_mult`, and if sprint is
  held, multiply further (episode's preference — exact extra factor on
  screen only). Set `velocity = cam_aligned_wish_dir * speed`, then move
  by adjusting `global_position += velocity * delta` directly — do NOT call
  `move_and_slide()` in noclip.
- **Momentum on exit is a deliberate choice:** because velocity was set
  (not position teleported), stopping noclip while flying fast keeps you
  flying. If you don't want that, set `velocity = Vector3.ZERO` every
  frame in noclip instead.
- In `_physics_process`, call this first and wrap the rest: `if not
  handle_noclip(delta): <ground/air/water/ladder physics + move_and_slide>`.
  `handle_noclip` returns true while noclipping so no other physics runs.

### Scroll-wheel speed control

In `_unhandled_input`, on `InputEventMouseButton` wheel up/down:
`noclip_speed_mult = min(noclip_speed_mult * 1.1, 100)` (up) and
`noclip_speed_mult = max(noclip_speed_mult * 0.9, 0.1)` (down). Clamps
spoken: max **100**, min **0.1**.

### Pitfalls

- `cam_aligned_wish_dir` computed from the **body** basis instead of the
  camera basis: you can fly horizontally but not up/down.
- `move_and_slide()` still running under noclip: the `if not
  handle_noclip(...)` wrapper must also cover the `move_and_slide()` call.

---

## 16. Smooth up/down stair handling — M03

Source: M03 "Smooth Up & Down Stair Handling | Godot 4 FPS Controller
Tutorial" — https://www.youtube.com/watch?v=Tb-R3l0SQdc —
`~/workspace/research_notes/majikayo-fps-20261208/transcripts/03-Tb-R3l0SQdc.en.srt`
Related: M01 (surf's `is_surface_too_steep` reused here, simplified);
§1–§2 (no stair handling in the E-series — this is new capability).

### The problem

A CharacterBody3D capsule has no stair handling: walking up stairs you get
stuck on each step edge; walking down you bounce/fly off them. Ramps
sometimes fix it, sometimes stick. The episode's method uses two RayCast3Ds
plus `PhysicsServer3D.body_test_motion` to teleport the body by exact,
collision-safe amounts, then smooths only the **camera** (not the physics).

### Rejected quick fix

A CollisionShape3D with a SeparationRayShape3D pointing down-forward in
front of the character does push you up stairs — but jerky, and it ignores
`floor_max_angle` entirely (you can walk up walls) and does nothing for
descent. Do not use it.

### Setup

- Two RayCast3D children of the CharacterBody3D, both pointing straight
  down (target_position Y negative — the editor gizmo is unclear, double
  check the direction), both unique-named:
  - `stairs_ahead_raycast_3d` — length slightly longer than max step
    height; repositioned in code per frame.
  - `stairs_below_raycast_3d` — at the base of the character, target
    length **-0.75**.
- Variables: `max_step_height` = **0.5** (episode value; ray lengths
  **0.55** and **0.75** follow from it — each slightly longer than the max
  step), `did_snap` (whether we snapped to stairs last frame),
  `last_frame_was_on_floor` (frame number, initialised to **-INF** so the
  first frames never count as "was on floor").
- `floor_max_angle` = **45°** (CharacterBody3D default; the episode keeps
  it). `is_surface_too_steep(normal)`: true if the angle between the normal
  and up exceeds `floor_max_angle`.
- In `_physics_process`, at the very start: `if is_on_floor():
  last_frame_was_on_floor = Engine.get_physics_frames()` (frame counter).

### Helper: `run_body_test_motion(from: Transform3D, motion: Vector3, result) -> bool`

Wraps `PhysicsServer3D.body_test_motion(get_rid(), params, result)`:
build a `PhysicsTestMotionParameters3D`, set `from` and `motion`, pass an
empty `PhysicsTestMotionResult3D` when collision info isn't needed. The
result's `get_travel()` returns displacement up to the first collision —
the key value: it gives the exact safe position just before impact, so you
can teleport the body there without clipping.

### Snap down (descending stairs)

`snap_down_to_stairs_check()`, called in `_physics_process` **immediately
after** `move_and_slide()` (calling it earlier looks less smooth):

1. `did_snap = false`. Condition: not on floor AND `velocity.y < 0`
   (only snap while moving down, never during a jump) AND (was on floor
   last frame OR snapped last frame — the snap itself doesn't always
   register as on-floor, so track it separately) AND `floor_below` (below).
2. `floor_below`: `stairs_below_raycast_3D.is_colliding()` AND its
   collision normal is not too steep. Without this, stepping off a plain
   ledge snaps you to the platform edge below — the ray proves there are
   actually stairs/floor under you.
3. Run `body_test_motion` from the current global transform, motion
   straight down by `max_step_height`. If it hits, `translate_y =
   result.get_travel().y`; add that to the Y position and call
   `apply_floor_snap()` so `is_on_floor()` updates. Set `did_snap = true`.
   (If the body test hits a step edge instead of the tread, the snap may
   not register as on-floor — that is what the `did_snap` tracking from
   step 1 covers next frame.)

### Step up (ascending stairs)

`snap_up_stairs_check() -> bool`, called in `_physics_process` wrapping
`move_and_slide()`:

1. Only run if on floor (or snapped last frame, which counts as on floor).
2. `expected_movement = Vector3(velocity.x, 0, velocity.z) * delta`.
   Test start pose = global transform shifted forward by
   `expected_movement` and up by `2 * max_step_height` (forward motion
   plus clearance so an overhead obstacle doesn't false-positive).
3. Run `body_test_motion` from that pose, motion straight down by
   `max_step_height` (plus the clearance). Accept only if it hits AND the
   collider is a StaticBody3D (CSG shapes with "use collision" count).
4. `step_height = collision_point.y - global_position.y`. Accept only if
   `step_height <= max_step_height` AND not too small (tiny steps cause
   shaking — the episode gives no numeric lower bound, tune it) AND the
   collision is at foot level, not high on the body.
5. The capsule's collision normal is unreliable on step edges, so verify
   with the ray: move `stairs_ahead_raycast_3d` to the collision point +
   step height, nudge it forward in the movement direction, call
   `force_raycast_update()` (a moved ray doesn't update until next frame
   otherwise), and require it to be colliding with a not-too-steep surface.
6. If all checks pass: save the camera position for smoothing (below),
   set `global_position` to the test pose + travel (the safe pre-collision
   position), call `apply_floor_snap()`, set `did_snap = true`, return
   true. **If it returns true, skip `move_and_slide()` that frame** — the
   body already moved via the test — and skip the snap-down check too
   (you just snapped up).
7. Jump reliability: treat "snapped to stairs" as on-floor for the jump
   check (`is_on_floor() or did_snap`), otherwise jumping while running up
   stairs intermittently fails.

### Camera smoothing (visual only — physics stays snappy)

The episode's position: perfect stair physics is hard; smooth the camera,
not the body. Same advice for the third-person player model (animate/lag
it visually; don't smooth the physics).

- Node structure: Head (at eye height, e.g. 1.79) → `camera_smooth`
  (Node3D, unique-named, at 0,0,0) → Camera3D (at 0,0,0). The camera
  pivots around the head origin, so the smooth node only ever offsets Y.
- `save_camera_position_for_smoothing()`: store the smooth node's global
  position before any stair snap changes the body position. Call it right
  before setting the new Y in both snap functions.
- `smooth_camera(delta)`, called at the end of every physics frame:
  if a saved position exists, set the smooth node's global Y to the saved
  Y, clamp its local Y to **±0.7** (so a teleport can't fling the camera
  far from the body), then `move_toward` its local Y toward 0 by
  `max(current_speed, walk_speed / 2) * delta` — the `walk_speed / 2`
  floor keeps smoothing alive when the player stops mid-stairs. When Y
  reaches 0, clear the saved position and stop smoothing.
- Also works on ramps, and unlike the SeparationRayShape3D fix it respects
  `floor_max_angle`.

### Pitfalls

- Snap triggers when stepping off a ledge into thin air: the
  `stairs_below` ray check (`floor_below`) is missing.
- Jitter on tiny steps: no minimum step-height filter in the step-up check.
- Camera snaps with the body on stairs: `save_camera_position...` isn't
  called before the position change, or `smooth_camera` isn't called at
  the end of the frame.
- Ray pointing up: both rays must have negative target Y; the editor gizmo
  barely shows direction.

---

## 17. Crouch + sourcelike crouch jump — M04

Source: M04 "Crouch + Sourcelike Crouch Jump | Godot 4 FPS Controller
Tutorial" — https://www.youtube.com/watch?v=Z7-yDGMpKh0 —
`~/workspace/research_notes/majikayo-fps-20261208/transcripts/04-Z7-yDGMpKh0.en.srt`
Related: §2 (E02 crouch) and §7 (E11 state-machine crouch) — this is the
**sourcelike alternative** to both. Same feature, different implementation:
no AnimationPlayer, no ShapeCast3D, no state — instant capsule resize plus
`move_toward` head smoothing, a `test_move` headroom check, and a crouch
jump that tucks the legs for extra air time.

### Setup

- Input action `crouch` (episode: **Ctrl**, plus a gamepad trigger).
- Node structure for the head (extends M03's): `head_original_position`
  (Node3D, holds the real eye height) → `head` (Node3D, unique-named, at
  0,0,0) → `camera_smooth` → Camera3D. Only the inner `head` node moves
  when crouching; the outer node keeps the standing pose.
- Variables: `crouch_translate` = **0.7** (how much shorter the capsule
  gets), `crouch_jump_add` (extra air time from crouch-jumping — **FLAG:
  value on screen only**), `is_crouched` (bool).
- `@onready` save the original capsule height — reading it before the
  CollisionShape3D is instantiated errors.

### `handle_crouch(delta)`

Called at the top of `_physics_process`. Hold-style only (the §2 toggle
option is not rebuilt here): `is_crouched = Input.is_action_pressed("crouch")`
except for the uncrouch gate below.

1. **Speed:** in `get_move_speed()`, if crouched return
   `walk_speed * 0.8` (80% of walk speed; sprint is ignored while crouched).
2. **Capsule:** `collision_shape.shape.height = original_height -
   crouch_translate` if crouched, else `original_height`; then
   `collision_shape.position.y = height / 2` so the capsule base stays at
   the body's origin (assumes the body origin is at floor level, as in
   M01).
3. **Head (smoothed, not snapped):** `head.position.y =
   move_toward(head.position.y, -crouch_translate if is_crouched else 0,
   7 * delta)` — speed **7** "felt the best". Direct assignment works but
   snaps; the `move_toward` is what makes it feel smooth.
4. **Uncrouch headroom check:** don't just set `is_crouched = false` on
   key release. Instead: `else if is_crouched and not
   self.test_move(global_transform, Vector3(0, crouch_translate, 0))` —
   `test_move` simulates moving the body up by the crouch amount and
   returns true if it would hit something. Only uncrouch when it returns
   false (clearance above). This replaces §2/§7's ShapeCast3D + 0.1 s
   poll with a single built-in call. (No re-poll loop: if blocked, the
   player simply stays crouched until the key is released *and* the test
   passes — the check runs every physics frame via the hold logic.)

### Crouch jump (extra air time)

The Source mechanic: crouching mid-air tucks the legs, so the capsule
shortens and the player gains clearance / effective jump height.

1. Track `was_crouched_last_frame = is_crouched` before the crouch state
   can change.
2. If the crouch state changed this frame AND the player is not on the
   floor (use the M03 "on floor or snapped" test if you have it):
   `translate_y_if_possible = crouch_jump_add` if now crouched, else
   `-crouch_jump_add` (removing the bonus when uncrouching mid-air).
3. **Never translate blindly:** run `test_move` with that Y offset first
   and take the result's `get_travel().y` — the safe distance. If the
   player would hit a ceiling (crouching) or the floor (uncrouching), only
   move the safe amount; it can be 0.
4. Apply `global_position.y += travel.y`. To keep the head at the same
   world height while the legs tuck (only the capsule changes), subtract
   the same `travel.y` from the head's Y, then clamp `head.position.y`
   between 0 and `-crouch_translate`.
5. **Deliberate imperfection:** the episode sets the crouch-jump translate
   to `crouch_translate * 0.9`, NOT the full 0.7 — the missing 10% makes the
   camera jitter slightly on a crouch jump, which acts as a visual
   notifier that you're crouch-jumping (in Source games you can otherwise
   barely tell). Do not "fix" this to 1.0 unless you want to lose the cue.

### What this does NOT cover

- No player-model crouch animation: the capsule mesh just shrinks (the
  episode calls the bean-capsule look funny and leaves real-model crouch
  animation for the future player-model episode). §2/§7's AnimationPlayer
  approach is the alternative if you want a posed crouch.
- No crouch-while-sprinting → slide transition; §8 covers that in the
  state-machine series.

### Pitfalls

- Standing up inside a ceiling and getting stuck: the `test_move`
  headroom gate on uncrouch is missing.
- Crouch jump clipping through a ceiling/floor: translating by the full
  `crouch_jump_add` without the `test_move` + `get_travel()` clamp.
- Head snapping on crouch: the head Y is assigned directly instead of via
  `move_toward(..., 7 * delta)`.

---

## 18. Water movement + visual effect — M05

Source: M05 "Water Movement + Visual Effect | Godot 4 FPS Controller
Tutorial" — https://www.youtube.com/watch?v=HzQvI4wwr-0 —
`~/workspace/research_notes/majikayo-fps-20261208/transcripts/05-HzQvI4wwr-0.en.srt`
Related: M02 (same `handle_*_physics` returns-bool pattern);
`cam_aligned_wish_dir` from M02 is required here.

### What to build

Swimming inside marked water volumes, with reduced gravity, slow
acceleration (water resistance), a faster swim-up on jump, and damping
toward zero — plus a drop-in WaterMaker3D scene for the visuals (fog +
screen ripple/blur when the camera is underwater).

### Detection — Area3D + group

- Any swimmable volume is an Area3D whose collision shape matches the
  water volume, on the same physics layer as the player (layer 1 in the
  episode — the camera-underwater ShapeCast depends on it), added to the
  group `water_area`. **FLAG — group name uncertain from captions:** the
  auto captions render it as "watercore area" in two places; `water_area`
  is the most plausible reading. Verify against the GitHub source before
  relying on the name.
- `handle_water_physics(delta) -> bool`: `if
  get_tree().get_nodes_in_group("water_area").all(func(area): return not
  area.overlaps_body(self)): return false` — i.e. not underwater, run
  normal ground/air physics. Otherwise run the water code and return true.
  (`Array.all` with a lambda: true only if every element passes the test.
  A plain loop over the areas is equivalent and easier to read.)

### Water movement

Inside `handle_water_physics(delta)`:

1. **Reduced gravity:** `if not is_on_floor(): velocity.y -= gravity *
   0.1 * delta` — 10% of normal gravity underwater.
2. **Slow acceleration (resistance feel):** `velocity +=
   cam_aligned_wish_dir * get_move_speed() * delta` — note `+=` with
   `* delta`, not `=`. Using the camera-aligned wish direction means
   looking up + pressing forward swims up. Horizontal swim speed reuses
   `get_move_speed()`; the episode defines no separate swim speed (you can
   add one).
3. **Swim up:** `if Input.is_action_pressed("jump"): velocity.y +=
   swim_up_speed * delta`. **FLAG — value on screen only:** `swim_up_speed`
   is never spoken in the captions.
4. **Damping:** `velocity = velocity.lerp(Vector3.ZERO, 2 * delta)` —
   every frame the velocity is pulled 2×delta of the way toward zero.
   Higher than 2 = stronger damping / harder to move and faster to stop;
   lower = floatier. The `2` is the episode's tuned value. This is also
   what slows you when you fall into the water.
- In `_physics_process`, wrap the rest like noclip: `if not
  handle_water_physics(delta): <ground/air physics>`; `move_and_slide()`
  still runs afterwards (unlike noclip, which skips it).

### WaterMaker3D visual scene (supplied by the author, CC0)

- A CSGBox3D with a water material (noise texture on the normal map and
  refraction, triplanar world texturing), plus a texture move speed so the
  waves animate across the surface. Colour and fog colour are adjustable.
- Requires a WorldEnvironment with **volumetric fog enabled** and density
  set to **0** globally, so fog only appears inside the water volume.
  Fog seeping out under the water surface is a precision artifact — fix by
  raising the volumetric fog size in Project Settings → Rendering →
  Environment (advanced settings on).
- Underwater screen effect: a TextureRect drawing above the 3D view with
  the ripple shader, `z_index = -10` so it draws **below** all UI
  elements (positive 10 would draw over the UI). Shown when the camera is
  detected underwater (the episode uses a camera ShapeCast against layer 1
  for this; details on screen only).
- Any Area3D in the `water_area` group swims the same way with or without
  the WaterMaker3D visuals — the visuals are optional.

### Pitfalls

- Water Area3D on a different layer than the player: overlap detection and
  the camera-underwater check both fail — keep layer 1 on both.
- `velocity = cam_aligned_wish_dir * speed` (assignment) instead of `+=`:
  kills the slow-acceleration resistance feel and the damping has nothing
  to work against.
- Group name mismatch: if the areas aren't in the group the code queries,
  `handle_water_physics` always returns false and swimming never engages.

---

## 19. Sourcelike ladder movement + ladder boost — M08

Source: M08 "Godot 4 Sourcelike Ladder Movement Tutorial | Intuitive
Movement & Ladder Boost" — https://www.youtube.com/watch?v=uW01u_1PldI —
`~/workspace/research_notes/majikayo-fps-20261208/transcripts/08-uW01u_1PldI.en.srt`
Related: M01 (dot product, `wish_dir`, `is_surface_too_steep` thinking);
M05 (same group-query detection pattern). No equivalent in the E-series —
ladders are new capability here.

### Design goal (Counter-Strike: Source behaviour)

Ladder movement should match the player's *intention*, inferred from where
they look and what they press — not just "W = up". Looking at the ladder +
W = climb up; looking away + W = climb down (you're probably trying to get
off); looking down while facing the ladder still climbs up, just slower.
Climbing speed depends on look angle, and looking up at **45°** is the
fastest way up — faster than looking straight up. Strafing into the ladder
while pressing forward doubles climb speed (the **ladder boost**, a
skill-based Source mechanic the episode deliberately keeps).

### Ladder scene setup

- Node3D container holding: a visual ladder (CSGBox3D rungs/rails — visual
  only), an **Area3D** (the climbable volume), a `top_of_ladder` marker
  (Node3D, for top-mount detection), and a StaticBody3D wrapping the
  visual model so it collides.
- **Orientation is load-bearing:** the ladder model must sit in the Area3D's
  **negative Z** direction, with the Area3D's centre offset toward
  **positive Z** — all the movement math is relative to the ladder's
  transform, and a 90° rotation error here (the episode makes exactly this
  mistake on camera and fixes it) breaks every direction check. The
  Area3D must be unrotated, offset +Z from the model.
- Area3D collision shape: same X/Y size as the ladder, flush with it,
  protruding in +Z enough to catch the player but not so thin they can't
  mount (too thin = glitchy mount/dismount or no catch at all) and not so
  wide they get snapped from far away (the mount check below clamps the
  Z distance).
- Position the Area3D so the player has room to climb without getting
  stuck in the ladder, but close enough that climbing onto the top platform
  is easy. Tune per character size.
- Add the Area3D to the group `ladder_area_3d`. **FLAG — group name
  uncertain from captions:** auto captions render it as "ladore area 3D";
  `ladder_area_3d` is the most plausible reading — verify against the
  GitHub source.

### `handle_ladder_physics(delta) -> bool`

Variable: `climb_speed` — **FLAG: value on screen only.** `cur_ladder`
tracks the ladder currently being climbed (null when not climbing).

1. **Find/stay on a ladder:** if `cur_ladder != null` and still
   overlapping its Area3D, keep climbing. Else set `cur_ladder = null`
   and scan `get_tree().get_nodes_in_group("ladder_area_3d")` for an
   Area3D overlapping the body; first hit wins, then break. None found →
   return false (normal physics runs).
2. **Relative space:** `ladder_transform_inv =
   ladder.global_transform.affine_inverse()` — affine inverse (not plain
   `inverse()`) because it also inverts scale. Player position relative to
   the ladder: `ladder_transform_inv * global_position`. Directions use
   the **basis** only (no position): `ladder_transform_inv.basis * dir`.
3. **Input in ladder space:** `forward_move` = +1 for W/up, -1 for S/down;
   `side_move` = +1/-1 for D/A. Build `Vector3(side_move, 0,
   -forward_move)` (forward is -Z), multiply by the **camera's** global
   basis (so looking up makes W point up), then by the ladder's inverse
   basis. Now both components are relative to the ladder surface.
4. **Strafe velocity:** `strafe_vel = (forward_move_rel.x +
   side_move_rel.x) * climb_speed` — how much of the input points
   sideways along the ladder. Pressing W while looking sideways counts as
   strafing here, which is what lets you dismount sideways.
5. **Climb velocity (the subtle part):**
   - Strafing into the ladder (-Z in ladder space) moves you **up**;
     strafing away moves you **down**. (Sign arrived at by trial and
     error in the episode — verify the sign in your own build.)
   - Look bias: `cam_forward_amount = camera.global_transform.basis.z.dot(ladder_forward)`
     — how much the camera faces away from / toward the ladder.
     Then rotate `Vector3.UP` **-45°** (toward the ladder) and dot it with
     the ladder-relative forward move: this is the 45° bias — looking
     45° up at the ladder gives dot = 1 (max climb), looking straight up
     gives less. Multiply by `cam_forward_amount` so the bias flips when
     looking away from the ladder (then the same input climbs down).
   - `climb_vel = (strafe_into_ladder_component + biased_forward_component)
     * climb_speed`.
   - **Ladder boost falls out of this:** strafe and climb are computed
     separately and each multiplied by `climb_speed`, so pressing W
     (looking up) + strafing into the ladder at the same time gives ~2x
     climb speed. To remove it, clamp the combined velocity to
     `climb_speed`.
6. **Back to world space:** `velocity = ladder.global_transform.basis *
   Vector3(strafe_vel, climb_vel, 0)` (ladder-relative → world), snap the
   player onto the ladder surface by setting the ladder-relative Z position
   to 0 and converting back to global position, then `move_and_slide()`.
   Return true.

### Mount / dismount rules (added after the basic version)

Using `wish_dir` (M01) made relative to the ladder via
`ladder_transform_inv.basis * wish_dir`:

- **Dismount at the bottom:** if on the floor at the bottom of the ladder
  and trying to climb down in any way → `cur_ladder = null`, return false.
- **Mount only on intent (first frame in the area):** if not already
  climbing and the player is mounting from the top (player's
  ladder-relative Y above the `top_of_ladder` marker's relative Y), only
  stay mounted if they're moving toward the ladder; if they're moving
  away, dismount immediately so a clip on the area's edge doesn't yank
  them back on. If not mounting from the top (e.g. falling past it), only
  mount if `wish_dir` in ladder space points toward the ladder (-Z) —
  otherwise they were just passing by.
- **Z margin:** only mount if the player's ladder-relative Z is already
  close to the surface (within a small margin of the area). This stops
  jitter from edge clips and makes getting off easier.
- **Jump off:** if `Input.is_action_just_pressed("jump")` while climbing:
  `velocity = global_transform.basis.z * jump_velocity * 1.5` (away from
  the ladder — basis.z points out of it), `cur_ladder = null`, return
  false. With the episode's jump velocity ~7, that's ~10.5 outward.
  (The "7" is spoken approximately — "I think my jump velocity is like 7".)

### Pitfalls

- Ladder rotated 90° (model not at -Z / area not at +Z): every direction
  check inverts. The episode does this to itself on camera — check the
  gizmo axes (red X, green Y, blue Z) before debugging code.
- Mounting whenever the Area3D overlaps, regardless of intent: players get
  yanked onto ladders they walk or fall past. The mount-intent checks
  (wish direction toward ladder + Z margin) are what prevent this.
- Removing the ladder boost by accident: clamping combined velocity to
  `climb_speed` removes a mechanic Source players expect; keep it unless
  you deliberately want it gone.

---

## 20. Third-person movement mode — M09

Source: M09 "Godot 4 Third Person Movement Mode | Adding To My Character
Controller Template" — https://www.youtube.com/watch?v=r1aXngSlvg0 —
`~/workspace/research_notes/majikayo-fps-20261208/transcripts/09-r1aXngSlvg0.en.srt`
Related: M01/M02 (`wish_dir`, `cam_aligned_wish_dir`, controller look);
M08 (ladder code updated here to use the active camera). No equivalent in
the E-series — third person is new capability here.

**Scope note:** the author calls this a lower-effort video (less script
review than M01–M08). The captions cover the structure and the key
formulas, but several values are on screen only and the rotation-smoothing
formula is presented as "tweaked until it looked right" rather than
derived.

### Node setup — separate yaw and pitch nodes

Under the Head node, add:

- `third_person_orbit_cam_yaw` (Node3D, unique-named)
  - `third_person_orbit_cam_pitch` (Node3D, unique-named)
    - **SpringArm3D** — with a **sphere shape** (acts as a shapecast
      rather than a raycast; the episode finds the sphere less glitchy
      than a raw ray)
      - `third_person_camera_3d` (Camera3D)

Yaw and pitch must be separate nested nodes: pitching and yawing one node
mixes the rotations and the camera ends up upside down. Apply pitch first
(on the inner node), then yaw (on the outer node) — rotating Y on the yaw
node after pitching X on the pitch node behaves as expected. Only ever
rotate the yaw node's Y and the pitch node's X.

The SpringArm3D pulls its children (the camera) toward the pivot when its
sphere hits a wall — the standard "camera doesn't clip through walls"
behaviour.

### Camera style enum + switching

```gdscript
enum CameraStyle { FIRST_PERSON, THIRD_PERSON_VERTICAL_LOOK, THIRD_PERSON_FREE_LOOK }
@export var camera_style: CameraStyle: set(v): camera_style = v; update_camera()
```

- Three modes: first person; third-person vertical look (Gears-of-War-like
  but centred behind the character, not over-the-shoulder — camera yaw
  locked forward, body rotates with the mouse); third-person free look
  (camera orbits freely around the character, body turns to face movement).
- `get_active_camera()`: returns Camera3D in first person, else
  `third_person_camera_3d`. Replace every camera-dependent reference with
  this — `cam_aligned_wish_dir` (M02/M05), ladder look direction (M08),
  controller look — so water/ladder movement follows whichever camera is
  live.
- `update_camera()`: skip if not inside the tree yet (the setter can fire
  before `_ready` — a safety check the episode uses often). Then set the
  appropriate camera's `current = true`. Guard: only switch if none of the
  cameras is already current elsewhere in the scene (e.g. a cutscene
  camera) — the episode checks this with `Array.any()` over both cameras,
  noting a plain pair of `if camera.current == false` checks would do the
  same. Call `update_camera()` from `_ready` and every physics frame (so
  the active camera is always correct for the selected style).

### Mouse look per mode

In `_unhandled_input`, while the mouse is captured:

- **Free look:** rotate the orbit yaw node Y by `-relative.x *
  look_sensitivity` (episode's value: **0.06**, "really low" — mouse
  movement is very sensitive otherwise) and the orbit pitch node X by
  `-relative.y * look_sensitivity` (same ±90° clamp idea as first person).
- **Vertical look / first person:** lock `orbit_cam_yaw.rotation.y = 0`
  (camera looks directly forward) and rotate the **body** with the mouse
  as in M01, plus the normal camera pitch.
- Controller (right stick): same split — vertical/first-person rotates the
  body; free look rotates the orbit yaw node. Keep
  `orbit_cam_pitch.rotation.x` synced to the first-person camera's
  `rotation.x` when using the controller so the two don't drift apart.

### Free-look movement direction + character facing

- **Wish direction in free look** comes from the **orbit yaw node**, not
  the camera: `wish_dir` is computed from the yaw node's horizontal
  rotation, so W moves the character in the direction the camera is
  orbited to face (not the direction the camera is pitched).
- **Character turns to face movement** (in `_process`, every frame, only
  in free look and only while moving, i.e. `wish_dir.length() != 0`):
  1. `forward = -global_transform.basis.z` (negated — the episode's model
     faces -Z... actually basis.z points backward for their character, so
     negate to get forward; flip the sign if your model faces +Z).
  2. `angle = forward.signed_angle_to(wish_dir, Vector3.UP)` — the angle
     to turn, max **180°** (PI) when moving directly opposite.
  3. `rot_towards = lerp_angle(global_rotation.y, global_rotation.y +
     angle, max(0.1, <angle-proportional term>))` — the episode lerps at
     most **10% per frame**, scaled up by how far there is to turn (the
     exact scaling expression is on screen only; the author describes it
     as tweaked until it looked right — a larger turn rotates faster).
  4. Apply: `global_rotation.y += rot_towards_delta` where the delta is
     `new_rotation - old_rotation`, then **subtract the same amount from
     `orbit_cam_yaw.rotation.y`**. The counter-rotation keeps the free-look
     camera stationary in world space while the body turns underneath it
     (the alternative is making the orbit cam a top-level node, which
     achieves the same thing).
- Result: in free look, W walks the character toward the camera-facing
  direction and the body smoothly turns to face where it's going.

### Pitfalls

- Pitch and yaw on the same node: the camera flips upside down when you
  orbit after pitching.
- Wish direction from the camera instead of the yaw node in free look:
  pressing W walks the character in the camera's pitched direction (into
  the ground / sky) instead of horizontally.
- Forgetting the orbit-yaw counter-rotation: rotating the body drags the
  free-look camera around with it, so the camera never stays put.
- `update_camera()` without the not-in-tree guard: the setter fires during
  scene setup and errors.

---

## Majikayo state map (summary)

```
M01 base:  handle_ground_physics / handle_air_physics, Quake accel+friction
           walk 7 / sprint 8.5 / jump 6 / gravity 12 / auto_bhop
           ground accel 14, decel 10, friction 6; air cap/accel/move speed
           on screen only. Surf via clip_velocity + floating motion mode.
M02 noclip: _noclip (V), cam-aligned wish dir, speed mult 3 (scroll ×1.1/×0.9,
           clamp 0.1–100), debug-feature gate, skip move_and_slide.
M03 stairs: max_step 0.5, rays 0.55 / 0.75, body_test_motion snap up/down,
           floor_max_angle 45°, camera-only smoothing (±0.7 clamp).
M04 crouch: capsule -0.7, speed 80% walk, head move_toward 7*delta,
           test_move headroom check, crouch jump ×0.9 (deliberate jitter).
M05 water:  gravity ×0.1, += accel with delta, swim-up on jump,
           damping lerp→0 at 2*delta, Area3D group water_area.
M08 ladders: 45° look bias, strafe+climb each × climb_speed (boost = ~2x),
           mount only on intent, jump off = basis.z * jump_vel * 1.5.
M09 third person: orbit yaw/pitch + SpringArm3D (sphere), 3-mode enum,
           wish dir from yaw node, body lerps to face movement (≤10%/frame),
           counter-rotate orbit yaw.
```

Cross-reference: the E-series state machine (§3–§13) and the Majikayo
sourcelike controller (§14–§20) are two complete, incompatible
architectures for the same controller. Do not mix them in one build — pick
one. Shared concepts (capsule sizing, headroom checks, jump feel,
headbob) are noted at the top of each Majikayo section.
