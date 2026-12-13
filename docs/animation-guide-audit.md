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
