#!/usr/bin/env python3
"""Blender authoring source for Try Hards FPV hand poses (Phase 4).

Patrick decision 2026-12-12: hand posing/animation moves into
Blender. This bpy script is the source of truth for hand shape and
reload hand motion:

- imports the DJMaesen arms rig (CC-BY-4.0) and the hungdo CAR-15
  (CC-BY) as separate collections (rigs are never merged; Godot
  runtime IK joins hands to measured CAR-15 hardpoints),
- authors one action per hand interaction plus reload actions,
  named per the tsitski paired-action convention
  ("arms car15 <action>"),
- keyframes finger/thumb pose bones from the authored joint
  flexion degrees below,
- exports:
    blender/fpv/car15-arms-hands.blend   (authoring source)
    assets/viewmodel/fpv-arms-poses.glb  (arms armature + actions)
    resources/fpv_hand_poses.json        (pose data Godot applies:
      curl degrees/axes, wrist directions, thumb opposition,
      reload interaction timelines)

Godot is the verification source: mesh-contact / signed-penetration
/ anatomy metrics run in tools/fpv_validate.gd against the final
gun size. Blender viewport flexion axis (pose-bone local X) is the
authoring record; exact rendered contact is proven in Godot, not
assumed from Blender.

Run (headless):
  ~/workspace/tools/blender/blender-5.3.0-linux-x64/blender -b \
      --python blender/fpv/author_hands.py
The .blend lives under blender/fpv/ with a .gdignore so Godot
headless import never tries to import it.
"""
import json
import math
import os

import bpy

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
ARMS_GLB = os.path.join(ROOT, "assets/viewmodel/first-person-arms.glb")
GUN_GLB = os.path.join(ROOT, "assets/weapons/car15-fpv.glb")
BLEND_OUT = os.path.join(ROOT, "blender/fpv/car15-arms-hands.blend")
GLB_OUT = os.path.join(ROOT, "assets/viewmodel/fpv-arms-poses.glb")
JSON_OUT = os.path.join(ROOT, "resources/fpv_hand_poses.json")

