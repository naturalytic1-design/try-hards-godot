---
name: blender-fps-arms-weapons
description: >
  The full Blender workflow for animating FPS arms + weapons: link the arms
  rig into each weapon file (File > Link + Library Override) so one rig
  change propagates to every weapon and each export carries only that
  weapon's animations; Child Of the weapon's main bone to a hand bone so the
  gun follows the hand, key the constraint influence per action, and pose in
  the right order (gun into hand, grip, key poses → timing → in-betweens,
  gun details last); name paired actions strictly ("<weapon> <file-user>
  <action>" / "<file-user> <weapon> <action>", e.g. "pistol arms attack" /
  "arms pistol attack") so the exporter pairs them correctly; and export
  with the Tsitski Export add-on, which auto-bakes the Child Of constraint
  with the correctly paired actions and resets afterwards, so an idle clip
  never bakes attack motion. Use when setting up, animating, or exporting
  FPS viewmodel animations in Blender.
---

# FPS Arms + Weapons in Blender: Linked Rig, Child Of Follow, Paired Naming, Tsitski Export

Source for all four sections: tsitski, "How To Animate FPS Arms And Weapons FAST"
(https://youtu.be/CHSpBHhLdLs, 7:11, 2026-08-06) — transcript:
`~/workspace/try-hards-godot/references/learning-phase/transcripts/fps-arms-weapons-fast.txt`

Add-on source: https://github.com/tsitskidev/tsitski-addons/ (the author's own
repo, linked in the video description; Blender 5.1.2 used in the video).
Cited here as the source of the add-on; do not download or install anything
from it without checking it first (see the Godot note in §4).

The four techniques below run in workflow order: set up the linked rig (§1),
make the gun follow the hand and pose in the right order (§2), name the
paired actions (§3), then export (§4). Each section cites the same video +
transcript, since all four come from it.

Related skills: the exported FBX clips land in the weapon system covered by
`godot-fps-weapons`; the arms belong to the player body covered by
`godot-fps-controller`.

## 1. Linked arms rig — one rig, every weapon file

