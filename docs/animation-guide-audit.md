# MoCap Online Godot Animation Guide — audit (2026-12-13)

| Guide lesson | Our setup | Verdict |
|---|---|---|
| AnimationTree state machine | Life state machine (Alive/Dead/Respawn) over BlendTree, scripts/character_animation.gd | ✅ |
| BlendSpace2D locomotion | Locomotion BlendSpace2D (strafe x, forward y) + ADS/crouch BlendSpace1D, BlendEngine points | ✅ |
| Cross-fade sync for cyclic | BlendSpace sync was OFF → enabled on locomotion/ADS/crouch spaces this fix | ✅ fixed |
| Additive weapon-hold over locomotion | Upper-body filtered OneShots (fire/reload/swap) + AdditiveDriver (recoil/sway/aim pitch/lean/flinch, SkeletonModifier3D) | ✅ |
| SkeletonIK3D on top of base anim | Viewmodel: AnimationPlayer finger/gun clips first, SkeletonIK3D arms solve onto hardpoints after (process_priority 90); world: HandIKDriver after tree | ✅ |
| Method-call tracks reload/fire | Equivalent: authored reload timelines in resources/fpv_hand_poses.json drive mag/charge/hand weights; fire via weapon SM signal + recoil impulse. No TYPE_METHOD tracks — timing is data, same effect, testable headless | ⚠️ equivalent |
| Root motion slide/dodge | Deviation: scripted CharacterBody movement + in-place clips. Root motion would fight the 13-state controller, slide boost and netcode prediction | ⚠️ deliberate |

Grip-relevant: IK never replaces base animation; left support contact restored to authored z=-0.251 (z=-0.30 spoilt grip, Patrick 2026-12-13).

## Weapon bones implemented (2026-12-17, Patrick approved)

The guide's dedicated weapon-bone idea is now in the rigs as
`hand_l_wep` / `hand_r_wep`: identity-rest child bones of
`hand_l`/`hand_r` on the UAL65 TPS skeleton (appended indices, no
skin weights, fingers/grips/HandIK untouched) and of
`L_wrist_04`/`R_wrist_027` on the FPV arms rig. The TPS gun sockets
to `hand_r_wep`, the FPV gun sockets to `hand_r_wep` inside the CoD
SubViewport viewmodel, and `hand_l_wep` is the support-hand socket
on both. Identity rest means placement is unchanged today; future
clips can key the weapon bones without fighting wrist/finger
tracks. Idea only — no MoCap Online assets are used; retargeted
clips ship as binary `.res` libraries and raw source FBX stays
local/gitignored, never public.