# ------------------------------------------------------------------
# Authored hand poses. Curl = final joint flexion degrees per joint
# (proximal -> distal, 4 joints incl. metacarpal/base), authored
# against measured CAR-15 geometry:
#   handguard tube radius 28 mm (axis y=0.053, z -0.357..-0.158)
#   pistol grip x +-12 mm, y -40..24 mm, z 0..69 mm
#   magazine / charging handle / trigger per fpv_bs_rig hardpoints.
# Axes are in gun/rig space (gun faces -Z, +Y up); Godot IK places
# the wrist, these values shape the hand.
# ------------------------------------------------------------------
POSE_DATA = {
    "version": 1,
    "source": "blender/fpv/author_hands.py (Blender bpy, headless)",
    "interactions": {
        "left_support": {
            # Palm on left underside of handguard, fingers wrap up
            # and over the tube, thumb opposing along the left side.
            "finger_curl_deg": {
                "point": [36.0, 28.0, 18.0, 7.0],
                "middle": [24.0, 18.0, 12.0, 5.0],
                "ring": [22.0, 16.0, 11.0, 5.0],
                "pink": [6.0, 5.0, 4.0, 2.0],
                "thumb": [16.0, 20.0, 14.0, 5.0],
            },
            "curl_axis": [0, 0, -1],
            "thumb_axis": [0, 1, 0],
            "thumb_opposition_axis": [0, 0, -1],
            "thumb_opposition_weight": -0.5,
            "contact_point": [-0.054, 0.028, -0.251],
            "wrist_finger_dir": [0.20, 0.98, 0.0],
            "wrist_palm_normal": [0.98, -0.20, 0.0],
        },
        "left_magazine": {
            "finger_curl_deg": {
                "point": [49.4, 58.0, 43.0, 19.3],
                "middle": [43.0, 53.7, 40.8, 17.2],
                "ring": [38.7, 47.3, 36.5, 17.2],
                "pink": [40.8, 45.1, 34.4, 15.0],
                "thumb": [18.0, 22.1, 16.0, 8.0],
            },
            "curl_axis": [0, -1, 0],
            "thumb_axis": [0, 0, 1],
            "thumb_opposition_axis": [0, 0, -1],
            "thumb_opposition_weight": 0.65,
            "contact_point": [-0.035, -0.060, -0.090],
            "wrist_finger_dir": [0.80, -0.35, -0.49],
            "wrist_palm_normal": [0.49, 0.05, 0.80],
        },
        "left_transit": {
            "finger_curl_deg": {
                "point": [7.7, 10.7, 7.7, 3.4],
                "middle": [8.6, 12.0, 8.6, 3.4],
                "ring": [9.5, 12.9, 8.6, 3.4],
                "pink": [10.7, 13.8, 9.5, 3.4],
                "thumb": [4.8, 7.2, 4.8, 2.0],
            },
            "curl_axis": [1, 0, 0],
            "thumb_axis": [1, 0, 0],
            "thumb_opposition_axis": [0, 0, -1],
            "thumb_opposition_weight": 0.65,
            "contact_point": [-0.17, -0.25, -0.08],
            "wrist_finger_dir": [-0.15, 0.98, -0.10],
            "wrist_palm_normal": [0.10, 0.10, -0.99],
        },
        "right_grip": {
            # Fingers wrap the pistol grip; index rests at trigger.
            "finger_curl_deg": {
                "point": [6.4, 10.7, 6.4, 4.3],
                "middle": [32.0, 39.0, 27.0, 12.0],
                "ring": [34.0, 41.0, 29.0, 12.0],
                "pink": [36.0, 41.0, 29.0, 12.0],
                "thumb": [18.0, 24.0, 16.0, 8.0],
            },
            "curl_axis": [0, -1, 0],
            "thumb_axis": [0, 0, 1],
            "thumb_opposition_axis": [0, 0, -1],
            "thumb_opposition_weight": 0.65,
            "contact_point": [0.028, -0.017, 0.027],
            "wrist_finger_dir": [-0.85, -0.10, -0.52],
            "wrist_palm_normal": [-0.52, 0.05, 0.85],
        },
        "right_charge": {
            # Right hand over the receiver, fingers hook the
            # charging-handle wings, palm down on the handle.
            "finger_curl_deg": {
                "point": [40.8, 51.6, 38.7, 17.2],
                "middle": [43.0, 53.7, 38.7, 17.2],
                "ring": [30.1, 38.7, 27.9, 12.9],
                "pink": [23.6, 32.2, 23.6, 10.7],
                "thumb": [14.0, 18.0, 12.8, 6.0],
            },
            "curl_axis": [-1, 0, 0],
            "thumb_axis": [0, 1, 0],
            "thumb_opposition_axis": [0, 0, -1],
            "thumb_opposition_weight": 0.65,
            "contact_point": [0.014, 0.142, 0.058],
            "wrist_finger_dir": [0.05, -0.35, -0.94],
            "wrist_palm_normal": [0.0, -0.94, 0.35],
        },
        "right_transit": {
            "finger_curl_deg": {
                "point": [7.7, 10.7, 7.7, 3.4],
                "middle": [8.6, 12.0, 8.6, 3.4],
                "ring": [9.5, 12.9, 8.6, 3.4],
                "pink": [10.7, 13.8, 9.5, 3.4],
                "thumb": [4.8, 7.2, 4.8, 2.0],
            },
            "curl_axis": [1, 0, 0],
            "thumb_axis": [1, 0, 0],
            "thumb_opposition_axis": [0, 0, -1],
            "thumb_opposition_weight": 0.65,
            "contact_point": [0.18, -0.18, 0.10],
            "wrist_finger_dir": [0.15, 0.98, -0.10],
            "wrist_palm_normal": [-0.10, 0.10, -0.99],
        },
    },
    # Reload hand-motion timelines (normalized clip fraction ->
    # interaction weight). Contact-first: magazine weight reaches
    # 1 before the magazine moves; right charge weight reaches 1
    # before the handle is pulled. Godot builds clip tracks from
    # these keys; part motion (mag/charge offsets) stays in Godot.
    "reload_timelines": {
        "tactical": {
            "support": [[0.0, 1.0], [0.07, 1.0], [0.14, 0.0], [0.84, 0.0], [0.93, 1.0], [1.0, 1.0]],
            "magazine": [[0.0, 0.0], [0.14, 0.0], [0.20, 1.0], [0.76, 1.0], [0.84, 0.0], [1.0, 0.0]],
            "left_transit": [[0.0, 0.0], [0.07, 0.0], [0.14, 1.0], [0.20, 0.0], [0.76, 0.0], [0.84, 1.0], [0.93, 0.0], [1.0, 0.0]],
        },
        "empty": {
            "support": [[0.0, 1.0], [0.07, 1.0], [0.14, 0.0], [0.74, 0.0], [0.82, 1.0], [1.0, 1.0]],
            "magazine": [[0.0, 0.0], [0.14, 0.0], [0.20, 1.0], [0.66, 1.0], [0.74, 0.0], [1.0, 0.0]],
            "left_transit": [[0.0, 0.0], [0.07, 0.0], [0.14, 1.0], [0.20, 0.0], [0.66, 0.0], [0.74, 1.0], [0.82, 0.0], [1.0, 0.0]],
            "charge": [[0.0, 0.0], [0.78, 0.0], [0.85, 1.0], [0.94, 1.0], [0.955, 0.0], [1.0, 0.0]],
            "right_transit": [[0.0, 0.0], [0.72, 0.0], [0.78, 1.0], [0.85, 0.0], [0.94, 0.0], [0.955, 1.0], [1.0, 0.0]],
        },
    },
}