Source: tsitski, "How To Animate FPS Arms And Weapons FAST"
(https://youtu.be/CHSpBHhLdLs) — transcript:
`~/workspace/try-hards-godot/references/learning-phase/transcripts/fps-arms-weapons-fast.txt`

### The problem this solves

If you append (copy) the arms rig into every weapon file, every change to the
arms rig has to be re-applied in every weapon file. That is the slow workflow
the video replaces.

### The workflow

1. **Work in the weapon file, not the arms file.** Animate the weapon's
   animations inside that weapon's own `.blend` file (e.g. the pistol file
   holds the pistol's attack and idle).
2. **Link the arms in.** In the weapon file: File > Link, import the arms
   collection. Do not append — link.
3. **Library Override the linked collection.** Right-click the linked arms
   collection > Library Override > Make Selected In Content. This lets you
   animate the arm rig inside the weapon file while the link still updates
   automatically when the source arms rig changes.
4. **Make the bones readable (optional but recommended).** For each armature,
   in the Armature tab under Viewport Display, set Display As to B-bone and
   enable In Front. Bones are much easier to see and select.
5. **Export per weapon.** Because the arms live linked inside the weapon file,
   exporting the weapon file exports only that weapon's animations — iteration
   is fast (see §4 for the automated export; the principle holds for manual
   export too).

### Tips from the video

- Ctrl+Alt+S in Edit Mode scales bones.
- Works with any two rigs, not just one specific arms/weapon pair. The
  principle (animate in the file that owns the animations, link the shared
  rig in) generalizes to any paired armatures.

### Godot note (Try Hards)

- The FBX files this workflow produces import into Godot the same way they
  import into Unity: one FBX per weapon (`pistol`) and one per arms file
  (`arms pistol`). Play the matching weapon + arms animations at the same
  time and they stay in sync.
- Try Hards currently animates from the UAL library, not from Blender
  viewmodel files. This skill is for the day a custom viewmodel animation
  (reload, inspect, draw) is authored in Blender: keep the arms linked, not
  copied, or every arms change becomes a multi-file chore.

## 2. Child Of follow + posing order — gun follows the hand

Source: tsitski, "How To Animate FPS Arms And Weapons FAST"
(https://youtu.be/CHSpBHhLdLs) — transcript:
`~/workspace/try-hards-godot/references/learning-phase/transcripts/fps-arms-weapons-fast.txt`

### Setup: weapon follows the hand

1. In the Animation workspace, select the weapon, enter Pose Mode, select the
   weapon's **main bone**.
2. In Bone Constraints, add a **Child Of** constraint.
3. Set the target to the **arms armature** and the target bone to **one of the
   hands**.
4. Now moving the arms moves the weapon with them — the weapon follows the
   hand instead of being posed separately.

### Key the influence per action

- At the start of each action, key the Child Of **influence**: hover over the
  influence slider and press I.
- Key it to 1 when the gun should follow the hand. Key it to 0 in actions
  where the gun should NOT follow the hand (e.g. throwing the gun around).
- This is what makes one rig serve many actions without the constraint
  fighting the animation.

### Posing order (how to animate an attack / idle)

1. **Pose the gun into the hand first.** Get the grip right before anything
   else moves.
2. **Pose the arms to grip the gun.** Both hands on the weapon, fingers
   wrapped.
3. **Animate the arms.** Start with a few key poses, adjust the timing, then
   add in-betweens.
4. **Animate the gun details last.** Slide going back, trigger going in, and
   other weapon-side motion go in at the end, after the arms read correctly.
5. **Idle:** pose a small breathing motion — the arms and gun gently rising
   and falling, not frozen.

### Working notes

- Enable animation recording (the record button) before posing.
- Use the **Action Editor**, not the Dope Sheet, when creating actions — one
  action per animation clip.
- This is a workflow skill, not an animation-principles lesson: it tells you
  how to set the follow up and in what order to work, not how to make a good
  pose.

### Godot note (Try Hards)

- The in-engine equivalent of "gun follows the hand" is the viewmodel grip:
  the right hand drives the weapon and the left hand is IK'd to the foregrip.
  If the hands are built from a Blender animation instead, this Child Of
  setup is how the grip stays correct in the source file.
- Keying the constraint influence to 0 for "throw the gun" actions is the
  Blender-side version of our procedural swap/draw: the gun must be allowed
  to leave the hand on purpose, never by accident.

## 3. Paired-action naming — so the exporter pairs the right clips

Source: tsitski, "How To Animate FPS Arms And Weapons FAST"
(https://youtu.be/CHSpBHhLdLs) — transcript:
`~/workspace/try-hards-godot/references/learning-phase/transcripts/fps-arms-weapons-fast.txt`

### The rule

Two armatures animate together (weapon + the arms holding it). Each action
name carries three parts, in a fixed order:

- **Weapon action:** `<weapon> <file-user> <action>`
  e.g. `pistol arms attack`, `pistol arms idle`
- **File-user (arms) action:** `<file-user> <weapon> <action>`
  e.g. `arms pistol attack`, `arms pistol idle`

"File user" is the rig that *uses* the file's content — here, the arms.

### Why it matters

Blender does not know which weapon action pairs with which arms action. The
exporter (see §4) reads the names: it uses the file username and weapon name
to find the armatures in the blend file and switches the active action on
each one so the correct pair is baked together. Wrong names = wrong pairing
= the idle animation baked with attack motion.

### Examples

| Weapon | Action | Weapon action name | Arms action name |
|--------|--------|--------------------|------------------|
| pistol | attack | `pistol arms attack` | `arms pistol attack` |
| pistol | idle   | `pistol arms idle`   | `arms pistol idle`   |
| rifle  | reload | `rifle arms reload`  | `arms rifle reload`  |

### Generalization

This is not limited to pistol + arms. Any two armatures that must animate
together follow the same pattern — e.g. a big shield weapon + a humanoid:
`shield humanoid block` / `humanoid shield block`. The only requirement is
that the naming stays strict and consistent, so the exporter can find the
pair.

### Godot note (Try Hards)

- In Godot the same pairing problem appears as matching AnimationLibrary
  names: the weapon clip and the arms clip for one action must be findable
  as a pair (e.g. `pistol_attack` on the weapon library and the matching
  `arms_pistol_attack` on the arms). Keep the same `<weapon>_<action>` /
  `<user>_<weapon>_<action>` discipline when naming exported clips so the
  viewmodel code can pair them by name instead of by hand-maintained lists.

## 4. Tsitski Export — auto-bake export with the correctly paired actions

Source: tsitski, "How To Animate FPS Arms And Weapons FAST"
(https://youtu.be/CHSpBHhLdLs) — transcript:
`~/workspace/try-hards-godot/references/learning-phase/transcripts/fps-arms-weapons-fast.txt`
Add-on: https://github.com/tsitskidev/tsitski-addons/ (author's own repo,
linked in the video description; Blender 5.1.2 used in the video)

### The problem it solves: wrong-action baking

Blender does not know which weapon action pairs with which arms action. On
export it bakes the Child Of constraint using **whatever arms action happens
to be active** at export time. With an attack and an idle action, if attack
is active on both rigs, the idle export bakes the attack motion into the
pistol idle — the pistol idle moves like an attack.

**Old manual workaround:** Bake Action the Child Of keyframes manually, then
key the constraint influence to 0 (baked data no longer depends on the active
action). Works, but every animation change means: select all baked
keyframes, delete them, key the constraint back to 1, set inverse on the
constraint — about 30 seconds per change, times hundreds of changes.

### What the add-on does

Tsitski Export automates the manual workaround: it performs the baking
process before exporting, then resets everything automatically afterwards.
It relies on the strict naming scheme (see §3): for the armature you export
it reads `<weapon> <file-user> <action>` / `<file-user> <weapon> <action>`,
uses the file username and weapon name to find the armatures in the blend
file, and switches the active action on each one so the **correct** actions
bake together. Stick to the naming scheme or it cannot pair them.

### Install

Edit > Preferences > (arrow) > Install from Disk, select the Tsitski Export
add-on. A menu item called Export appears on the right side of the viewport.

### Export flow

1. Select the **weapon**, choose the export folder in the folder browser, hit
   **Clean Export**. Output FBX is named by the object name — e.g. `pistol`.
2. Select the **arms**, hit **File User Export**. Output FBX is named
   `<object-name> <file-name>` — e.g. `arms pistol`.
3. The naming makes it easy to find a weapon's animation clips in the engine.

**Extra buttons (author's own utilities):** one exports everything together,
finding a common name between the selected objects and adding "texture" (used
to texture multiple props at once); the other exports each selected object
individually by object name.

### Verifying the result

In the engine, play the weapon and arms animations for the same action at the
same time. They must be in sync: the pistol FBX carries the arms' attack
motion in its attack clip and the idle motion in its idle clip. If an idle
clip moves like an attack, the wrong pair was baked — check the action names
first.

### Generalization

The mechanism is not specific to pistol + arms. Any two armatures + modifiers
work the same way as long as the naming scheme is followed.

### Godot note (Try Hards)

- FBX output imports into Godot directly. The per-weapon FBX (`pistol`) and
  per-arms FBX (`arms pistol`) map to two AnimationLibraries played together.
- The "bake the constraint with the right active action" failure mode has a
  Godot analogue: a viewmodel clip baked against the wrong arms pose. If a
  Try Hards viewmodel clip ever moves like a different action, check the
  source action pairing before touching the game code.
- Do not assume the add-on is verified for our pipeline: it is the author's
  tool, cited here as the workflow reference. Test it on a throwaway Blender
  file before using it for real viewmodel exports.

## Merged from

- `blender-fps-linked-arms-rig` (§1)
- `blender-fps-weapon-child-of` (§2)
- `blender-fps-paired-action-naming` (§3)
- `blender-fps-tsitski-export` (§4)

Source skills were read only; no source folder was deleted, moved, or
renamed. The Tsitski Export add-on was cited, not downloaded or installed.
