---
name: godot-fps-interaction
description: >
  Object interaction in a Godot 4 FPS: a per-frame raycast from the camera
  centre that reports what the player is looking at, a modular
  InteractionComponent that makes any object interactable with
  focused/unfocused/interacted signals, material-overlay highlighting of
  hovered objects, a context prompt UI ("E — Open Door") below the reticle,
  a MessageBus autoload that decouples scripts with global signals, doors of
  every kind (tweened sliding doors, rotating hinge doors, smart doors that
  swing away from the player, spam-proof open/close doors, automatic Area3D
  doors, physics HingeJoint3D doors, and pushable physics doors), the
  RayCast3D node refactor of the interaction raycast, and picking up and
  carrying RigidBody3D objects.
---

# Godot FPS — Interaction

Merged from episodes E29–E42 of The Godot FPS Project (Make An FPS in Godot 4).
Each section cites its source episode and transcript; all transcripts live under
`~/workspace/try-hards-godot/references/godot-fps-project/transcripts/`.

Also merged 2026-12-08 from the Majikayo Games "Godot FPS Tutorial" playlist
(https://youtube.com/playlist?list=PLbuK0gG93AsHID1DDD1nt4YHcdOmJvWW1) —
episodes M06 and M07, transcripts under
`~/workspace/research_notes/majikayo-fps-20261208/transcripts/`. Majikayo
sections are numbered M06–M07 and appended after the E-series sections.

Related category skills:

- `godot-fps-controller` — the player side of interaction: the FPS controller
  script holds the camera the raycast fires from, and the `interact` input
  action lives there until E41 moves it onto the RayCast3D node.
- `godot-fps-ui-debug` — the context prompt UI (Section 5) is a UI element;
  see that skill for the wider UI and debug-panel patterns.
- `godot-fps-weapons` — the RayCast3D interaction raycast (Section 7) is the
  same recipe as the shooting raycast in E24; see that skill for the
  shooting side of raycasting.

## How the pieces fit together

E29 fires a raycast from the camera centre every frame and stores what it hits.
E30 turns that hit into a per-object component with `focused` / `unfocused` /
`interacted` signals. E31, E32 and E42 all hang off those signals (highlight,
door, pickup). E33 shows a prompt when an object is focused; E34 replaces the
direct UI wiring with a message bus. The door episodes (E32, E35–E40) all extend
the same door component — each adds one mechanism, and they stack: a door can
be rotating *and* smart *and* spam-proof *and* automatic, or physics-based.
E41 moves the raycast into its own RayCast3D node so E42 can reuse it.

---

## 1. Setting Up Object Interaction (E29)

Source: E29 "Setting Up Object Interaction In Godot" —
https://www.youtube.com/watch?v=9-robprotig
Transcript: `~/workspace/try-hards-godot/references/godot-fps-project/transcripts/e29-object-interaction-setup.txt`
Related: E24 shooting raycasting (same raycast recipe, used here for
interaction instead of shooting); E30 turns this raw hit into a component.

### What it is

The foundation of the interaction system: every frame, a raycast from the
centre of the camera reports the object the player is looking at (within a
max distance), and pressing the interact key acts on that object. This episode
only detects and prints — doors, pickups and other behaviours come later.

### Step 1: Where the code lives

Put it in the **FPS controller script**, not in a movement state, because the
player can interact in every state. The controller already holds the camera
reference.

### Step 2: Variables

- `@export var interact_distance: float` — the ray's length, i.e. the maximum
  interaction range. The episode tests with **2** (metres).
- A variable to hold the raycast result / the currently-hit collider (the
  episode calls it the interact cast result; E30 refines this into
  `current_cast_result` vs `interact_cast_result`).

### Step 3: The per-frame raycast

Add an `interact_cast()` function and call it every frame from
`_physics_process()`. It is the same recipe as E24, with the range swapped in:

```gdscript
func interact_cast() -> void:
    var camera: Camera3D = <your camera reference>
    var space_state: PhysicsDirectSpaceState3D = camera.get_world_3d().direct_space_state

    var screen_center: Vector2 = get_viewport().size / 2
    var origin: Vector3 = camera.project_ray_origin(screen_center)
    var end: Vector3 = origin + camera.project_ray_normal(screen_center) * interact_distance

    var query := PhysicsRayQueryParameters3D.create(origin, end)
    query.collide_with_bodies = true
    var result: Dictionary = space_state.intersect_ray(query)

    current_cast_result = result.get("collider")
```

Notes:

- The ray starts at the screen centre because that is where the reticle
  (effectively the player's mouse) is.
- `intersect_ray()` returns a Dictionary with `collider`, `collider_id`,
  `position`, `normal`, `face_index`, `shape_index` and more — or nothing at
  all when the ray hits nothing (`result` is then empty/null, so guard for
  that).
- The ray only hits objects that have a collision object, in a layer the
  query checks.
- The episode notes this whole raycast block would eventually be better as a
  reusable function in a global script, so it is not rewritten everywhere —
  but it does not do that refactor here. A `RayCast3D` node in the scene is
  mentioned as a valid alternative; the episode prefers code because the
  origin, direction and range are easier to control from the script. (E41
  later does the RayCast3D refactor anyway.)

### Step 4: The interact input

1. Project Settings → Input Map → add action `interact`, bound to the **E** key.
2. In the controller's `_input(event)` (the built-in callback that fires on
   every input event — the episode notes `_input` vs `_unhandled_input`
   ordering is a topic for another video), add:

```gdscript
if event.is_action_pressed("interact"):
    interact()
```

3. Add the `interact()` function. For now it only checks the stored cast
   result and prints it:

```gdscript
func interact() -> void:
    if interact_cast_result != null:
        print(interact_cast_result)
```

### Testing

Aim at a box within 2 metres and press E: the output prints the `StaticBody3D`
node you are looking at. Step back beyond 2 metres, or aim at the sky, and
nothing prints (the cast result is null). The episode's test output shows a
stream of nulls while the per-frame print was still in place — that debug
print is removed once the raycast is confirmed working.

### What this does not do yet

Everything with a collider is "interactable" at this stage — walls and floors
included. Distinguishing real interactables from scenery is the job of E30's
interaction component. The `interact()` print is a placeholder: later episodes
replace it with emitting a signal on the hit object.

---

## 2. The Modular Interaction Component (E30)

Source: E30 "Creating A Modular Interaction Component" —
https://www.youtube.com/watch?v=OpaRvCUDr8o
Transcript: `~/workspace/try-hards-godot/references/godot-fps-project/transcripts/e30-modular-interaction-component.txt`
Related: E29 (the raycast + interact input this plugs into); E31 (uses the
focused/unfocused signals to highlight); E32 (a concrete use of the
interacted signal).

### What it is

A drop-in component: add one `InteractionComponent` node as a child of any
object (box, door, physics object) and that object becomes interactable — no
script on the object itself, no changes to the FPS controller per object. The
episode's motivation is modularity: fewer dependencies between the controller,
weapon and level objects makes the setup portable to other projects.

Assumes the E29 setup: a per-frame camera-centre raycast storing the hit
collider, and an `interact()` function run on the interact key.

### Step 1: The component script

Create `interaction_component.gd`, `extends Node`, with
`class_name InteractionComponent`. Because it has a class name, it appears in
the Create New Node picker by typing "interaction". Extending plain `Node` is
enough — the component needs no 3D presence of its own.

### Step 2: Parent reference and signals

The component must be an **immediate child** of the object it makes
interactable.

```gdscript
var parent: Node

func _ready() -> void:
    parent = get_parent()
    connect_parent()
```

`connect_parent()` adds three **user signals** to the parent — signals created
purely in code with `add_user_signal()`, on a node that has no script of its own:

- `focused` — the player is looking at (hovering over) the object.
- `unfocused` — the player just looked away from it.
- `interacted` — the player pressed interact while looking at it.

Then it connects each signal to a function on the component itself:

```gdscript
parent.connect("focused", Callable(self, "in_range"))
parent.connect("unfocused", Callable(self, "not_in_range"))
parent.connect("interacted", Callable(self, "on_interact"))
```

The three handler functions are proof-of-concept prints in this episode:

- `in_range()` — prints the parent (runs when hovered).
- `not_in_range()` — `pass` for now (runs when un-hovered; the episode notes
  real behaviour comes later).
- `on_interact()` — prints the parent's name (runs on interact).

Debugging tip from the episode: `parent.get_signal_connection_list("focused")`
shows where a signal is connected, if a connection is not firing.

### Step 3: Emit from the FPS controller

The controller already knows what the raycast is hitting. It checks whether
the hit object is interactable simply by asking if it has the user signal:

```gdscript
func interact() -> void:
    if interact_cast_result != null and interact_cast_result.has_user_signal("interacted"):
        interact_cast_result.emit_signal("interacted")
```

That replaces E29's placeholder print. Pressing E while looking at a box with
the component prints the box's name; pressing E while looking at a wall does
nothing.

### Step 4: Focus tracking (don't emit every frame)

Emitting `focused` every frame would spam. Track the previously-hit object and
only act when the hit *changes*:

```gdscript
# Inside interact_cast(), after getting current_cast_result:
if current_cast_result != interact_cast_result:
    if interact_cast_result != null and interact_cast_result.has_user_signal("unfocused"):
        interact_cast_result.emit_signal("unfocused")
    interact_cast_result = current_cast_result
    if interact_cast_result != null and interact_cast_result.has_user_signal("focused"):
        interact_cast_result.emit_signal("focused")
```

So looking at a new object unfocuses the old one, then focuses the new one;
looking at the same object for 100 frames fires nothing extra. (In the
episode's test this prints e.g. "InteractableBox focused" / "InteractableBox
unfocused".)

### Using it

To make an object interactable: add an `InteractionComponent` node as its
child. That is the whole setup — the episode demonstrates making three boxes
interactable by adding the component to each, with no other edits.

### Pitfalls

- The component **must** be a direct child of the interactable object:
  `get_parent()` is how it finds its target, and the signals are added to
  that parent.
- `connect_parent()` must run after `parent` is set in `_ready()` — the
  connections depend on that variable.
- The author flags a design smell himself: the component reaches into another
  node and adds signals to it. It works and keeps objects script-free, but it
  is a deliberate trade-off, not an accident.

---

## 3. Highlighting Interactable Objects (E31)

Source: E31 "Highlighting Interactable Objects in Godot" —
https://www.youtube.com/watch?v=5Ub2kvKnuP0
Transcript: `~/workspace/try-hards-godot/references/godot-fps-project/transcripts/e31-highlighting-interactables.txt`
Related: E30 (the component and focused/unfocused signals this builds on);
E32 (a component that also reacts to interaction).

### What it is

A visual hover cue: when the player's raycast rests on an interactable object,
that object's mesh gets a highlight material; when the player looks away, the
highlight is removed. All of it hangs off the E30 interaction component's
`focused` / `unfocused` signals, so no FPS-controller changes are needed — the
controller already emits those signals.

### Step 1: The highlight material

Create a `StandardMaterial3D` and save it (the episode saves it in the
materials folder as `interactable_highlight`, because the code will preload it):

- **Emission:** green, kept low — a slight tint, not a glow.
- **Albedo:** black.
- **Transparency:** Alpha, with the albedo alpha lowered so the object's
  original texture still shows through the tint.

### Step 2: Overlay, not override

Use the mesh's **`material_overlay`**, not `surface_material_override`. The
overlay sits *on top of* the mesh's existing material, so the original texture
stays visible underneath the highlight. An override would replace the material
entirely.

### Step 3: Wire it into the interaction component

In `interaction_component.gd`:

1. Add an export variable for the mesh (declare export variables before
   regular variables): `@export var mesh: MeshInstance3D`. This is the manual
   route — you pick exactly which mesh gets highlighted, which matters if an
   object has several meshes and you only want one highlighted. Assign it in
   the inspector.
2. Preload the material:
   `var highlight_material: StandardMaterial3D = preload("res://.../interactable_highlight.tres")`.
3. Replace the E30 proof-of-concept prints in the signal handlers:

```gdscript
func in_range() -> void:
    mesh.material_overlay = highlight_material

func not_in_range() -> void:
    mesh.material_overlay = null
```

`in_range` runs on the `focused` signal, `not_in_range` on `unfocused`. That
is the entire effect — the FPS controller's focus tracking from E30 already
calls these at the right moments.

### Step 4: Auto-detect the mesh (optional, recommended)

Manually assigning the mesh on every interactable object gets tedious. Add a
`set_default_mesh()` function, called from `_ready()`:

```gdscript
func set_default_mesh() -> void:
    if mesh != null:
        return
    for child in parent.get_children():
        if child is MeshInstance3D:
            mesh = child
```

It only runs if no mesh was assigned manually, and it scans the parent's
children for a `MeshInstance3D`. With this in place, objects with a single
mesh highlight automatically with no per-object setup.

### Pitfalls

- The auto-detect loop assigns the **last** `MeshInstance3D` child it finds —
  with multiple meshes it may pick the wrong one. For multi-mesh objects,
  assign the mesh manually via the export variable instead.
- The highlight only works if the E30 focus tracking is in place: without the
  `focused` / `unfocused` emissions from the controller's raycast,
  `in_range` / `not_in_range` never run.

---

## 4. Doors

All door episodes extend the same door component, each adding one mechanism.
They stack: a door can be rotating *and* smart *and* spam-proof *and*
automatic, or physics-based. Keep the mechanisms distinct — a tweened door,
a physics door and a pushable door are three different things.

### 4a. The Interactive Door Component — tweened sliding door (E32)

Source: E32 "Interactive Door Component" —
https://www.youtube.com/watch?v=cbnxUUDojQQ
Transcript: `~/workspace/try-hards-godot/references/godot-fps-project/transcripts/e32-interactive-door-component.txt`
Related: E30 (REQUIRED — the door relies on its interacted signal); E31 (the
same component pattern, applied to a door).

> **⚠ Thin transcript warning (kept from the source skill):** this episode's
> transcript is a short summary (~2.6 KB) rather than a full walkthrough. It
> states the structure and the export variables, but it gives **no numeric
> values** for any of them and does not spell out the exact tween calls
> (e.g. the precise `tween_property` / transition / ease setup). The steps
> below follow what the transcript states; **values must be tuned by eye**.
> Verify the tween setup in the episode's source files (Patreon) or by
> testing, rather than assuming defaults.

#### What it is

A reusable door: look at it, press interact, and it slides open, waits, then
slides shut. It is a second component in the E30 pattern — a small script on a
child node that reacts to the interaction component's `interacted` signal, so
the same component can produce different door types just by changing its
export values.

#### Step 1: Build the doorway and the door

- **Wall with a hole:** the episode prototypes with a CSG wall node and a CSG
  box child subtracted from it to cut the doorway. It explicitly notes that in
  a real game the wall should be a mesh, not CSG.
- **The door itself is an `AnimatableBody3D`, not a `StaticBody3D`.** A static
  body does not push other objects when it moves; an animatable body does —
  so a closing door shoves the player out of the way instead of clipping
  through them.
- Add the door mesh as a child of the animatable body and generate its
  collision shape with the "create collision shape" dropdown in the toolbar.

#### Step 2: The door component

Add a plain child node named `door_component` to the door (the animatable
body) and attach a new script with `class_name DoorComponent`.

**Requires the E30 interaction component** on the same parent: the door
component does not detect the player itself — it relies on the interaction
component creating the `interacted` signal on the parent, which fires when the
player presses the interact key while looking at the door. (If you have your
own interaction setup, any signal that fires on interact can go in its place.)

#### Step 3: Export variables

- `direction: Vector3` — the direction the door slides when it opens.
- `door_size: float` — how far it moves (the movement amount; combined with
  direction it gives the open position).
- `speed: float` — how quickly the door moves.
- `close_time: float` — how long the door stays open before closing.
- `transition` and `easing` — tween transition/easing types to shape the
  door's motion.

The episode gives **no default values** for any of these.

#### Step 4: Ready and signal connection

Keep two internal variables: `parent` (the door body) and
`original_position` (the door's closed position, for returning to).

In `_ready()`: set `parent = get_parent()`, store
`original_position = parent.position`, then — once the parent is ready — run a
`connect_parent()` function that connects the parent's `interacted` signal to
the component's `open_door()` function.

#### Step 5: Open, wait, close

- **`open_door()`** creates a tween that moves the parent from its current
  position to `original_position + direction * door_size`, using the exported
  speed, transition and easing. Then a `tween_interval(close_time)` adds a
  delay, followed by a `tween_callback()` that runs `close_door()`.
- **`close_door()`** creates its own tween returning the parent to
  `original_position`.

Because the open position is computed from direction × size, the same
component makes different doors — sliding left, sliding right, different
widths — just by changing the exports.

#### Pitfalls

- A `StaticBody3D` door will not push the player when it closes — use
  `AnimatableBody3D`.
- CSG is a prototyping shortcut in this episode; do not ship the CSG wall as
  final geometry.
- The transcript does not state the exact tween code or any values — verify
  the tween setup in the episode's source files (Patreon) or by testing,
  rather than assuming defaults.

### 4b. Rotating (hinged) doors (E35)

Source: E35 "Create Rotating Doors" —
https://www.youtube.com/watch?v=c-3X9m12WXU
Transcript: `~/workspace/try-hards-godot/references/godot-fps-project/transcripts/e35-rotating-doors.txt`
Related: Builds on the door component from E32 (sliding door with tweened
open/close, speed, transition, and easing settings); E36 makes this door open
away from the player.

Extends the E32 door component with a rotating (hinged) door type that tweens
rotation around the hinge instead of sliding position.

#### Setup: the hinge origin

The door component moves its `AnimatableBody3D` parent, so the parent's origin
must sit on the door's hinge edge before rotation will look right:

1. Check the origin of your door — it must line up with where the hinge
   would be.
2. Adjust the door mesh and collision shape so the door still fits back into
   the doorway once the origin has moved to the edge.

Your mesh origin may differ, or you may have already set it up in your
modelling software — either way, the parent origin must end up on the edge of
the doorway.

#### Script changes

In the door component script, add:

- `rotation_axis` — the axis of rotation, which will likely default to the Y
  axis (the door swings like a normal hinged door).
- `rotation_amount` — how far the door rotates, defaulting to 90 degrees.
- A variable to hold the original rotation.

In `_ready()`, save the door's original rotation so it can be restored when
the door closes.

#### Open and close

- In `open_door()`, add a tween property line for rotation: move toward the
  original rotation plus `rotation_axis * rotation_amount`. Convert the
  rotation amount from degrees to radians first. Keep the existing transition
  type and easing settings.
- In `close_door()`, add a tween property returning to the original rotation.

#### Optional: door-type enum

To keep sliding and rotating doors in one component, add an enum at the top of
the script with the types `sliding` and `rotating`, plus an exported variable
for the door type so you pick it in the Inspector. Then in the open and close
functions use a `match` on the door type: if `sliding`, run the position
tween; if `rotating`, run the rotation tween.

All the existing speed, transition, and easing settings carry over to the
rotating door unchanged.

#### Pitfalls

- If the parent origin is not on the hinge edge, the door will swing around
  its centre (or wherever the origin is) instead of swinging like a hinged
  door — check the origin before touching the script.
- The episode does not give a numeric rotation speed or tween duration — those
  come from the door component's existing settings.

### 4c. Smart doors — always swing away from the player (E36)

Source: E36 "How To Create Smart Doors" —
https://www.youtube.com/watch?v=vBfTInzZvek
Transcript: `~/workspace/try-hards-godot/references/godot-fps-project/transcripts/e36-smart-doors.txt`
Related: Builds on the rotating door from E35 and the door component from
E32; E37 adds open/close state handling on top of this.

#### The idea

A door that always opens away from the player: when the player interacts,
check which side of the door the player is on, and flip the swing direction
if needed. The check uses a dot product:

- A dot product gives the relation between two vectors as a float between -1
  and 1.
- 0 means the vectors are perpendicular, 1 means they point the same way, -1
  means they point in opposite directions.
- Compare the door's facing direction with the direction from the door to the
  player: the sign of the dot product tells you which side of the door the
  player is on.

#### Script changes

In the door component script, add:

- A `ForwardDirection` enum and an exported variable for it.
- Two variables to be assigned later: `rotation_adjustment` and
  `door_direction`.

#### Setting the forward direction manually

Set the forward direction by hand, because your door's orientation may not
match the episode's. The episode's door is aligned to the X axis, so its
forward vector is the global transform's X basis. Yours may be aligned to the
Z axis — or the Y axis, if it's a trap door — so pick the matching basis in
the script.

#### `check_door()`

Add a new function `check_door()`:

1. Use a `match` on the forward direction to set `door_direction` to the
   appropriate basis vector.
2. Get the global position of the door parent (the `AnimatableBody3D` node)
   and the global position of the player. The episode has the player stored
   as a reference in the global autoload script.
3. Compute the direction from the door's position to the player's position,
   then take the dot product of that direction and `door_direction`. The
   result is between -1 and 1 depending on where the player is relative to
   the door.
4. If the dot product is less than 0, set `rotation_adjustment` to -1 (flip
   the rotation); if greater than 0, set it to 1.
5. Then run `open_door()`.

#### Applying the adjustment

In `open_door()`, multiply the rotation by the `rotation_adjustment` modifier
so the door swings the correct way.

#### Wiring

Before testing, change the callable in the `connect_parent()` function from
`open_door` to `check_door`, since `check_door()` is now the first function
that runs when the player interacts.

#### Pitfalls

- The forward direction is set manually per door — a wrong axis choice makes
  the door swing toward the player instead of away.
- The episode does not say what happens when the dot product is exactly 0
  (player exactly perpendicular to the door) — the code only handles less
  than 0 and greater than 0.

### 4d. Open/close doors — state tracking and spam-proofing (E37)

Source: E37 "How To Open and Close Doors" —
https://www.youtube.com/watch?v=iavuRgY--bQ
Transcript: `~/workspace/try-hards-godot/references/godot-fps-project/transcripts/e37-open-close-doors.txt`
Related: Builds on the door component with `check_door()` from E36 (and the
rotating door from E35); E38 replaces the `close_automatically` bool with a
door-operation enum.

#### Script changes

In the door component script, add:

- A `DoorStatus` enum with the options `open` and `closed`.
- An exported bool `close_automatically`, set to `true` by default. Set it to
  `false` in the Inspector for a manual door.
- A `door_status` variable holding the door's current status.

#### Behaviour

At the bottom of `check_door()` (from E36), add a `match` on `door_status`:

- If the door is closed, run `open_door()`.
- If the door is open, run `close_door()`.

In both `open_door()` and `close_door()`, set `door_status` at the top of the
function — `open` when opening, `closed` when closing. This ensures the same
function can't run twice if the player spams the interact button.

In `open_door()`, check the `close_automatically` bool: if true, automatically
run `close_door()` after the close-time interval runs out. If false, the door
stays open until the player interacts with it again.

#### Pitfalls

- `close_automatically` defaults to true, so a door is auto-closing unless
  you explicitly set it to false per door in the Inspector.
- The episode does not give a numeric value for the close-time interval —
  that comes from the door component's existing settings.

### 4e. Automatic doors — Area3D trigger zones (E38)

Source: E38 "How To Make Automatic Doors" —
https://www.youtube.com/watch?v=5POMEd66f04
Transcript: `~/workspace/try-hards-godot/references/godot-fps-project/transcripts/e38-automatic-doors.txt`
Related: Builds on the door component from E35–E37 (rotating/smart doors,
open/close state); E39 adds a physics door type to the same component.

#### The idea

Create an area that acts as a trigger for when the player enters and exits.
The episode converts the door component itself into an `Area3D` so the trigger
and the door logic stay under one component.

#### Script changes

1. Change the node the door component script extends from `Node` to `Area3D`.
   You may need to restart Godot for this to update.
2. This throws an error for the existing `rotation` variable name, because
   `Area3D` already has a `rotation` reference. Rename that variable — and its
   one occurrence in `open_door()` — to `rotation_axis`.
3. Add a `DoorOperation` enum with three types: `manual`,
   `close_automatically`, and `open_and_close_automatically`.
4. Add an exported `door_operation` variable holding the new enum, so you
   switch modes per door in the Inspector.

#### Wiring by mode

- In `connect_parent()`, only interact with the door when in manual mode: add
  an `if` checking for `manual`, and only then connect the interaction signal
  to `check_door()`.
- In `open_door()`, replace the check of the old `close_automatically` bool
  with a check for the `close_automatically` door operation. The old
  `close_automatically` bool can then be deprecated or deleted.

#### The trigger area

Add a `CollisionShape3D` as a child of the door component (now an `Area3D`).
This collision shape is the trigger area for the player. The episode uses a
sphere shape — adjust its size to how far away you want the door to trigger.

Use the built-in `body_entered` and `body_exited` signals (renamed in the
episode to `on_trigger` and `off_trigger`). Connect them to the script and run
a door-operation check for the `open_and_close_automatically` type: if true,
run `check_door()`.

#### Pitfalls

- Changing the base class to `Area3D` requires a Godot restart to take effect,
  and breaks the `rotation` variable name — rename it to `rotation_axis`
  before testing.
- The trigger fires on any body entering the area, not just the player — the
  episode does not mention filtering by body, so add a player check if other
  physics bodies can enter the zone.

### 4f. Physics doors — HingeJoint3D + impulse (E39)

Source: E39 "Open Doors With Physics" —
https://www.youtube.com/watch?v=-ZMzFwiWWc0
Transcript: `~/workspace/try-hards-godot/references/godot-fps-project/transcripts/e39-physics-doors.txt`
Related: Builds on the door component from E35–E38 (including the smart-door
side check from E36); E40 lets the player push this door open by walking into
it.

#### Node structure

- The door itself is a `RigidBody3D` containing the door mesh and the
  collision shape. It also holds the interaction component (from E29/E30) and
  the door component.
- Add a `HingeJoint3D` node. It acts as a hinge physics constraint, setting an
  angular limit for the door's movement.
  - The hinge joint needs a reference to the door `RigidBody3D`, loaded into
    `Node A`.
  - Make sure the hinge joint's orientation is correct for your door — check
    the viewport gizmo when the node is selected; it shows the angular limit
    settings.

#### Script changes

In the door component script, add:

- A new door type named `physics` (added to the door-type enum from E35).
- An exported variable `physics_force` — the amount of impulse added to the
  door when the player interacts with it. The episode gives no numeric value
  for it.

#### Wiring

- In `connect_parent()`, add a check for the door type: if it is `physics`,
  connect the interaction signal from the interaction component to
  `check_door()`.
- In `check_door()`, reuse the existing checks from E36 — the door's forward
  direction and the direction to the player, compared with a dot product — to
  set `rotation_adjustment` (which side of the door the player is on).
- After that check, add an `if` for the physics door type: set a new variable
  `door` to the parent cast as a `RigidBody3D` (the cast is done so the editor
  gives autocompletion), then call `apply_impulse()` on it using the door
  direction as the impulse vector, multiplied by `physics_force` and by the
  negative `rotation_adjustment`.

This pushes the door physically away from the player, on whichever side the
player is standing — the same two-way behaviour as the smart door from E36,
but driven by physics instead of a tween.

#### Pitfalls

- The hinge joint's orientation and angular limits must be set correctly, or
  the door will swing the wrong way or beyond its frame — verify with the
  viewport gizmo.
- The impulse direction depends on the E36 forward-direction setup; a wrong
  forward axis flips which way the door is pushed.
- The episode gives no value for `physics_force` — tune it per door until the
  swing feels right.

### 4g. Pushable physics doors — walking into the door (E40)

Source: E40 "Pushable Physics Doors With the Player" —
https://www.youtube.com/watch?v=onSphlnR04k
Transcript: `~/workspace/try-hards-godot/references/godot-fps-project/transcripts/e40-pushable-physics-doors.txt`
Related: Builds on the physics door from E39 (a `RigidBody3D` door the player
can now push open without interacting); the physics component here is a
standalone, modular addition to any FPS controller.

#### The problem

A `CharacterBody3D` doesn't interact with physics objects like a
`RigidBody3D` does, so the player can't push a physics door (or any rigid
body) just by walking into it. The fix is manual collision work on top of
`move_and_slide()`.

#### Setup

Add a new node to the FPS controller scene, as a child of the parent, called
`physics_component` (the component is modular — it works in your own
controller even if you haven't followed the series). Attach a new script, e.g.
`physics_component`.

The script needs three exported variables:

- `controller` — a reference to the `CharacterBody3D` node.
- `force` — the amount of base force applied to physics objects. The episode
  gives no numeric value.
- `enabled` — a bool to switch the mechanic off and on.

#### How it works

In `_physics_process()`:

1. `CharacterBody3D` has no collision signal, but `move_and_slide()` is
   constantly checking collisions — tap into that data with
   `get_slide_collision_count()` and the `KinematicCollision3D` it returns.
2. If `enabled` is true and `get_slide_collision_count() > 0` (i.e. the player
   is colliding with something), take the last slide collision.
3. If that collision's collider is a `RigidBody3D`, apply an impulse to it:
   - **Direction:** the collision normal, negated — the object should move
     away from the point of contact, opposite to the collision.
   - **Speed:** the player's velocity, clamped between 1 and 10, so faster
     movement creates more force and slower movement less.
   - **Impulse position:** the exact global position of the collision — but
     `apply_impulse()` needs the position offset from the collider's origin,
     not the global position, so subtract the collider's global position from
     the collision position to get the relative offset.
   - Apply the impulse as `direction * speed * force` at that offset position.

#### Result

The player can now push a physics door open simply by walking into it — and as
a side benefit, push other rigid bodies around too.

#### Pitfalls

- The episode uses Jolt physics in Godot 4.3 — physics interactions may vary
  if you use the default Godot physics engine.
- The impulse position must be the offset from the collider's origin, not the
  raw global collision point; using the global position directly gives the
  wrong torque.
- The episode gives no numeric value for the base `force` export — tune it per
  project.

---

## 5. Context UI for Interactions (E33)

Source: E33 "Context UI for Interactions" —
https://www.youtube.com/watch?v=tbhqWvSA8rk
Transcript: `~/workspace/try-hards-godot/references/godot-fps-project/transcripts/e33-context-ui-interactions.txt`
Related: Builds on the interaction component from E29/E30 (the component
attached to interactable objects, which fires when the player looks at one);
E34 replaces the global-reference wiring used here with a message bus. See
also `godot-fps-ui-debug` for the wider UI patterns.

### What to build

A small UI element centred below the reticle: an icon (e.g. an "E" key image)
plus a text label (e.g. "Open Door"). It is empty when the player looks at
nothing interactable, and shows the object's own prompt text and icon when the
player looks at one.

### Node structure

In your UI scene (the episode uses the UI scene inside the player controller):

- `ContextComponent` (a Control) — script with `class_name ContextComponent`.
  - Layout mode: Anchors, "Full Rect" so its children centre on screen.
  - Position it with a slight downward offset so it sits below the reticle.
  - Child: `HBoxContainer`
    - Child: `TextureRect` — holds the icon.
    - Child: `Label` — holds the interaction text.

The episode's icon is an "E" key image from Kenney's free input icons; any
key/action icon works.

### Script

The context component script has three exported variables:

- `icon` — reference to the TextureRect child.
- `context` — reference to the Label child.
- `default_icon` — the default interaction icon texture (used when no custom
  icon is set).

Assign the child references in the Inspector after saving the script.

#### Global reference

The episode exposes the component through a global autoload script: add a
`ui_context` variable to your autoload (Project > Project Settings > Autoload
if you don't have one), and in the context component's `_ready()` assign
`self` to it, so any script can reach the component.

### Functions

- `reset()` — clears the label text and icon texture. Runs immediately after
  loading (so the prompt starts empty).
- `update_icon(custom_icon, override: bool)` — if `override` is true, loads the
  custom icon; otherwise loads `default_icon`.
- `update_content(text: String)` — sets the label to the string passed in.

### Wiring it to interactables

The episode builds on the interaction component from E29/E30. In that
component add:

- An exported `context` string, e.g. "Open Door" or "Pick Up Box" — one unique
  prompt per interactable.
- An exported `override` bool, for whether to use a custom icon.
- An exported `custom_icon` texture.

Then, in the interaction component's "in range" function (which fires when the
player looks at the object), call the context component's `update_content()`
and `update_icon()`, passing the context string, custom icon, and override
flag. When the player is no longer in range or looks away, call `reset()`.

### Pitfalls

- The icon/label node references must be assigned in the Inspector after the
  script is saved, or the exports stay empty.
- The prompt is only as good as the per-object context string — set a specific
  string on every interactable; there is no generic fallback text.

---

## 6. Message Bus for Signals (E34)

Source: E34 "Creating a Message Bus For Signals" —
https://www.youtube.com/watch?v=7N5qj8yuD38
Transcript: `~/workspace/try-hards-godot/references/godot-fps-project/transcripts/e34-message-bus-signals.txt`
Related: Replaces the global-reference wiring from E33 (context UI for
interactions); the interaction component it connects is from E29/E30.

### What it is

In E33, two scripts were connected by a global-reference technique: an
autoload holds a variable, one script assigns itself to it, and another script
calls it directly. That works, but the scripts depend on each other.

A message bus is an autoload script that holds global signals. Two scripts can
communicate through it without knowing or caring whether the other exists,
which reduces dependency and makes it easy to connect more scripts to the same
signals later.

### Setup

1. Create a new autoload script called `MessageBus` (Project > Project
   Settings > Autoload) and make sure the global variable is enabled.
2. Declare in it the signals your systems need. For the FPS interaction
   system, the episode uses two signals:
   - One fired when the player looks at an interactable object (focused).
   - One fired when the player looks away (unfocused).

### Wiring the context UI

In the context component from E33, instead of assigning a global reference to
the script, connect the two global signals to the component's update and reset
functions:

- The "focused" signal connects to the update function, which updates both
  the UI text and the icon.
- The "unfocused" signal connects to the reset function.

The episode also simplifies the E33 code here: the separate `update_icon()`
and `update_content()` functions are merged into a single `update()` function
that sets both the text and the icon.

### Wiring the interaction component

In the interaction component (E29/E30), stop accessing the UI context
component through the autoload. Instead, reference the message bus and emit
the focused/unfocused signals with the needed parameters (the context string
and icon details) when the player looks at or away from an interactable.

### Pitfalls

- Give the signal parameters default values, so emitters don't have to pass
  all three every time they emit.
- The episode gives no concrete parameter list or signal names beyond the
  focused/unfocused pair — name them to match your own code (e.g. `focused` /
  `unfocused`).

---

## 7. Using the RayCast3D Node for Interactions (E41)

Source: E41 "Using the Raycast3D Node For Interactions" —
https://www.youtube.com/watch?v=DJdUCjS8dnA
Transcript: `~/workspace/try-hards-godot/references/godot-fps-project/transcripts/e41-raycast3d-interactions.txt`
Related: Refactors the interaction raycast from the interaction component
episode (E29/E30); E42 builds directly on this component to pick up objects.
See also `godot-fps-weapons` — the same node-based raycast pattern as the
shooting raycast (E24).

### The problem

In the interaction component episode, the player raycast that detects
interactable objects worked, but the code lived in the FPS controller script
and wasn't easily accessible to other functionality.

### Setup

1. In the FPS controller scene, find the `Camera3D` node.
2. Add a `RayCast3D` node as a child of the camera, so it inherits the
   camera's transform and always points where the camera looks.
3. Godot's forward is -Z, so set the raycast's `target_position` to -2 m (i.e.
   2 metres forward from the camera). Adjust this value if you want to check
   for collisions closer or further away.

### Script changes

Create a new script on the `RayCast3D` node and move the interaction logic out
of the FPS controller into it:

- The `interact_cast_result` and `current_cast_result` variables.
- The `_input()` / input-event function holding the interact input command.
- The `interact_cast()` and `interact()` functions.

Remove all of these from the FPS controller once moved.

One change to make while moving: in `interact_cast()`, the old code manually
used the physics server to create a ray query. All of that is now done
automatically by the `RayCast3D` node — replace it with
`current_cast_result = get_collider()`.

The focused and unfocused signals are still emitted from this script as
before, so the context UI (E33) and message bus (E34) wiring is unchanged.

### Why bother

The episode is a small refactor, but putting the raycast in its own node and
script makes it easy to reuse for other functionality — picking up objects,
for example, which is exactly what E42 does.

### Pitfalls

- The raycast must be a child of the camera (not the controller root) or it
  won't follow the player's view direction.
- The episode gives the reach as -2 m only; set your own `target_position` to
  match your interaction range.

---

## 8. Picking Up Objects (E42)

Source: E42 "Picking Up Objects" —
https://www.youtube.com/watch?v=3Fq5amwpagU
Transcript: `~/workspace/try-hards-godot/references/godot-fps-project/transcripts/e42-picking-up-objects.txt`
Related: Builds on the interaction raycast component from E41 and the
interaction component from E29/E30; the pickup component must be a child of
the interaction component.

### The idea

Create a pickup component that, when added as a child of the interaction
component, lets the player pick up the parent object — any `RigidBody3D`.
When the player interacts, the interaction component emits a signal the pickup
component reads, and the pickup component then adjusts the object's transform
so the player carries it.

### Wiring the interact signal

- In the interaction component script, add a new signal that fires in
  `on_interact()` and passes along the parent `RigidBody3D` node.
- Add a node called `pickup_component` as a child of the interaction
  component, with a new script. Being a child here is important to how the
  code is structured.

### Enforcing the parent (editor warnings)

Add the `@tool` keyword at the top of the script so it runs in the editor,
then validate placement:

- Override `_get_configuration_warnings()` (the built-in that produces the
  warning icon in the scene tree, e.g. when a node lacks a collision shape).
  It returns a `PackedStringArray`.
- In `_ready()`, set `parent = get_parent()` (the interaction component node)
  and connect the parent's `interacted` signal to `update_state()`.
- In `_get_configuration_warnings()`, if the parent is not an
  `InteractionComponent` class, return the warning string array; otherwise
  return nothing.
- Warnings must be refreshed manually: override `_notification()` and check
  for `NOTIFICATION_ENTER_TREE` (fired when the node is added or moved), then
  reset `parent` and call `update_configuration_warnings()`.

Now, whenever the component is added or moved, the parent is checked and a
warning appears if it's in the wrong place.

### Picking up and dropping

The script holds two things: the `parent` (interaction component) and the
`object` (the `RigidBody3D`). Add:

- An exported `pickup_distance` — how far in front of the player the object
  sits when carried. The episode gives no numeric value.
- A `picked_up` bool.
- A constant `pickup_lerp` for lerping the object's position — the episode
  sets it to 0.3.

In `update_state(interactable)` (the object passed in via the signal):

- Set `object = interactable`, set the `RigidBody3D`'s freeze mode so gravity
  isn't applied while holding it, and set `picked_up = true`.
- Decide how to handle collision: you can turn it off completely, or only for
  specific channels. You don't want the held object colliding with the player
  (strange effects), but you may want it to collide with other objects, and it
  still needs to collide with your raycast.
- In the `else` branch (already holding the object): set `picked_up = false`,
  `object = null`, and reset the collision masks and freeze setting.

### Carrying the object

In `_physics_process()`, when `picked_up` is true, update the object's global
transform each frame: lerp from the object's current global transform toward
the camera's global transform translated forward by `pickup_distance`, using
`pickup_lerp`.

### Pitfalls

- The pickup component must be a child of the interaction component — the
  editor warns if it isn't, but it won't work correctly otherwise.
- Collision while carrying is a real decision, not a default: colliding with
  yourself causes weird effects, but turning collision off entirely also stops
  the object hitting the world and your raycast.
- This is a starting point, not a polished system. An alternative is to parent
  the object to the camera and remove it on drop, but the episode deliberately
  keeps the object in its scene-tree location.

---

## 9. CharacterBody3D → RigidBody3D Physics Interaction (M06)

Source: M06 "Character Body to Rigid Body 3D Physics Interaction" —
https://www.youtube.com/watch?v=Uh9PSOORMmA
Transcript (auto captions only — no human-captioned `.en.srt` exists for this
video):
`~/workspace/research_notes/majikayo-fps-20261208/transcripts/06-Uh9PSOORMmA.en-orig.srt`
Related: E40 (the other series' pushable-physics-doors solution — same
problem, different implementation; see the comparison in 9c). M07 builds the
interaction components that sit on top of this physics layer.

### The problem

A `CharacterBody3D` has no mass and does not take part in the physics
simulation the way a `RigidBody3D` does — it is moved directly in code. So
walking into a `RigidBody3D` does nothing: the rigid body acts like an
immovable wall. If you want the player to push rigid bodies around, you have
to program it in yourself. This episode gives two methods: a no-code
layer/mask trick for light props, and a small mass-aware push function for
everything else.

### 9a. Method 1 — the one-way layer/mask trick (no code)

The rule: two objects only interact when one object's **layer** overlaps the
other object's **mask**.

1. Put the pushable props (the episode's example: weights) on **layer 2**,
   keeping the player on layer 1 / mask 1.
2. The props can no longer collide with the player's mask, so the player
   plows straight through them as if they are not there.
3. But the props' **mask stays on layer 1** (the player's layer), so the
   props can still *see* the player and react to being pushed by them.

Refinements from the episode:

- Set the props' mask to **only** layer 1 (not layer 2) and the props will
  not react to each other, since they are all on layer 2.
- Set the mask to the same layer the other props are on and they can
  interact with each other again.
- An object on **no** collision layers at all, but with the right masks, is
  a ghost: it gets pushed around by everything but affects nothing.

**Limitation (stated explicitly in the episode):** this method ignores mass —
a 10,000 kg block gets pushed around like it weighs nothing. It is only
useful for small props you want to push around easily. For anything heavier,
use the push function in 9b.

### 9b. Method 2 — mass-aware push function (code)

A small function that slots into any `CharacterBody3D` script. It loops
through the collisions from the last `move_and_slide()` and pushes each
`RigidBody3D` it touches.

**Where it is called:** in `_physics_process()`, **after** the movement code
has set the player's velocity and **right before** `move_and_slide()`. This
ordering matters: after `move_and_slide()` runs, a collision with a rigid
body zeroes the player's velocity (the body acts like a wall), and the push
depends on that velocity — so the push must happen while the velocity is
still intact.

**How it works, step by step** (reconstructed from the narration — the exact
code is on screen and in the GitHub repo linked in the video description;
the captions do not contain it verbatim):

1. Iterate over all slide collisions (`get_slide_collision_count()` /
   `get_slide_collision(i)`) and only push colliders that are `RigidBody3D`.
2. **Push direction:** the collision normal, negated. A wall's normal points
   out of the wall, i.e. toward the player, so the negative normal points
   away from the player — the direction the object should be pushed.
3. **Speed in the push direction only:** take the dot product of the
   player's velocity with the (normalised) push direction. A dot product
   with a unit vector projects a vector onto that direction, returning a
   scalar — the player's speed *in the push direction*. Moving sideways or
   away from the object contributes nothing.
4. **Only accelerate up to the player's speed:** compare the player's speed
   in the push direction with the object's existing speed in the same
   direction, and only add the difference — clamped so it never goes
   negative. If the object is already moving away faster than the player,
   add nothing (adding more would be glitchy); a negative value would pull
   the object toward the player, which makes no sense.
5. **Mass ratio:** the player is treated as ~**80 kg** (the episode looked
   up average human mass). The ratio is `80 / object_mass`, so a 160 kg
   object gets a 0.5 multiplier and is harder to push. The ratio is
   **clamped to a maximum of 1** — even if the player is 80× heavier than
   a feather-light object, the object is never pushed faster than the
   player's own velocity.
6. **No vertical push:** the Y component of the push is zeroed, so standing
   on top of an object does not shove it downward.
7. **Magic multiplier:** the computed push is multiplied by **5** — a
   hand-tuned fudge factor, because friction and other simulation factors
   mean the clean maths does not feel right on its own. The episode says
   explicitly to adjust this number to taste.
8. **Apply the impulse at the contact point:** `apply_impulse()` with the
   impulse position as the *offset* from the collider's origin — i.e.
   `collision_position - collider.global_position` — so pushing a corner
   applies torque correctly (same rule as E40).

**Honest limits (stated in the episode):** it is imperfect and sometimes
glitchy — the author shows a demo where it jitters, and notes even big-budget
games struggle here (he shows a clip of walking on a grave-like object and
sliding it, with slight camera jitter while pushing). For precise physics
— kicking a soccer ball, say — program that specific use case by hand
instead of relying on this generic push.

### 9c. Comparison with E40's pushable-physics solution

Both solve the same problem, differently:

| | E40 (other series) | M06 (Majikayo) |
|---|---|---|
| Where the code lives | Separate `physics_component` node on the controller, with `controller` / `force` / `enabled` exports | Inline function in the `CharacterBody3D` script |
| Collisions handled | Only the **last** slide collision | **All** slide collisions, in a loop |
| Speed scaling | Player velocity clamped between **1 and 10** | Player velocity projected onto push direction via dot product, then only the difference up to the player's speed |
| Mass | Not considered — flat `force` export | Player treated as ~80 kg; ratio `80 / object_mass`, clamped to ≤ 1 |
| Vertical push | Not mentioned | Y component explicitly zeroed |
| Tuning constant | `force` export (no value given) | Multiplier **5**, stated in the narration |

Use E40's version if you want a toggleable, self-contained component; use
M06's if you want mass to matter (heavy crates resist, light props fly) and
are willing to tune the multiplier.

### 9d. Two related physics tips from the same episode

- **Standing on a rigid body is glitchy:** when the player stands on a
  `RigidBody3D`, Godot can treat it as a moving platform and apply its
  velocity to the player. Fix it either by setting the `CharacterBody3D`'s
  moving-platform mode to **do nothing**, or by moving the rigid bodies
  onto a different layer so they do not feed velocity to the player.
- **Jolt physics:** if physics misbehaves, install the **Godot Jolt**
  add-on from the AssetLib tab (restart the project and enable it). The
  episode calls it faster, more stable and generally higher quality than
  the default engine, and says it has fixed real bugs for the author —
  bad lag with `test_move()`-style body motion checks, bad lag on
  heightmap shapes, and floor detection failing on an imported terrain
  mesh. One downside stated at the time: it did not work on web export
  (the author expected that to be fixed, and Jolt later became Godot's
  default engine). Note E40 also flags Jolt: physics behaviour may vary
  between engines.

---

## 10. Interactable Entities & Doors Using Component Nodes (M07)

Source: M07 "Interactable Entities & Doors Using Component Nodes In Godot" —
https://www.youtube.com/watch?v=BzvO6tr5PG8
Transcript:
`~/workspace/research_notes/majikayo-fps-20261208/transcripts/07-BzvO6tr5PG8.en.srt`
Related: E29–E30 (the other series' raycast + interaction component — M07
is the component-node alternative to that whole setup); E32/E35 (doors —
M07's door is AnimationPlayer-driven rather than tweened); E31 (highlight —
M07's hover outline is the alternative); E41 (RayCast3D — M07 uses a
ShapeCast3D instead).

### The idea

The same component-node pattern as E30, but built around a **ShapeCast3D**
instead of a code raycast, with a deliberately minimal component: a marker
node that says "this object is interactable" plus one `interacted` signal.
Behaviour is wired in the editor by connecting that signal to any method on
any node — no per-object scripts required.

### 10a. ShapeCast3D instead of RayCast3D

A `ShapeCast3D` sweeps a *shape* (not a thin line) forward from the camera,
so it is far more forgiving on small interactables — a raycast's laser-thin
beam can miss a tiny button by a millimetre, while a sphere cast still
catches it.

Setup (child of the `Camera3D`, so it always points where the player looks):

- **Shape:** a sphere, radius **0.25** (stated in the narration).
- **Target position:** straight ahead — the episode sets it pointing
  directly forward. **The exact target-position value is only shown on
  screen; the captions do not state it.** Set it to your interaction range
  (compare E41's −2 m on the RayCast3D).
- **Collision mask:** left on **layer 1** (walls and level geometry), so the
  cast is blocked by walls — the player cannot press a button or pick up an
  item through a wall.
- **Collide with areas:** consider enabling it if some interactables are
  `Area3D`s rather than physical bodies.
- **Max results: 2.** The cast stops after two hits, because the first hit
  is likely to be the player themself. The episode notes the
  `exclude_parent` option does **not** work when the ShapeCast is nested
  several nodes deep under the `CharacterBody3D` (it is a child of the
  camera, not a direct descendant of the body), so the player hit is
  filtered in code instead (see 10c).
- Rename the node (e.g. `InteractShapeCast3D`) and use **Access as Unique
  Name** so the script can reach it by `%Name`.

Side note from the episode: a ShapeCast with target position `(0, 0, 0)`
and a large sphere is also useful as a proximity check around the
character — it just tests whatever the sphere overlaps.

**Cross-reference:** E29/E41 use a code raycast / `RayCast3D` with a 2 m
range; M07's ShapeCast is the forgiving alternative. Same detection role,
different node — pick the raycast for pixel-precise aiming, the shape cast
for small or hard-to-hit interactables.

### 10b. The InteractableComponent — marker node + one signal

Create `interactable_component.gd`, `extends Node`, with
`class_name InteractableComponent`. The episode's rationale: Godot allows
only **one script per node**, while Unity lets you stack many scripts on
one object — child component nodes are Godot's way of replicating that,
each one adding a trait/behaviour to its parent.

The whole component is, at first, just:

```gdscript
extends Node
class_name InteractableComponent

signal interacted

func interact() -> void:
    interacted.emit()
```

To make an object interactable: add an `InteractableComponent` child to it.
That is the entire setup — the component is a marker the player code can
detect (10c), and a signal other nodes can connect to (10e).

**Cross-reference with E30:** E30's `InteractionComponent` is the richer
version — it adds `focused` / `unfocused` / `interacted` *user signals to
the parent* and the controller tracks focus changes. M07's component is
deliberately bare-bones: one signal, no focus tracking, no signals added
to the parent. Hover feedback is handled separately (10d) instead of
through focus signals. If you already have E30's component, you do not
need M07's — and vice versa; do not run both on the same object.

### 10c. Finding the interactable: `get_interactable_component_at_shape_cast()`

In the FPS controller script, a function iterates the ShapeCast's
collisions and returns the first `InteractableComponent` it finds:

1. For each collision, skip it if the collider **is the player**
   (`collider != self` — `self` here is the `CharacterBody3D`, since the
   script is on the body; the episode calls this `$` shorthand "money dot").
2. On the remaining collider, call
   `get_node_or_null("InteractableComponent")` and check the result is
   both an `InteractableComponent` and not null. (The check only works if
   the component child is literally named `InteractableComponent` — a
   renamed child will not be found.)
3. Return the first component found; if neither of the two max-results
   hits has one, return null.

Every frame in `_process()`, the controller calls this function; if it
returns a component **and** the player pressed interact, it calls
`interact()` on that component.

Input setup: add an `interact` action in Project Settings → Input Map,
bound to **E** (and, in the episode, also to the **X button on a gamepad**).

### 10d. Hover tracking — who is looking at what (multiplayer-ready)

Unlike E30/E31, M07 does not emit focus signals. Instead the component
tracks hovering characters in a dictionary, so it also works in
multiplayer and for spectators:

- `characters_hovering: Dictionary` — keyed by character, value is the
  frame number they were last seen hovering.
- `hover_cursor(character)` — called by the player **every frame** it is
  looking at the interactable (from the same `_process()` check as 10c).
  It sets `characters_hovering[character] = Engine.get_process_frames()`.
- `get_character_hovered_by_current_camera()` — loops the hovering
  characters and returns the one whose node tree contains the currently
  active camera: get the viewport (`get_viewport()`), get its active
  camera (`get_camera_3d()`), then use `find_children()` recursively
  searching that character's children for a `Camera3D`. The reasoning:
  in multiplayer every player has a camera, but only the local player's
  camera is active/rendering — so the character that owns the active
  camera is the local player. The same function also covers spectating:
  if a player is spectating someone else, that someone's camera is the
  active one, and the hover effect should still show.
- Every `_process()` frame, entries whose last-hovered frame is more than
  **1 frame** old are erased from the dictionary — so a character stops
  counting as hovering the moment they look away.

**Gap:** the exact code for these functions is only shown on screen; the
captions describe the logic but not the verbatim GDScript. The function
names above (`hover_cursor`,
`get_character_hovered_by_current_camera`, `characters_hovering`) are
stated in the narration.

### 10e. Hover outline — a visible cue without materials

The demo effect: a black outline ring around the button while hovered.

1. Add a `CSGCylinder3D` sized to surround the button, named e.g.
   `InteractOutline`.
2. Give it a black material with **shading set to Unshaded** and **cull
   mode set to Front** — culling the front faces so you only see the
   inside faces gives a flat, cel-shaded outline look.
3. Toggle its visibility from a one-line script on the button's
   `StaticBody3D` (the episode makes it a **built-in script** — saved
   inside the scene, not as a file — and admits this is usually bad
   practice, but acceptable for one line):

```gdscript
# visible = true when the local player's camera is hovering this object
$InteractOutline.visible = !!$InteractableComponent.get_character_hovered_by_current_camera()
```

The `!!` is a double-negation bool coercion (a JavaScript habit of the
author's): `!x` negates any value — a non-null object is truthy, so `!`
makes it `false` — and a second `!` flips it back to `true`. It is
equivalent to `!= null`, just shorter.

**Cross-reference with E31:** E31 highlights by swapping a
`material_overlay` on the object's mesh; M07 instead shows/hides a
separate outline mesh driven by the hover dictionary. E31's approach
recolours the object itself; M07's adds a visible ring around it. Use
whichever reads better for your art style — both are driven by "player
is looking at this".

### 10f. Collision shapes from meshes (used for the button and the door)

The episode's button is a Blender `.glb` with a push animation. To give
an imported model a collision shape:

1. Right-click the imported scene in the tree → **Make Local**, which
   separates the model's components into editable nodes.
2. Select the mesh you want the shape from (the episode uses the grey
   base cylinder of the button).
3. In the **Mesh** tab at the top of the editor, pick **Create Simplified
   Convex Collision Sibling** (fourth option down) — this generates a
   `CollisionShape3D` shaped to the mesh.
4. Drag that collision shape onto the `StaticBody3D` (or
   `AnimatableBody3D`) that owns the model.

The same trick is used for the door's collision shape (10g).

### 10g. Door — AnimationPlayer + setter-driven toggle

The same `InteractableComponent` drives a door, showing how flexible the
pattern is. This door is **animation-driven**, not tweened like E32/E35:

**Node setup:**

- The door is an `AnimatableBody3D` (inherits from `StaticBody3D`, but
  properly pushes things as it moves/animates — same reason E32 uses it).
- Add a `MeshInstance3D` box for the door shape.
- **Hinge pivot:** position the `AnimatableBody3D` so its origin sits at
  the **corner of the door frame**, with the mesh offset from the origin —
  rotating the body then pivots it around that corner like a real hinge.
  (Same origin rule as E35, done by placement rather than by script.)
- Collision shape via the Mesh-tab trick from 10f.
- Add an `AnimationPlayer` child.

**The animation:**

- Create an animation called `open` on the `AnimationPlayer`.
- With the animation selected, click the key icon next to a property in
  the Inspector to keyframe it. Keyframe the door's rotation at 0 s
  (closed), scrub to **1 second**, rotate the door open, and keyframe
  again. Scrubbing interpolates between the two — a 1-second open
  swing (duration stated in the narration).

**The door script** (built-in script on the `AnimatableBody3D`):

- `@export var open: bool = false`, with a **setter**: in GDScript a
  setter replaces the default assignment, so the setter must manually
  store the new value and then call `update_door()`. Any change to
  `open` — from anywhere — runs through the setter, so nothing can
  change the state without the animation updating.
- `update_door()`: if `open` is true, play the `open` animation
  (`animation_player.play("open")`); otherwise play it backwards
  (`play_backwards("open")`), which closes the door. If the
  `AnimationPlayer` is not currently active, set `active = true` first.
- `toggle_open()`: flips the value (`open = !open`) — a one-function
  target for signal connections. (The episode also shows a joke getter
  that returns a random integer and deletes it — getters are for
  computed/proxy values, not demonstrated here.)

**Wiring (editor only, no code):**

- Add an `InteractableComponent` child to the door's `AnimatableBody3D`.
- In the Node → Signals tab, connect the component's `interacted` signal
  to the door body's `toggle_open()` method. (Uncheck "Compatible Methods
  Only" / "Script Methods Only" in the connect dialog to see *any*
  method on the selected node — the episode uses this to connect to
  `AnimationPlayer.play()` directly for the button, passing the animation
  name `"button press"` as an argument via the **Advanced** checkbox in
  the connect dialog.)
- The same signal can be connected to multiple receivers: the episode
  also connects the **button's** `interacted` signal to the door's
  `toggle_open()`, so pressing the button opens the door *and* pressing
  E on the door itself toggles it — two signals feeding one method.
- Because the ShapeCast's mask is layer 1 (10a), the button cannot be
  pressed through the wall: from behind the wall the cast hits the wall
  first and never reaches the button.

**Cross-reference with E32/E35:** E32/E35 doors are tweened in code
(`direction * door_size`, rotation tweens, smart swing, spam-proofing).
M07's door is an `AnimationPlayer` clip driven by a bool setter — easier
to author complex motion (multi-keyframe swings, easing baked into the
clip), but with none of E32–E37's smart-door, auto-close or spam-proof
logic. Pick the tweened component for a reusable door system; pick the
AnimationPlayer door for a one-off door with a hand-authored swing, or
for any interactable whose feedback is an animation (the button press
uses the exact same signal → `play()` wiring).

> **⚠ Editor quirk noted in the episode:** twice while recording, adding
> the `InteractableComponent` as a child of the `AnimatableBody3D`
> instead landed it as a child of the *parent above* it. After adding a
> component, check in the scene tree that it actually landed on the
> intended node.