# ------------------------------------------------------------------
# Per-weapon grips (Patrick 2026-12-13 02:22: "You're just spamming
# one grip to gun with diff shapes"). The CAR-15 pose above is a
# RIFLE grip: left hand wraps a handguard tube 260 mm ahead of the
# grip. Reusing it on pistols put the left hand in front of the gun
# with fingers over the slide. Each pistol below is authored from
# its own measured geometry (GLB vertex slices, rig space):
#   Madson D9: grip width 24 mm (x -13..+11), front strap z~0.000,
#     backstrap z+0.047 low / +0.020 high (raked polymer grip),
#     trigger z-0.048 y0.125, slide top y0.175.
#   Colt 1911: grip panels 30 mm (x +-15), front strap z~0.000,
#     backstrap z+0.052 low / +0.025 high (18-degree rake),
#     trigger z-0.021 y0.114, slide top y0.175.
# Pistol technique (both, tuned per gun): right palm on backstrap,
# fingers wrap the front strap, index on trigger, thumb forward
# along the frame; LEFT palm flat on the left grip panel, left
# fingers wrap the front strap OVER the right fingers, left thumb
# forward under the slide. No handguard, no forward support hand.
# ------------------------------------------------------------------
def _pistol_pose(grip_curl, support_curl, mag_curl, rack_curl,
                 right_finger, right_palm, left_finger, left_palm,
                 contacts, thumb_opp, reload):
    def inter(curl, axis, contact, finger, palm, opp):
        return {"finger_curl_deg": curl, "curl_axis": axis,
                "thumb_axis": [0, 0, 1],
                "thumb_opposition_axis": [0, 0, -1],
                "thumb_opposition_weight": opp,
                "contact_point": contact,
                "wrist_finger_dir": finger, "wrist_palm_normal": palm}
    return {
        "version": 2,
        "source": "blender/fpv/author_hands.py (Blender bpy, headless)",
        "interactions": {
            # Two-hand pistol grip: left palm on left panel,
            # fingers across the front strap over right fingers.
            "left_support": inter(support_curl, [0, 1, 0],
                contacts["left_support"], left_finger, left_palm, 0.25),
            # Magazine hand: grips the mag base below the grip.
            "left_magazine": inter(mag_curl, [0, 1, 0],
                contacts["left_magazine"],
                [0.35, -0.30, -0.89], [0.89, 0.0, 0.35], 0.45),
            "left_transit": inter(
                {"point": [9.0, 12.0, 9.0, 4.0],
                 "middle": [10.0, 13.0, 9.0, 4.0],
                 "ring": [11.0, 14.0, 10.0, 4.0],
                 "pink": [12.0, 15.0, 10.0, 4.0],
                 "thumb": [6.0, 8.0, 5.0, 2.0]},
                [1, 0, 0], [-0.16, -0.22, -0.02],
                [-0.15, 0.98, -0.10], [0.10, 0.10, -0.99], 0.65),
            "right_grip": inter(grip_curl, [0, -1, 0],
                contacts["right_grip"], right_finger, right_palm,
                thumb_opp),
            # Slide rack (empty reload): palm over the slide rear,
            # fingers hook the serrations, pull back.
            "right_charge": inter(rack_curl, [-1, 0, 0],
                contacts["right_charge"],
                [0.10, -0.45, -0.89], [0.0, -0.94, 0.35], 0.5),
            "right_transit": inter(
                {"point": [9.0, 12.0, 9.0, 4.0],
                 "middle": [10.0, 13.0, 9.0, 4.0],
                 "ring": [11.0, 14.0, 10.0, 4.0],
                 "pink": [12.0, 15.0, 10.0, 4.0],
                 "thumb": [6.0, 8.0, 5.0, 2.0]},
                [1, 0, 0], [0.17, -0.16, 0.06],
                [0.15, 0.98, -0.10], [-0.10, 0.10, -0.99], 0.65),
        },
        "reload_timelines": reload,
    }


