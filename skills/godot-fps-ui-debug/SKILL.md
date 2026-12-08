---
name: godot-fps-ui-debug
description: >
  Godot 4 FPS UI and debugging: build a code-drawn dynamic crosshair (E03)
  and animate it so its arms spread with player velocity (E04), then build a
  tilde-toggled in-game debug panel showing FPS and custom properties (E05)
  and make it writable from any script through a Global autoload singleton
  (E06). Also covers a Half-Life 2 style HUD from Majikayo Games (M18):
  health/ammo bars on the crosshair driven by a fill shader, numeric
  health/ammo boxes, and a Source-style weapon switcher with slots.
  Covers Line2D reticles, reticle lerping, PanelContainer theming,
  input toggling, and the add_property bridge pattern. Based on The Godot
  FPS Project, episodes E03–E06, plus Majikayo Games FPS Series M18.
---

# FPS UI & Debug — Dynamic Crosshair and Debug Panel

Source series: The Godot FPS Project, episodes E03–E06 (see each section for its
episode link and transcript path). All four sections build on the E01 base
controller (`godot-fps-e01-base`) and live inside the player controller scene's
UI.

Merged 2026-12-08 from Majikayo Games, "Godot FPS Tutorial" playlist
(https://youtube.com/playlist?list=PLbuK0gG93AsHID1DDD1nt4YHcdOmJvWW1):
the M18 HUD section below. The weapon-switcher part of M18 depends on the
Majikayo weapon manager / weapon resources (M11), not the E01 base — the
section flags where it assumes those.

Related category skills:
- **godot-fps-weapons** — the crosshair pairs with shooting/recoil; the
  crosshair spread in E04 is the visual cue for reduced accuracy while
  moving, and the shooting/accuracy side is covered there.
- **godot-fps-controller** — the crosshair spread in E04 reads the player's
  movement velocity from the controller, and the E06 demo shows speed
  changing as the player walks versus crouches.
- **godot-fps-interaction** — the context prompt UI sits below the reticle,
  in the same UserInterface tree as the crosshair and debug panel.

---

## E03 — Create a Dynamic Crosshair

Source: The Godot FPS Project, Episode E03 "Create A Dynamic Crosshair" —
https://www.youtube.com/watch?v=B-PvZgVdU4o
Transcript: ~/workspace/try-hards-godot/references/godot-fps-project/transcripts/e03-dynamic-crosshair.txt
Related: godot-fps-e04-animated-crosshair (animates this crosshair with player
speed); godot-fps-e01-base (controller this lives in)

### Why not an image

A static crosshair image is easy but hard to manipulate or make react to
gameplay. Four Line2D arms plus a drawn dot let you adjust shape, size,
colour, and position from script at runtime.

### Node setup (inside the player controller scene)

```
UserInterface (Control)
└── Reticle (CenterContainer)   ← holds the reticle script
    ├── Top (Line2D)
    ├── Right (Line2D)
    ├── Bottom (Line2D)
    └── Left (Line2D)
```

- **UserInterface** (Control): anchors preset **Full Rect** so it stretches to
  the full screen and resizes with it. Set **Mouse Filter to Pass** — the
  default Stop would swallow mouse input and break camera movement.
- **Reticle** (CenterContainer): layout mode **Anchors**, anchors preset
  **Center**, so it and its children stay centred on screen. The episode notes
  this UI will eventually move into its own scene, but for now it lives in
  the controller.

### Centre dot (reticle script)

Attach a script named `reticle` to the Reticle node with two `@export`
variables: `radius` (default **1**) and `color` (default **white**). Override
`_draw()` and call `draw_circle(Vector2.ZERO, radius, color)` — position
(0, 0) is the absolute centre. In `_ready`, call `queue_redraw()` so the draw
commands run.

### Four Line2D arms

Add one Line2D child per direction (top, right, bottom, left). Each needs two
points in its Points array and a line **width of 2 px**.

> **FLAG — values not in the transcript:** the episode states the point
> coordinates on screen but the transcript does not record their numeric
> values. Set the top arm's points first, then mirror them for the other
> three arms, and adjust length/size to taste for your game. Do not invent
> the episode's values — they were never captured.

Run the scene: you should see a small dot with four lines centred on screen.

### Pitfalls

- Mouse look stops working after adding the UI: the UserInterface Control's
  mouse filter is still Stop — set it to Pass.
- Crosshair drifts off-centre on resize: the UserInterface node is not Full
  Rect, or the Reticle node is not anchored to Center.

---

## E04 — Animated Dynamic Crosshair

Source: The Godot FPS Project, Episode E04 "Animated Dynamic Crosshair" —
https://www.youtube.com/watch?v=xI_i2K9kAOw
Transcript: ~/workspace/try-hards-godot/references/godot-fps-project/transcripts/e04-animated-crosshair.txt
Related: godot-fps-e03-dynamic-crosshair (the crosshair this animates);
godot-fps-e01-base (player controller it reads speed from)

### Setup

Requires the E03 crosshair: a Reticle (CenterContainer) with a `reticle`
script and four Line2D children (top, right, bottom, left), inside the player
controller scene.

### Reticle script additions

Add three `@export` variables to the reticle script:

- `reticle_lines` — an Array of Line2D (type-hinted so only Line2D nodes go
  in). Assign the four line nodes in the Inspector **in order: top, right,
  bottom, left** (index 0 = top).
- `player_controller` — a reference to the player controller node, so the
  script can read the player's velocity. Select the parent controller node in
  the Inspector.
- `reticle_speed` — how quickly the lines move when the player speeds up or
  slows down (the lerp alpha).
- `reticle_distance` — how far the lines spread outward.

The episode gives no numeric values for `reticle_speed` or
`reticle_distance` — tune both by feel.

### Per-frame update

Add an `adjust_reticle_lines()` function and call it from `_process` every
frame:

1. Get the player's current velocity from `player_controller.velocity`.
2. Compute movement speed as the distance between `Vector3.ZERO` and the
   velocity (i.e. `velocity.length()`).
3. For each of the four lines, lerp its current position toward a target
   position offset outward by `reticle_distance * speed`, using
   `reticle_speed` as the alpha. The top line (index 0) moves in −Y by that
   amount; each other line moves outward in its own direction.

Because the offset scales with speed, the crosshair spreads while moving and
closes back up when the player stops — the intended visual cue for reduced
accuracy while moving (the shooting/accuracy side of this is a later
episode; see `godot-fps-weapons`).

### Pitfalls

- Lines move in the wrong directions: the Line2D nodes are not assigned in
  the reticle_lines array in top, right, bottom, left order.
- Crosshair never reacts: `player_controller` is unassigned in the Inspector,
  or `adjust_reticle_lines()` was never added to `_process`.

---

## E05 — Debug Info Panel

Source: The Godot FPS Project, Episode E05 "Debug Info Panel" —
https://www.youtube.com/watch?v=aRiwRgJC1K4
Transcript: ~/workspace/try-hards-godot/references/godot-fps-project/transcripts/e05-debug-panel.txt
Related: godot-fps-e06-singleton-debug-panel (makes this panel writable from
any script via a Global autoload); godot-fps-e01-base (UI parent this lives
under)

### Node setup (child of the UserInterface node)

```
DebugPanel (PanelContainer)
└── MarginContainer
    └── VBoxContainer (PropertyContainer)   ← labels are added here
```

- **DebugPanel** (PanelContainer): minimum width **200 px**, positioned with a
  **10 px** offset from the top and left of the screen (top-left corner). It
  holds both the theme and the debug script.
- **MarginContainer**: creates padding inside the panel; no setting changes
  needed.
- **VBoxContainer**: lays out child Labels in a vertical column; this is
  where debug text lines go.

### Theme

UI elements use a Theme resource. On the DebugPanel node, create a new Theme
and save it as a resource (episode uses a `ui/themes` folder). With the Theme
tab open at the bottom of the editor:

- Use the eyedropper to select the MarginContainer, go to its **Constants**
  tab, and add the margin properties — episode sets all margins to **10 px**.
- Add a PanelContainer type, go to its **StyleBox** tab, create a new
  StyleBoxFlat (also saved as a resource), and give it a slightly transparent
  background colour, a border, and rounded corners. The episode does not
  state the exact colour/border/corner values — pick your own.

### Debug script

Attach a script named `debug` to the DebugPanel node.

1. Add an Input Map action `debug` (episode uses the **tilde/backtick** key).
2. In `_ready`, set the panel `visible = false`.
3. In `_input`, when the debug action is pressed, flip `visible` — the panel
   toggles on/off.
4. Add a reference to the VBoxContainer (`property_container`). Tip from the
   episode: right-click the node and enable **Unique Name**, then reference it
   with a `%` prefix in script.

Add a function `add_debug_property(title, value)` that creates a new Label
node, adds it as a child of the property container, names it after the title,
and sets its text to `title + value`.

### FPS display

In `_process`, compute FPS as `1 / delta` (time between frames), formatted to
two decimal places. Then update the property's text to its name plus the FPS
value. Notes from the episode:

- `Engine.get_frames_per_second()` is an alternative, but it only updates
  once per second.
- With VSync on in Project Settings, FPS is capped at the monitor's refresh
  rate.

Add the FPS property by calling `add_debug_property("FPS", frames_per_second)`
— in this episode's version the label is created once and its text updated
each frame.

### Performance

Do not update debug properties while the panel is hidden — wrap the update
code in `if visible:` so the work is skipped when nobody can see it.

### Pitfalls

- Panel visible at startup: `visible = false` was not set in `_ready`.
- FPS stuck at the monitor refresh rate: VSync is on — that is expected, not
  a bug.

---

## E06 — Singleton Debug Panel

Source: The Godot FPS Project, Episode E06 "Singleton Debug Panel" —
https://www.youtube.com/watch?v=P-Owt8ifC-s
Transcript: ~/workspace/try-hards-godot/references/godot-fps-project/transcripts/e06-singleton-debug-panel.txt
Related: godot-fps-e05-debug-panel (the panel this makes globally accessible)

### The problem

The E05 panel can only show properties its own script knows about. Hard-coding
every property into the debug script gets messy fast and is not modular. The
fix is an **autoload (singleton)**: a script that loads first, is always
loaded, and can hold global variables — used here as a bridge so any script
can reach the debug panel.

### Global autoload

1. Create a script `global.gd` in your scripts folder.
2. Go to Project → Project Settings → Autoload, add a node named **Global**,
   and point it at the script. Make sure the **Enable Global Variables**
   checkbox is checked.
3. Add one variable to the script: a reference to hold the debug panel node
   (e.g. `var debug`).

### Connecting the panel

In the debug script's `_ready`, add `Global.debug = self`. Because the Global
script loads before all other nodes, any script can now reach the panel as
`Global.debug`.

### Reworked add_property function

Replace the E05 `add_debug_property` with a more modular
`add_property(title, value, order)` that both creates and updates labels, so
it can be called every frame from `_process` functions elsewhere:

1. Use `find_child(title)` on the property container to check whether a Label
   with that title already exists.
2. If it does **not** exist: create a new Label, add it as a child of the
   property container, set its `name` to the title, and set its text to
   `title + value`.
3. If it **does** exist: skip creation and just update its text — but only if
   the panel is visible; there is no need to update labels nobody can see.
4. Use the `order` parameter with `move_child` to place the label at the
   requested position within the container, so properties stay in a chosen
   order.

The old E05 lines that manually created the FPS label are deleted/deprecated
in favour of this function.

### Usage from any script

One line from anywhere, e.g. in the player controller's `_process`:

```gdscript
Global.debug.add_property("Speed", speed, 1)
```

The first call creates the label; every frame after that updates it. The
episode's demo shows speed changing as the player walks versus crouches.

### Pitfalls

- `Global.debug` is null when used: the debug script's `_ready` line
  `Global.debug = self` is missing, or the autoload was added without the
  global-variables checkbox.
- Duplicate labels piling up: the function must check `find_child(title)`
  before creating a new Label.

---

## M18 — Half-Life 2 Style HUD: Health, Ammo & Weapon Switcher

Source: Majikayo Games, FPS Series #18 "Godot Half-Life 2 Style HUD
Tutorial | Health, Ammo, & Weapon Switcher with Slots" —
https://www.youtube.com/watch?v=Wdu6VMTwTfo
Transcript: ~/workspace/research_notes/majikayo-fps-20261208/transcripts/18-Wdu6VMTwTfo.en.srt
(auto captions; values shown only on screen are flagged below, not invented)
Related: godot-fps-weapons (the weapon manager and weapon resources this
HUD reads from — M11 in the same playlist); godot-animation-tree (M19
extends this HUD's weapon switching with hold animations)

The episode builds three things in one HUD scene: a crosshair with
health/ammo bars that drain, numeric health/ammo boxes bottom-left and
bottom-right, and a Source-style weapon switcher at the top. It is the
author's longest video in the series and he fiddles a lot of layout values
live on screen — where a value is not spoken in the captions, this section
says so rather than guessing it.

### HUD scene setup

- Create a Control named **PlayerHUD** as a child of the CharacterBody3D,
  anchors preset **Full Rect**, and save it as its own scene
  (`player_hud.tscn`, episode keeps it under the weapon manager's HUD
  folder) so it stays modular and reusable.
- Set the root Control's **Mouse Filter to Ignore** — otherwise the
  full-screen Control swallows click events and the controller can no
  longer click-to-capture the mouse. The author notes Pass would probably
  also work (it only captures input over actual controls), but uses Ignore
  because the HUD never needs mouse input — keyboard and scroll wheel only.
- Attach `player_hud.gd` with two `@export` variables: `player`
  (CharacterBody3D) and `weapon_manager` (his WeaponManager type). Assign
  both in the Inspector.
- Edit the HUD scene itself, not the instance inside the character scene,
  when changing layout — instance edits do not propagate back to the scene.

### Crosshair with health/ammo bars (fill shader)

Inside PlayerHUD, add a **CenterContainer** (Full Rect) holding five
**TextureRects** — SVG pieces from the episode's weapons asset pack (linked
in the video description), all authored with the same centre so they stack
exactly:

- centre dot, outline pieces, a **health bar** on the left, an **ammo bar**
  on the right.

The bars drain with a shared canvas-item fragment shader
(`crosshair.gdshader` in the episode):

```glsl
shader_type canvas_item;
uniform float fill_percent : hint_range(0.0, 1.0) = 1.0;

void fragment() {
    COLOR.a *= step(1.0 - fill_percent, UV.y);
}
```

How it works: `step(edge, x)` returns 1 when `x >= edge`, else 0, so
multiplying the pixel alpha by it keeps only the pixels below the
fill line. UV.y is 0 at the top and 1 at the bottom, so `1.0 -
fill_percent` makes the bar drain from the top as the value drops.
`hint_range(0.0, 1.0)` just clamps the slider in the Shader Parameters
inspector to 0–1.

- The author multiplies the UV coordinate slightly before the step so the
  fill lines up with the bar graphic (the texture has white space at the
  edges, so at ~90% the bar barely moved and at ~6% it already looked
  empty). **The exact multiplier is only on screen — not stated in the
  captions — so tune it by eye.**
- Apply the ShaderMaterial to the health bar, copy it to the ammo bar, then
  **Make Unique** on the copy — otherwise both bars share one material and
  always show the same fill.
- Mark both bars **Access as Unique Name** so the HUD script can reach them
  as `%HealthBar` / `%AmmoBar` (episode's naming: health bar / ammo bar).

### Health and ammo plumbing

The controller needs health first — the episode adds it here:

```gdscript
@export var health := 100
@export var max_health := 100   # exact default not stated in captions

func take_damage(damage: float) -> void:
    health -= damage
```

`take_damage` is the contract every damaging weapon calls on its victim.
No death handling is implemented in this episode — health can go below
zero and nothing happens yet.

In the HUD script's `_process`, every frame:

- Health bar: `health_bar.material.set_shader_parameter("fill_percent",
  player.health / player.max_health)`.
- Ammo bar: compute `ammo_percent` from the weapon manager's current
  weapon — `current_ammo / magazine_capacity` when `magazine_capacity >
  0`; if it is 0 or less (melee / no magazine), show a **full** bar. Then
  set the ammo bar's `fill_percent` the same way.

### Debug labels (FPS + speed, top-right)

A separate Control (Full Rect, **Mouse Filter Ignore** again — the author
caught this one swallowing clicks too) holds two Labels anchored
**top-right** so they stay put on resize. Each gets a tiny built-in script
rather than living in the main HUD script:

- FPS: `self.text = "FPS " + str(Engine.get_frames_per_second())`.
- Speed: `self.text = "Speed " + str(player.velocity.length()).left(5)`
  — `left(5)` caps the string at five characters. The episode's label says
  "mph" but the value is actually **metres per second**, not miles per
  hour.

### Numeric health/ammo boxes (bottom-left / bottom-right)

```
MarginContainer (bottom-wide, margins 15 px all sides)
└── HBoxContainer
    ├── Panel (HealthBox, 200 px wide)
    ├── Control (expands horizontally — the spacer)
    └── Panel (AmmoBox, 200 px wide)
```

- MarginContainer: layout mode Anchors, preset **Bottom Wide**; the
  episode starts with 10 px margins and settles on **15 px**.
- The two Panels are set to **200 px** wide manually; the middle Control
  expands horizontally to push them apart.
- Panel look: add a **StyleBoxFlat** theme override — solid black with
  alpha `0x2C` (colour `0000002C`, ~17% opaque), corner radius **10** on
  all corners. Reuse the same StyleBox on both panels (and later on the
  weapon-switcher boxes) for a consistent look.
- Labels: a light-blue font colour (the episode reads a hex code starting
  "cdff…" on screen — **the full code is not legible in the captions, so
  pick your own blue**), label font size **54**, number font sizes **36**,
  outlines removed from the numbers, horizontal alignment **Center**,
  vertical alignment **Bottom**. The episode copies one LabelSettings
  resource across labels and uses **Paste as Make Unique** where sizes
  differ, so they stop being linked.
- Unique names for code access: `HealthLabel`, `ClipLabel`,
  `ReserveAmmoLabel`, `HealthBox`, `AmmoBox`.

Update logic in the HUD script's `_process`:

- Health label: `str(player.health)`.
- Ammo box: **hidden** if there is no current weapon, or if the current
  weapon has infinite ammo.
- Clip label: `str(weapon_manager.current_ammo)`; reserve label:
  `str(reserve_ammo)`, or the **∞ symbol** (copy-paste it into the editor —
  the author notes Alt-code 236 does not work for him) when reserve ammo
  is infinite.
- Reserve label is only shown when the weapon actually uses reserve ammo
  (some weapons have it disabled).

### Weapon resources and manager (prerequisites for the switcher)

The switcher assumes the Majikayo weapon system (M11), not the E01 base.
Add to the weapon resource:

- `@export var name: String` and `@export var icon: Texture2D` — what the
  switcher displays.
- `@export var slot: int` — the Source-style slot (max **6** slots in the
  episode; his mapping is Deagle = 2, knife = 3, from Counter-Strike
  muscle memory).
- `@export var slot_priority: int` — ordering **within** a slot; a weapon
  always sits in the same position so the player can learn e.g. "tap 4
  twice for grenade".

And on the WeaponManager, an **equipped weapons array** (Array of weapon
resources) holding every weapon the player carries (his: Deagle, grenade,
knife, P90, RPG).

### Weapon select layout (one box per weapon)

Save a template scene `weapon_select_layout.tscn` in the HUD folder:

```
MarginContainer (WeaponSelectLayout)
├── Panel (SizedBackgroundPanel)
├── Label (slot number)
└── MarginContainer
    └── VBoxContainer
        └── MarginContainer (IconMargin)
            └── TextureRect (weapon icon)
```

- Reuse the health/ammo StyleBoxFlat on SizedBackgroundPanel for the same
  faded look. Icon TextureRect: **Expand Mode / stretch fit height
  proportional, keep aspect ratio** (episode's words: fit-height
  proportional) so the icon is not stretched.
- Stated layout values: icon margin **4 px** all sides, icon side margins
  **14 px**, icon custom minimum size **133** (units as shown on screen),
  top margin **40** above the weapon name. Other sizes — the panel minimum
  size, the collapsed sizes — were fiddled live and **are not stated in
  the captions**; tune by eye.
- Attach a small script with six `@export` variables (weapon name, slot
  number, icon texture, show-icon flag, expanded flag, show-slot flag —
  **exact variable names are only on screen**) and an
  `update_visibility()` function:
  - icon visible only if show-icon is true; weapon name visible only if
    expanded (i.e. this weapon is hovered); slot number visible only if
    show-slot is true.
  - when not expanded, shrink the SizedBackgroundPanel minimum size and
    the icon margin so the box collapses to a compact strip.

### Weapon switch menu (the Source-style part)

In PlayerHUD add an **HBoxContainer** named `WeaponSwitchMenu`, layout
mode Anchors, preset **Top Wide**, height **130**, children alignment
**Center**. Its direct children are **VBoxContainers named "1" through
"6"** — one column per slot, duplicated with Ctrl+D (Godot auto-increments
the names). Add as many slot columns as your weapons need.

Timing (stated in the episode): the menu stays open for **2 seconds**
after activation, then fades out over a **250 ms** grace period. The HUD
computes visibility every frame in `_process` as:

```
visibility = 1.0 - clampf(
    (Time.get_ticks_msec() - (last_activated_menu + stay_duration))
    / fade_duration, 0.0, 1.0)
```

i.e. fully visible until the stay duration elapses, then linearly to 0
over the fade duration. Exact variable names for the durations are only
on screen.

Key HUD-script functions:

- `get_all_weapons_ordered()`: duplicates the equipped array with
  `slice(0)` (so sorting never mutates the original), then `sort_custom`
  with a lambda — sort by **slot ascending** first, then by
  **slot_priority** difference; if those tie too, compare the resources'
  `get_instance_id()` so the order is deterministic even when priorities
  were never set.
- `get_weapons_in_slot(slot)`: the ordered list filtered to one slot
  (stays ordered because filtering happens after sorting).
- `cycle_weapons(amount)`: if menu visibility is 0, reset the hovered
  weapon to the current weapon; if there is no hovered weapon and weapons
  exist, hover the first; then `new_index = (index + amount) %
  all_weapons.size()` — modulus wraps around — and hover that weapon.
- `show_weapon_switch_menu()`: sets `last_activated_menu` to
  `Time.get_ticks_msec()` (which re-opens the menu via the visibility
  formula). `hide_weapon_switch_menu()`: sets the timestamp so visibility
  computes to 0 immediately (exact assignment only on screen).
- `update_weapon_switch_menu()`: on first run, instantiates up to
  **max_weapons_per_slot = 10** WeaponSelectLayout instances into each
  slot column; then loops every column and every box (slots numbered from
  1): a box is visible if it is the **first box in its column** (the
  column header always shows) or if its slot is the hovered weapon's slot
  and its index is within the weapons-in-slot count — other slots stay
  collapsed, Source-style. The slot number shows only on the first box of
  a non-empty column. Boxes belonging to the hovered weapon get
  `expanded = true` and `show_weapon_icon = true` with the hovered
  weapon's name/icon; all others get both false. Call
  `update_visibility()` on every box after setting its variables.
  The WeaponSelectLayout packed scene is held as an `@export` on the HUD
  script and assigned in the Inspector.
- `_unhandled_input`: **scroll wheel** cycles weapons forward/back
  (`cycle_weapons(±1)`); **number keys** select a slot — `keycode -
  KEY_0` gives 1–9, matched to the slot, then cycles within that slot;
  **shoot** while the menu is open confirms the hovered weapon and hides
  the menu. The episode pastes this function in with minimal explanation —
  pause and read it in the editor rather than trusting this summary.
- `_process` also assigns the menu's transparency from the visibility
  function every frame.

WeaponManager side:

- Shooting must be blocked while the menu is open, because the shoot
  event is consumed to confirm a selection — the episode uses an
  `allow_shoot` gate on the weapon manager for this.
- `current_weapon` uses a **setter**: when the new value differs from the
  current one, set the old weapon's `is_equipped = false`, assign the new
  weapon, and call `update_weapon_model()` (which clears any prior view
  and world models). Guard the call with `is_inside_tree()` — `@export`
  setters fire before `_ready`, before the manager is in the tree, and
  would otherwise error; the model update is also called from `_ready`,
  so the early call is safely skipped.

### Pitfalls

- Clicks stop working after adding the HUD: the root Control (or the
  debug-labels Control) still has Mouse Filter Stop — set both to Ignore.
- Health and ammo bars always show the same fill: the ShaderMaterial was
  copied but not made unique — use Make Unique on the second one.
- Weapon order changes between runs: priorities were left equal and there
  is no tie-break — the `get_instance_id()` fallback in the sort lambda
  exists for exactly this.
- `update_weapon_model` errors on scene load: the `current_weapon`
  setter ran before the manager entered the tree — the
  `is_inside_tree()` guard is required, not optional.
- Menu never appears / never fades: `last_activated_menu` is never set
  (show function not called) or the visibility formula is not applied to
  the menu's transparency in `_process`.
- Do not reuse this switcher verbatim against the E01-base weapon setup:
  it reads `equipped_weapons`, `current_ammo`, `magazine_capacity`,
  `reserve_ammo`, `slot`, `slot_priority`, `is_equipped` and
  `allow_shoot` — all Majikayo weapon-manager concepts from M11.