# Madson D9: fat polymer grip (24 mm, deep front-to-back) ->
# fingers spread wider, curl shallower than the slim 1911; thumb
# rides low along the frame (no safety lever to ride).
D9_POSE = _pistol_pose(
    grip_curl={"point": [8.0, 14.0, 8.0, 4.0],
               "middle": [36.0, 42.0, 28.0, 12.0],
               "ring": [38.0, 44.0, 30.0, 12.0],
               "pink": [40.0, 44.0, 30.0, 13.0],
               "thumb": [10.0, 12.0, 8.0, 4.0]},
    support_curl={"point": [40.0, 46.0, 32.0, 14.0],
                  "middle": [42.0, 48.0, 34.0, 14.0],
                  "ring": [40.0, 46.0, 32.0, 14.0],
                  "pink": [34.0, 40.0, 28.0, 12.0],
                  "thumb": [8.0, 10.0, 6.0, 3.0]},
    mag_curl={"point": [44.0, 50.0, 36.0, 15.0],
              "middle": [46.0, 52.0, 38.0, 16.0],
              "ring": [44.0, 50.0, 36.0, 15.0],
              "pink": [40.0, 46.0, 32.0, 14.0],
              "thumb": [16.0, 20.0, 14.0, 7.0]},
    rack_curl={"point": [46.0, 54.0, 40.0, 17.0],
               "middle": [48.0, 56.0, 42.0, 18.0],
               "ring": [42.0, 50.0, 38.0, 16.0],
               "pink": [36.0, 44.0, 32.0, 14.0],
               "thumb": [14.0, 18.0, 12.0, 6.0]},
    right_finger=[-0.75, -0.15, -0.64], right_palm=[-0.64, 0.05, 0.75],
    left_finger=[0.95, -0.25, 0.10], left_palm=[-0.10, 0.30, -0.95],
    contacts={"right_grip": [0.024, 0.048, 0.020],
              "left_support": [-0.034, 0.052, 0.016],
              "left_magazine": [-0.030, 0.008, 0.022],
              "right_charge": [0.0, 0.168, 0.002]},
    thumb_opp=0.35,
    reload={
        "tactical": {
            "support": [[0.0, 1.0], [0.05, 1.0], [0.12, 0.0], [0.80, 0.0], [0.90, 1.0], [1.0, 1.0]],
            "magazine": [[0.0, 0.0], [0.12, 0.0], [0.18, 1.0], [0.72, 1.0], [0.80, 0.0], [1.0, 0.0]],
            "left_transit": [[0.0, 0.0], [0.05, 0.0], [0.12, 1.0], [0.18, 0.0], [0.72, 0.0], [0.80, 1.0], [0.90, 0.0], [1.0, 0.0]],
        },
        "empty": {
            "support": [[0.0, 1.0], [0.05, 1.0], [0.12, 0.0], [0.68, 0.0], [0.76, 1.0], [1.0, 1.0]],
            "magazine": [[0.0, 0.0], [0.12, 0.0], [0.18, 1.0], [0.60, 1.0], [0.68, 0.0], [1.0, 0.0]],
            "left_transit": [[0.0, 0.0], [0.05, 0.0], [0.12, 1.0], [0.18, 0.0], [0.60, 0.0], [0.68, 1.0], [0.76, 0.0], [1.0, 0.0]],
            "charge": [[0.0, 0.0], [0.72, 0.0], [0.80, 1.0], [0.90, 1.0], [0.94, 0.0], [1.0, 0.0]],
            "right_transit": [[0.0, 0.0], [0.66, 0.0], [0.72, 1.0], [0.80, 0.0], [0.90, 0.0], [0.94, 1.0], [1.0, 0.0]],
        },
    })

# Colt 1911: slim single-stack panels (30 mm incl. palm swell,
# narrow front strap), 18-degree grip rake -> wrist/fingers slope
# down the rake, curl tighter, thumb rides the safety forward.
COLT_POSE = _pistol_pose(
    grip_curl={"point": [7.0, 12.0, 7.0, 3.0],
               "middle": [42.0, 50.0, 36.0, 15.0],
               "ring": [44.0, 52.0, 37.0, 15.0],
               "pink": [46.0, 52.0, 37.0, 16.0],
               "thumb": [14.0, 16.0, 10.0, 5.0]},
    support_curl={"point": [46.0, 54.0, 40.0, 17.0],
                  "middle": [48.0, 56.0, 41.0, 17.0],
                  "ring": [46.0, 54.0, 39.0, 16.0],
                  "pink": [40.0, 48.0, 34.0, 15.0],
                  "thumb": [12.0, 14.0, 9.0, 4.0]},
    mag_curl={"point": [50.0, 58.0, 43.0, 18.0],
              "middle": [52.0, 60.0, 45.0, 19.0],
              "ring": [50.0, 58.0, 43.0, 18.0],
              "pink": [46.0, 54.0, 39.0, 17.0],
              "thumb": [18.0, 22.0, 16.0, 8.0]},
    rack_curl={"point": [50.0, 58.0, 44.0, 19.0],
               "middle": [52.0, 60.0, 46.0, 20.0],
               "ring": [46.0, 54.0, 41.0, 18.0],
               "pink": [40.0, 48.0, 36.0, 16.0],
               "thumb": [16.0, 20.0, 14.0, 7.0]},
    right_finger=[-0.70, -0.30, -0.65], right_palm=[-0.65, 0.10, 0.75],
    left_finger=[0.92, -0.35, 0.10], left_palm=[-0.10, 0.35, -0.93],
    contacts={"right_grip": [0.026, 0.058, 0.024],
              "left_support": [-0.036, 0.058, 0.020],
              "left_magazine": [-0.032, 0.010, 0.028],
              "right_charge": [0.0, 0.170, 0.018]},
    thumb_opp=0.55,
    reload={
        "tactical": {
            "support": [[0.0, 1.0], [0.06, 1.0], [0.13, 0.0], [0.82, 0.0], [0.91, 1.0], [1.0, 1.0]],
            "magazine": [[0.0, 0.0], [0.13, 0.0], [0.19, 1.0], [0.74, 1.0], [0.82, 0.0], [1.0, 0.0]],
            "left_transit": [[0.0, 0.0], [0.06, 0.0], [0.13, 1.0], [0.19, 0.0], [0.74, 0.0], [0.82, 1.0], [0.91, 0.0], [1.0, 0.0]],
        },
        "empty": {
            "support": [[0.0, 1.0], [0.06, 1.0], [0.13, 0.0], [0.70, 0.0], [0.78, 1.0], [1.0, 1.0]],
            "magazine": [[0.0, 0.0], [0.13, 0.0], [0.19, 1.0], [0.62, 1.0], [0.70, 0.0], [1.0, 0.0]],
            "left_transit": [[0.0, 0.0], [0.06, 0.0], [0.13, 1.0], [0.19, 0.0], [0.62, 0.0], [0.70, 1.0], [0.78, 0.0], [1.0, 0.0]],
            "charge": [[0.0, 0.0], [0.74, 0.0], [0.82, 1.0], [0.92, 1.0], [0.955, 0.0], [1.0, 0.0]],
            "right_transit": [[0.0, 0.0], [0.68, 0.0], [0.74, 1.0], [0.82, 0.0], [0.92, 0.0], [0.955, 1.0], [1.0, 0.0]],
        },
    })

# AK74U / mega_ak (2026-12-20): was missing entirely, so the AK
# kept the previous gun's pose contacts + finger library in FPV.
# Contacts are the measured mega-ak profile points (fpv_bs_rig
# weapon_profile); curl/wrist authored for the thick wood
# handguard (palm under tube, shallower wrap), slim raked grip,
# curved rock-and-lock mag, right-side charging handle.
AK_POSE = {'version': 2, 'source': 'AK74U/mega_ak own grip (Patrick 2026-12-20 grip IK validation): contacts = measured mega-ak profile in fpv_bs_rig.weapon_profile (wood handguard underside y0.116, raked grip, curved mag, right-side charge handle); curl/wrist authored for thick wood handguard + slim raked grip, not CAR-15 shared. Was missing: AK kept previous gun pose.', 'interactions': {'left_support': {'finger_curl_deg': {'point': [32.0, 25.0, 16.0, 6.0], 'middle': [21.0, 16.0, 11.0, 5.0], 'ring': [20.0, 15.0, 10.0, 5.0], 'pink': [6.0, 5.0, 4.0, 2.0], 'thumb': [15.0, 19.0, 13.0, 5.0]}, 'curl_axis': [0, 0, -1], 'thumb_axis': [0, 1, 0], 'thumb_opposition_axis': [0, 0, -1], 'thumb_opposition_weight': -0.45, 'contact_point': [-0.048, 0.116, -0.231], 'wrist_finger_dir': [0.35, 0.94, 0.0], 'wrist_palm_normal': [0.94, -0.35, 0.0]}, 'left_magazine': {'finger_curl_deg': {'point': [52.0, 60.0, 45.0, 20.0], 'middle': [46.0, 56.0, 43.0, 18.0], 'ring': [42.0, 50.0, 39.0, 18.0], 'pink': [44.0, 48.0, 37.0, 16.0], 'thumb': [19.0, 23.0, 17.0, 8.0]}, 'curl_axis': [0, -1, 0], 'thumb_axis': [0, 0, 1], 'thumb_opposition_axis': [0, 0, -1], 'thumb_opposition_weight': 0.6, 'contact_point': [-0.029, 0.033, -0.166], 'wrist_finger_dir': [0.75, -0.3, -0.55], 'wrist_palm_normal': [0.55, 0.05, 0.82]}, 'left_transit': {'finger_curl_deg': {'point': [7.7, 10.7, 7.7, 3.4], 'middle': [8.6, 12.0, 8.6, 3.4], 'ring': [9.5, 12.9, 8.6, 3.4], 'pink': [10.7, 13.8, 9.5, 3.4], 'thumb': [4.8, 7.2, 4.8, 2.0]}, 'curl_axis': [1, 0, 0], 'thumb_axis': [1, 0, 0], 'thumb_opposition_axis': [0, 0, -1], 'thumb_opposition_weight': 0.65, 'contact_point': [-0.17, -0.22, -0.1], 'wrist_finger_dir': [-0.15, 0.98, -0.1], 'wrist_palm_normal': [0.1, 0.1, -0.99]}, 'right_grip': {'finger_curl_deg': {'point': [7.0, 12.0, 7.0, 4.0], 'middle': [35.0, 43.0, 30.0, 13.0], 'ring': [37.0, 45.0, 32.0, 13.0], 'pink': [39.0, 45.0, 32.0, 13.0], 'thumb': [17.0, 23.0, 15.0, 8.0]}, 'curl_axis': [0, -1, 0], 'thumb_axis': [0, 0, 1], 'thumb_opposition_axis': [0, 0, -1], 'thumb_opposition_weight': 0.6, 'contact_point': [0.027, 0.057, -0.082], 'wrist_finger_dir': [-0.8, -0.25, -0.55], 'wrist_palm_normal': [-0.55, 0.1, 0.83]}, 'right_charge': {'finger_curl_deg': {'point': [44.0, 55.0, 41.0, 18.0], 'middle': [46.0, 57.0, 41.0, 18.0], 'ring': [34.0, 41.0, 30.0, 14.0], 'pink': [26.0, 35.0, 25.0, 12.0], 'thumb': [15.0, 19.0, 14.0, 7.0]}, 'curl_axis': [-1, 0, 0], 'thumb_axis': [0, 1, 0], 'thumb_opposition_axis': [0, 0, -1], 'thumb_opposition_weight': 0.55, 'contact_point': [0.014, 0.187, -0.033], 'wrist_finger_dir': [-0.2, -0.3, -0.93], 'wrist_palm_normal': [0.2, -0.95, 0.25]}, 'right_transit': {'finger_curl_deg': {'point': [7.7, 10.7, 7.7, 3.4], 'middle': [8.6, 12.0, 8.6, 3.4], 'ring': [9.5, 12.9, 8.6, 3.4], 'pink': [10.7, 13.8, 9.5, 3.4], 'thumb': [4.8, 7.2, 4.8, 2.0]}, 'curl_axis': [1, 0, 0], 'thumb_axis': [1, 0, 0], 'thumb_opposition_axis': [0, 0, -1], 'thumb_opposition_weight': 0.65, 'contact_point': [0.18, -0.15, 0.02], 'wrist_finger_dir': [0.15, 0.98, -0.1], 'wrist_palm_normal': [-0.1, 0.1, -0.99]}}, 'reload_timelines': {'tactical': {'support': [[0.0, 1.0], [0.07, 1.0], [0.14, 0.0], [0.86, 0.0], [0.95, 1.0], [1.0, 1.0]], 'magazine': [[0.0, 0.0], [0.14, 0.0], [0.2, 1.0], [0.78, 1.0], [0.86, 0.0], [1.0, 0.0]], 'left_transit': [[0.0, 0.0], [0.07, 0.0], [0.14, 1.0], [0.2, 0.0], [0.78, 0.0], [0.86, 1.0], [0.95, 0.0], [1.0, 0.0]]}, 'empty': {'support': [[0.0, 1.0], [0.07, 1.0], [0.14, 0.0], [0.76, 0.0], [0.84, 1.0], [1.0, 1.0]], 'magazine': [[0.0, 0.0], [0.14, 0.0], [0.2, 1.0], [0.68, 1.0], [0.76, 0.0], [1.0, 0.0]], 'left_transit': [[0.0, 0.0], [0.07, 0.0], [0.14, 1.0], [0.2, 0.0], [0.68, 0.0], [0.76, 1.0], [0.84, 0.0], [1.0, 0.0]], 'charge': [[0.0, 0.0], [0.8, 0.0], [0.87, 1.0], [0.95, 1.0], [0.965, 0.0], [1.0, 0.0]], 'right_transit': [[0.0, 0.0], [0.74, 0.0], [0.8, 1.0], [0.87, 0.0], [0.95, 0.0], [0.965, 1.0], [1.0, 0.0]]}}}

# weapon_id -> (pose data, gun reference GLB, json out)
WEAPONS = {
    "car15": (POSE_DATA, GUN_GLB,
              os.path.join(ROOT, "resources/fpv_hand_poses_car15.json")),
    "mega_ak": (AK_POSE,
                os.path.join(ROOT, "assets/weapons/mega-ak-wood-stock-rifle.glb"),
                os.path.join(ROOT, "resources/fpv_hand_poses_mega_ak.json")),
    "madson_d9": (D9_POSE,
                  os.path.join(ROOT, "assets/weapons/madson-d9.glb"),
                  os.path.join(ROOT, "resources/fpv_hand_poses_madson_d9.json")),
    "colt_1911": (COLT_POSE,
                  os.path.join(ROOT, "assets/weapons/colt-1911.glb"),
                  os.path.join(ROOT, "resources/fpv_hand_poses_colt_1911.json")),
}


FINGERS = ["point", "middle", "ring", "pink", "thumb"]
# Interaction -> (side, action name). Tsitski paired naming:
# file-user (arms) first for arms actions.
ACTIONS = {
    "left_support": ("L", "arms car15 support"),
    "left_magazine": ("L", "arms car15 magazine"),
    "left_transit": ("L", "arms car15 transit_left"),
    "right_grip": ("R", "arms car15 grip"),
    "right_charge": ("R", "arms car15 charge"),
    "right_transit": ("R", "arms car15 transit_right"),
}


def find_bone(armature, side, finger, joint):
    prefix = "%s_%s%d_" % (side, finger, joint)
    for bone in armature.pose.bones:
        if bone.name.startswith(prefix):
            return bone
    return None


def key_pose(armature, side, interaction, frame, pose_data=POSE_DATA):
    """Keyframe one interaction's finger/thumb pose at a frame."""
    curl = pose_data["interactions"][interaction]["finger_curl_deg"]
    for finger in FINGERS:
        for joint in range(1, 5):
            bone = find_bone(armature, side, finger, joint)
            if bone is None:
                print("MISSING BONE", side, finger, joint)
                continue
            bone.rotation_mode = "XYZ"
            # Flexion about pose-bone local X; thumb opposition is
            # an additional base rotation about local Z.
            flex = math.radians(curl[finger][joint - 1])
            opp = 0.0
            if finger == "thumb" and joint == 1:
                opp = math.radians(
                    35.0 * pose_data["interactions"][interaction][
                        "thumb_opposition_weight"])
            bone.rotation_euler = (-flex, 0.0, opp if side == "L" else -opp)
            bone.keyframe_insert("rotation_euler", frame=frame)


def reset_pose(armature):
    for bone in armature.pose.bones:
        bone.rotation_mode = "XYZ"
        bone.rotation_euler = (0.0, 0.0, 0.0)
        bone.location = (0.0, 0.0, 0.0)


def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    scene.render.fps = 30

    # Arms rig (separate collection, never merged with the gun).
    bpy.ops.import_scene.gltf(filepath=ARMS_GLB)
    arms_objects = list(bpy.data.objects)
    arms_col = bpy.data.collections.new("arms")
    scene.collection.children.link(arms_col)
    for ob in arms_objects:
        for col in list(ob.users_collection):
            col.objects.unlink(ob)
        arms_col.objects.link(ob)
    armature = None
    for ob in arms_objects:
        if ob.type == "ARMATURE":
            armature = ob
    assert armature is not None, "arms armature not found"
    print("ARMS armature", armature.name, "bones", len(armature.data.bones))

    # Per-weapon gun references (authoring context only).
    for wid, (_pd, gun_glb, _out) in WEAPONS.items():
        before = set(bpy.data.objects)
        bpy.ops.import_scene.gltf(filepath=gun_glb)
        gun_objects = [ob for ob in bpy.data.objects if ob not in before]
        gun_col = bpy.data.collections.new(wid + "_reference")
        scene.collection.children.link(gun_col)
        for ob in gun_objects:
            for col in list(ob.users_collection):
                col.objects.unlink(ob)
            gun_col.objects.link(ob)
        print("GUN reference", wid, len(gun_objects))

    bpy.context.view_layer.objects.active = armature
    armature.select_set(True)
    bpy.ops.object.mode_set(mode="POSE")

    # One action per interaction per weapon (pose held 1..10).
    for wid, (pose_data, _g, _o) in WEAPONS.items():
        for interaction, (side, action_name) in ACTIONS.items():
            reset_pose(armature)
            action = bpy.data.actions.new(action_name.replace("car15", wid))
            action.use_fake_user = True
            armature.animation_data_create()
            armature.animation_data.action = action
            key_pose(armature, side, interaction, 1, pose_data)
            key_pose(armature, side, interaction, 10, pose_data)
            print("ACTION", action.name)

    # Reload actions: hand-shape keys across the authored timeline
    # (frames 1..100 = normalized 0..1). Left hand: support ->
    # transit -> magazine -> transit -> support. Empty reload adds
    # right hand grip -> transit -> charge -> transit -> grip.
    for wid, (pose_data, _g, _o) in WEAPONS.items():
     reload_keys = {
        "arms %s reload" % wid: [
            (1, "L", "left_support"), (1, "R", "right_grip"),
            (14, "L", "left_transit"),
            (22, "L", "left_magazine"),
            (76, "L", "left_magazine"),
            (84, "L", "left_transit"),
            (100, "L", "left_support"), (100, "R", "right_grip"),
        ],
        "arms %s reload_full" % wid: [
            (1, "L", "left_support"), (1, "R", "right_grip"),
            (14, "L", "left_transit"),
            (22, "L", "left_magazine"),
            (66, "L", "left_magazine"),
            (74, "L", "left_transit"),
            (82, "L", "left_support"),
            (78, "R", "right_transit"),
            (85, "R", "right_charge"),
            (94, "R", "right_charge"),
            (100, "L", "left_support"), (100, "R", "right_grip"),
        ],
    }
     for action_name, keys in reload_keys.items():
        reset_pose(armature)
        action = bpy.data.actions.new(action_name)
        action.use_fake_user = True
        armature.animation_data.action = action
        for frame, side, interaction in keys:
            key_pose(armature, side, interaction, frame, pose_data)
        print("ACTION", action_name)

    # Authored data also stored on the scene for inspection.
    scene["fpv_hand_poses_json"] = json.dumps({w: d for w, (d, _g, _o) in WEAPONS.items()})

    bpy.ops.object.mode_set(mode="OBJECT")
    # Keep the .blend committable: drop imported texture images
    # (authoring geometry/poses are the source, not textures).
    for img in list(bpy.data.images):
        bpy.data.images.remove(img)
    os.makedirs(os.path.dirname(BLEND_OUT), exist_ok=True)
    bpy.ops.wm.save_as_mainfile(filepath=BLEND_OUT, compress=True)
    print("SAVED", BLEND_OUT)

    # Export arms armature + actions as GLB (gun reference excluded:
    # separate rigs, Godot IK joins them).
    # Armature only: poses/clips export, mesh stays the proven
    # DJMaesen GLB in Godot (Blender round-trip leaf-bone rest
    # positions differ; see PHASE4-REPORT).
    for ob in bpy.data.objects:
        ob.select_set(ob is armature)
    bpy.context.view_layer.objects.active = armature
    os.makedirs(os.path.dirname(GLB_OUT), exist_ok=True)
    bpy.ops.export_scene.gltf(
        filepath=GLB_OUT,
        export_format="GLB",
        use_selection=True,
        export_animations=True,
        export_animation_mode="ACTIONS",
        export_apply=False,
    )
    print("EXPORTED", GLB_OUT, os.path.getsize(GLB_OUT), "bytes")

    for wid, (pose_data, _g, json_out) in WEAPONS.items():
        os.makedirs(os.path.dirname(json_out), exist_ok=True)
        with open(json_out, "w") as f:
            json.dump(pose_data, f, indent=1)
            f.write("\n")
        print("EXPORTED", wid, json_out)
    with open(JSON_OUT, "w") as f:  # legacy = CAR-15
        json.dump(POSE_DATA, f, indent=1)
        f.write("\n")
    print("EXPORTED legacy", JSON_OUT)


if __name__ == "__main__":
    main()
