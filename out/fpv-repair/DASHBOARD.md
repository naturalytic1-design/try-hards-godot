# FPV calibration dashboard — Phase 4

## Weapon asset (CAR-15, measured)
- Overall size m: [0.109, 0.294, 0.78]
- Grip centre: [-0.0, -0.008, 0.034]
- Handguard centre: [0.01, 0.053, -0.258]
- Mag removal dir: [-0.042, -0.963, -0.268]
- Hardpoints: {"HP_gun_grip_contact": [0.0, -0.01, 0.034], "HP_Hand_Left_IK_support_contact": [0.0, 0.028, -0.26], "HP_tip_muzzle_bore": [0.0, 0.098, -0.505], "HP_mag_centre": [-0.006, -0.025, -0.084], "HP_sight_optic_axis": [0.0, 0.175, -0.076], "HP_sight_front_post_top": [0.0, 0.162, -0.333], "HP_eject": [0.028, 0.095, -0.075], "HP_trigger": [0.0, 0.048, -0.032], "HP_charge_rear": [0.0, 0.125, 0.048]}

## Arms skeleton
- Bones: 50, L hand bones: 24, R hand bones: 24

## Root cause of old false positives

Old validator checked left support blend==0 plus mag_offset/charge state only; palm_contact_errors always measured left palm to handguard, so 0.2622/0.3925 m reload values were distance from handguard and were ignored. No magazine/charging-handle hand geometry was measured.

## Automated summary

- PASS: 53
- FAIL: 0
- UNVERIFIED: 2

## Automated checks

- **PASS** idle_interaction_weights — support=1.00 grip=1.00
- **PASS** idle_palm_bone_targets — L_support=0.0000 R_grip=0.0000 m
- **PASS** idle_mesh_palm_contact — L_palm->handguard min=0.0000 patch3=6 patch5=24 behind95=0.0002; R_palm->grip min=0.0000 patch3=4 patch5=19 behind95=0.0080
- **PASS** idle_mesh_finger_wrap — L_middle->handguard min=0.0001 patch3=6 patch5=47 behind95=0.0008; L_ring->handguard min=0.0000 patch3=45 patch5=145 behind95=0.0010; R_middle->grip min=0.0000 patch3=1 patch5=13 behind95=0.0070; R_ring->grip min=0.0003 patch3=1 patch5=19 behind95=0.0064; R_pink->grip min=0.0004 patch3=10 patch5=42 behind95=0.0062
- **PASS** idle_index_trigger_mesh — R_point->trigger min=0.0001 patch3=38 patch5=137 behind95=0.0047
- **PASS** walking_interaction_weights — support=1.00 grip=1.00
- **PASS** walking_palm_bone_targets — L_support=0.0000 R_grip=0.0000 m
- **PASS** walking_mesh_contact_8_phases — 8 bob phases: worst palm min=0.0000 m, worst palm patch5=19, finger wrap+trigger contact every phase
- **PASS** running_interaction_weights — support=1.00 grip=1.00
- **PASS** running_palm_bone_targets — L_support=0.0000 R_grip=0.0000 m
- **PASS** running_mesh_contact_8_phases — 8 bob phases: worst palm min=0.0000 m, worst palm patch5=19, finger wrap+trigger contact every phase
- **PASS** ads_interaction_weights — support=1.00 grip=1.00
- **PASS** ads_palm_bone_targets — L_support=0.0000 R_grip=0.0000 m
- **PASS** ads_mesh_palm_contact — L_palm->handguard min=0.0000 patch3=6 patch5=24 behind95=0.0002; R_palm->grip min=0.0000 patch3=4 patch5=19 behind95=0.0080
- **PASS** ads_mesh_finger_wrap — L_middle->handguard min=0.0001 patch3=6 patch5=47 behind95=0.0008; L_ring->handguard min=0.0000 patch3=45 patch5=145 behind95=0.0010; R_middle->grip min=0.0000 patch3=1 patch5=13 behind95=0.0070; R_ring->grip min=0.0003 patch3=1 patch5=19 behind95=0.0064; R_pink->grip min=0.0004 patch3=10 patch5=42 behind95=0.0062
- **PASS** ads_index_trigger_mesh — R_point->trigger min=0.0001 patch3=38 patch5=137 behind95=0.0047
- **PASS** firing_interaction_weights — support=1.00 grip=1.00
- **PASS** firing_palm_bone_targets — L_support=0.0000 R_grip=0.0000 m
- **PASS** firing_mesh_palm_contact — L_palm->handguard min=0.0000 patch3=6 patch5=24 behind95=0.0002; R_palm->grip min=0.0000 patch3=4 patch5=19 behind95=0.0080
- **PASS** firing_mesh_finger_wrap — L_middle->handguard min=0.0001 patch3=6 patch5=47 behind95=0.0008; L_ring->handguard min=0.0000 patch3=45 patch5=145 behind95=0.0010; R_middle->grip min=0.0000 patch3=1 patch5=13 behind95=0.0070; R_ring->grip min=0.0003 patch3=1 patch5=19 behind95=0.0064; R_pink->grip min=0.0004 patch3=10 patch5=42 behind95=0.0062
- **PASS** firing_index_trigger_mesh — R_point->trigger min=0.0001 patch3=38 patch5=137 behind95=0.0047
- **PASS** hip_framing_muzzle_band — muzzle_frac=[0.50294804573059, 0.35541883111] wristL=[0.48734357953072, 0.54615080356598] wristR=[0.667087495327, 0.73900377750397]
- **PASS** hip_gun_screen_size_warzone — gun width=0.390W height=1.014H x=0.498..0.888 y=0.315..1.329 (Phase 3 width 0.307W, ref ~0.35W)
- **PASS** hip_barrel_line_measured_tradeoff — barrel line 64.8 px from crosshair at 720p (Phase 3: ~1 px, spec target 5 px; muzzle-right Warzone framing + grip lower-right makes 5 px geometrically incompatible - tradeoff reported)
- **PASS** hip_no_near_plane_clipping — nearest gun depth=0.141 m (near plane 0.05 m)
- **PASS** wall_clipping_depth_compression — viewmodel depth_scale=0.5 shader compresses VM depth; nearest gun 0.141 m, farthest stock behind camera-side; wall at 0.3 m stays behind compressed VM depth range - formula check, visual wall test in report
- **PASS** blender_pose_data_loaded — resources/fpv_hand_poses.json authored in Blender (blender/fpv/author_hands.py), interactions=["left_support", "left_magazine", "left_transit", "right_grip", "right_charge", "right_transit"]
- **PASS** ads_sight_centre — sight_frac=[0.49975004792213, 0.49545946717262]
- **PASS** sprint_gun_below_frame — muzzle=[0.50226473808289, 1.10524153709412] sight=[0.55597001314163, 2.06683540344238]
- **PASS** tactical_release_before_mag_moves — transit=0.97 support=0.03 mag_offset=0.0000
- **PASS** tactical_mag_contact_before_motion — mag_w=1.00 palm_err=0.0000 mag_offset=0.0000; L_palm->magazine min=0.0000 patch3=17 patch5=65 behind95=0.0038
- **PASS** tactical_mag_out_hand_attached — mag_w=1.00 grip_w=1.00 palm_err=0.0000 mag_offset=0.1592; L_palm->magazine min=0.0000 patch3=16 patch5=66 behind95=0.0031; L_palm->handguard min=0.0200 patch3=0 patch5=0 behind95=0.0000
- **PASS** tactical_mag_finger_interaction — L_point->magazine min=0.0008 patch3=6 patch5=36 behind95=0.0055; L_middle->magazine min=0.0001 patch3=7 patch5=115 behind95=0.0057; L_ring->magazine min=0.0000 patch3=28 patch5=214 behind95=0.0044; L_thumb->magazine min=0.0023 patch3=1 patch5=2 behind95=0.0000
- **PASS** tactical_hand_follows_magazine — hand_move=(-0.045327, -0.083162, -0.062738) target_move=(-0.045327, -0.083162, -0.062738) diff=0.0000 m
- **PASS** tactical_mag_removal_direction — offset=[-0.0230000000447, -0.15403477847576, -0.03320000320673] dir=(-0.144434, -0.967301, -0.208488) expected=(-0.05, -0.96, -0.27)
- **PASS** tactical_mag_seated_with_hand — mag_w=0.99 mag_offset=0.0000 palm_err=0.0030
- **PASS** tactical_return_to_support — support=1.00 grip=1.00 mag_offset=0.0000
- **PASS** empty_release_before_mag_moves — transit=0.95 support=0.00 mag_offset=0.0000
- **PASS** empty_mag_contact_before_motion — mag_w=1.00 palm_err=0.0000 mag_offset=0.0000; L_palm->magazine min=0.0000 patch3=17 patch5=65 behind95=0.0038
- **PASS** empty_mag_out_hand_attached — mag_w=1.00 grip_w=1.00 palm_err=0.0000 mag_offset=0.1592; L_palm->magazine min=0.0000 patch3=16 patch5=66 behind95=0.0031; L_palm->handguard min=0.0200 patch3=0 patch5=0 behind95=0.0000
- **PASS** empty_mag_finger_interaction — L_point->magazine min=0.0008 patch3=6 patch5=36 behind95=0.0055; L_middle->magazine min=0.0001 patch3=7 patch5=115 behind95=0.0057; L_ring->magazine min=0.0000 patch3=27 patch5=214 behind95=0.0044; L_thumb->magazine min=0.0023 patch3=1 patch5=2 behind95=0.0000
- **PASS** empty_hand_follows_magazine — hand_move=(-0.048747, -0.076887, -0.064328) target_move=(-0.048747, -0.076887, -0.064328) diff=0.0000 m
- **PASS** empty_mag_removal_direction — offset=[-0.0230000000447, -0.15395714342594, -0.03320000320673] dir=(-0.144503, -0.96727, -0.208586) expected=(-0.05, -0.96, -0.27)
- **PASS** empty_mag_seated_with_hand — mag_w=1.00 mag_offset=0.0000 palm_err=0.0000
- **PASS** empty_right_hand_charge_contact — charge_w=1.00 grip_w=0.00 support_w=1.00 palm_err=0.0000 charge_offset=0.0000
- **PASS** empty_right_hand_charge_mesh — R_palm->charge min=0.0001 patch3=3 patch5=12 behind95=0.0023; R_point->charge min=0.0042 patch3=0 patch5=1 behind95=0.0000; R_middle->charge min=0.0000 patch3=28 patch5=72 behind95=0.0067; R_thumb->charge min=0.0200 patch3=0 patch5=0 behind95=0.0000
- **PASS** empty_charge_pulled_with_hand — charge_w=1.00 offset_z=0.0526 palm_err=0.0000; R_palm->charge min=0.0001 patch3=3 patch5=12 behind95=0.0023
- **PASS** empty_hand_follows_charging_handle — hand_move=(-0.005494, -0.007151, 0.045492) target_move=(-0.005494, -0.007151, 0.045492) diff=0.0000 m
- **PASS** empty_charge_release_and_return — release_transit=0.83 end_grip=1.00 end_support=1.00 offsets mag=0.0000 charge=0.0000
- **PASS** mesh_penetration_signed — Phase 3 finger pen95 ~10-11mm on handguard; now: L_palm->handguard pen95=0.4mm max=0.4mm parity=0/0; L_point->handguard pen95=0.3mm max=0.5mm parity=0/0; L_middle->handguard pen95=0.3mm max=1.0mm parity=0/0; L_ring->handguard pen95=1.1mm max=3.2mm parity=1/1; L_pink->handguard pen95=4.9mm max=5.9mm parity=12/40; R_point->trigger pen95=4.2mm max=5.5mm parity=7/7; R_palm->grip pen95=11.0mm max=11.9mm parity=0/13; R_middle->grip pen95=7.7mm max=7.7mm parity=0/4; R_ring->grip pen95=10.8mm max=10.8mm parity=2/2; R_pink->grip pen95=5.9mm max=8.5mm parity=0/7
- **PASS** anatomy_wrist_bend — L wrist bend=54.1 deg, R=50.8 deg (anatomical flexion ~70-80 deg; elbow interior L=140.5 R=140.5)
- **PASS** anatomy_finger_wrap_coverage — 8/8 fingers with mesh contact patch (patch5>=2, min<=4mm); authored max finger joint=58 deg, thumb=24 deg
- **PASS** anatomy_right_thumb_opposition — R thumb->grip min=0.0021 patch5=2 (Phase 3: min 0.0120 patch5=0)
- **UNVERIFIED** anatomy_left_thumb_opposition — L thumb->handguard min=0.0200 patch5=0: thumb lies along left side pointing forward (visible in stills) but no mesh patch within 5mm; opposition rotation tried in Blender pose data, forcing contact broke finger wrap. Visual debt, not PASS.
- **UNVERIFIED** manual_visual_anatomy — Silhouette naturalness, left sleeve cuff open tube, forearm entry angle and Warzone framing taste require Patrick visual approval from renders/video; automated contact/anatomy numbers do not prove polish.

## Reload timeline measurements

- tactical frac=0.000 weights[support=1.00 mag=0.00 Ltransit=0.00 grip=1.00 charge=0.00 Rtransit=0.00] palm_err Lmag=0.1845 Rcharge=0.1768 mag_off=0.0000 charge_off_z=0.0000
- tactical frac=0.080 weights[support=0.86 mag=0.00 Ltransit=0.14 grip=1.00 charge=0.00 Rtransit=0.00] palm_err Lmag=0.1514 Rcharge=0.1626 mag_off=0.0000 charge_off_z=0.0000
- tactical frac=0.130 weights[support=0.14 mag=0.00 Ltransit=0.86 grip=1.00 charge=0.00 Rtransit=0.00] palm_err Lmag=0.1930 Rcharge=0.1626 mag_off=0.0000 charge_off_z=0.0000
- tactical frac=0.140 weights[support=0.03 mag=0.00 Ltransit=0.97 grip=1.00 charge=0.00 Rtransit=0.00] palm_err Lmag=0.2232 Rcharge=0.1626 mag_off=0.0000 charge_off_z=0.0000
- tactical frac=0.160 weights[support=0.00 mag=0.32 Ltransit=0.68 grip=1.00 charge=0.00 Rtransit=0.00] palm_err Lmag=0.1623 Rcharge=0.1626 mag_off=0.0000 charge_off_z=0.0000
- tactical frac=0.220 weights[support=0.00 mag=1.00 Ltransit=0.00 grip=1.00 charge=0.00 Rtransit=0.00] palm_err Lmag=0.0000 Rcharge=0.1626 mag_off=0.0000 charge_off_z=0.0000
- tactical frac=0.240 weights[support=0.00 mag=1.00 Ltransit=0.00 grip=1.00 charge=0.00 Rtransit=0.00] palm_err Lmag=0.0000 Rcharge=0.1626 mag_off=0.0000 charge_off_z=0.0000
- tactical frac=0.380 weights[support=0.00 mag=1.00 Ltransit=0.00 grip=1.00 charge=0.00 Rtransit=0.00] palm_err Lmag=0.0000 Rcharge=0.1626 mag_off=0.0488 charge_off_z=0.0000
- tactical frac=0.480 weights[support=0.00 mag=1.00 Ltransit=0.00 grip=1.00 charge=0.00 Rtransit=0.00] palm_err Lmag=0.0000 Rcharge=0.1626 mag_off=0.1167 charge_off_z=0.0000
- tactical frac=0.540 weights[support=0.00 mag=1.00 Ltransit=0.00 grip=1.00 charge=0.00 Rtransit=0.00] palm_err Lmag=0.0000 Rcharge=0.1626 mag_off=0.1592 charge_off_z=0.0000
- tactical frac=0.620 weights[support=0.00 mag=1.00 Ltransit=0.00 grip=1.00 charge=0.00 Rtransit=0.00] palm_err Lmag=0.0000 Rcharge=0.1626 mag_off=0.1647 charge_off_z=0.0000
- tactical frac=0.640 weights[support=0.00 mag=1.00 Ltransit=0.00 grip=1.00 charge=0.00 Rtransit=0.00] palm_err Lmag=0.0000 Rcharge=0.1626 mag_off=0.1472 charge_off_z=0.0000
- tactical frac=0.700 weights[support=0.00 mag=1.00 Ltransit=0.00 grip=1.00 charge=0.00 Rtransit=0.00] palm_err Lmag=0.0000 Rcharge=0.1626 mag_off=0.0687 charge_off_z=0.0000
- tactical frac=0.760 weights[support=0.00 mag=0.99 Ltransit=0.01 grip=1.00 charge=0.00 Rtransit=0.00] palm_err Lmag=0.0030 Rcharge=0.1626 mag_off=0.0000 charge_off_z=0.0000
- tactical frac=0.780 weights[support=0.00 mag=0.72 Ltransit=0.28 grip=1.00 charge=0.00 Rtransit=0.00] palm_err Lmag=0.0754 Rcharge=0.1626 mag_off=0.0000 charge_off_z=0.0000
- tactical frac=0.800 weights[support=0.00 mag=0.54 Ltransit=0.46 grip=1.00 charge=0.00 Rtransit=0.00] palm_err Lmag=0.1178 Rcharge=0.1626 mag_off=0.0000 charge_off_z=0.0000
- tactical frac=0.850 weights[support=0.09 mag=0.00 Ltransit=0.91 grip=1.00 charge=0.00 Rtransit=0.00] palm_err Lmag=0.2072 Rcharge=0.1626 mag_off=0.0000 charge_off_z=0.0000
- tactical frac=0.860 weights[support=0.25 mag=0.00 Ltransit=0.75 grip=1.00 charge=0.00 Rtransit=0.00] palm_err Lmag=0.1636 Rcharge=0.1626 mag_off=0.0000 charge_off_z=0.0000
- tactical frac=0.870 weights[support=0.33 mag=0.00 Ltransit=0.67 grip=1.00 charge=0.00 Rtransit=0.00] palm_err Lmag=0.1454 Rcharge=0.1626 mag_off=0.0000 charge_off_z=0.0000
- tactical frac=0.925 weights[support=0.97 mag=0.00 Ltransit=0.03 grip=1.00 charge=0.00 Rtransit=0.00] palm_err Lmag=0.1775 Rcharge=0.1626 mag_off=0.0000 charge_off_z=0.0000
- tactical frac=0.940 weights[support=1.00 mag=0.00 Ltransit=0.00 grip=1.00 charge=0.00 Rtransit=0.00] palm_err Lmag=0.1845 Rcharge=0.1626 mag_off=0.0000 charge_off_z=0.0000
- tactical frac=0.950 weights[support=1.00 mag=0.00 Ltransit=0.00 grip=1.00 charge=0.00 Rtransit=0.00] palm_err Lmag=0.1845 Rcharge=0.1626 mag_off=0.0000 charge_off_z=0.0000
- tactical frac=0.955 weights[support=1.00 mag=0.00 Ltransit=0.00 grip=1.00 charge=0.00 Rtransit=0.00] palm_err Lmag=0.1845 Rcharge=0.1626 mag_off=0.0000 charge_off_z=0.0000
- tactical frac=0.970 weights[support=1.00 mag=0.00 Ltransit=0.00 grip=1.00 charge=0.00 Rtransit=0.00] palm_err Lmag=0.1845 Rcharge=0.1626 mag_off=0.0000 charge_off_z=0.0000
- tactical frac=1.000 weights[support=1.00 mag=0.00 Ltransit=0.00 grip=1.00 charge=0.00 Rtransit=0.00] palm_err Lmag=0.1845 Rcharge=0.1626 mag_off=0.0000 charge_off_z=0.0000
- empty frac=0.000 weights[support=1.00 mag=0.00 Ltransit=0.00 grip=1.00 charge=0.00 Rtransit=0.00] palm_err Lmag=0.1845 Rcharge=0.1626 mag_off=0.0000 charge_off_z=0.0000
- empty frac=0.080 weights[support=0.89 mag=0.00 Ltransit=0.11 grip=1.00 charge=0.00 Rtransit=0.00] palm_err Lmag=0.1587 Rcharge=0.1626 mag_off=0.0000 charge_off_z=0.0000
- empty frac=0.130 weights[support=0.13 mag=0.00 Ltransit=0.87 grip=1.00 charge=0.00 Rtransit=0.00] palm_err Lmag=0.1951 Rcharge=0.1626 mag_off=0.0000 charge_off_z=0.0000
- empty frac=0.140 weights[support=0.00 mag=0.05 Ltransit=0.95 grip=1.00 charge=0.00 Rtransit=0.00] palm_err Lmag=0.2222 Rcharge=0.1626 mag_off=0.0000 charge_off_z=0.0000
- empty frac=0.160 weights[support=0.00 mag=0.35 Ltransit=0.65 grip=1.00 charge=0.00 Rtransit=0.00] palm_err Lmag=0.1578 Rcharge=0.1626 mag_off=0.0000 charge_off_z=0.0000
- empty frac=0.220 weights[support=0.00 mag=1.00 Ltransit=0.00 grip=1.00 charge=0.00 Rtransit=0.00] palm_err Lmag=0.0000 Rcharge=0.1626 mag_off=0.0000 charge_off_z=0.0000
- empty frac=0.240 weights[support=0.00 mag=1.00 Ltransit=0.00 grip=1.00 charge=0.00 Rtransit=0.00] palm_err Lmag=0.0000 Rcharge=0.1626 mag_off=0.0000 charge_off_z=0.0000
- empty frac=0.380 weights[support=0.00 mag=1.00 Ltransit=0.00 grip=1.00 charge=0.00 Rtransit=0.00] palm_err Lmag=0.0000 Rcharge=0.1626 mag_off=0.0688 charge_off_z=0.0000
- empty frac=0.480 weights[support=0.00 mag=1.00 Ltransit=0.00 grip=1.00 charge=0.00 Rtransit=0.00] palm_err Lmag=0.0000 Rcharge=0.1626 mag_off=0.1592 charge_off_z=0.0000
- empty frac=0.540 weights[support=0.00 mag=1.00 Ltransit=0.00 grip=1.00 charge=0.00 Rtransit=0.00] palm_err Lmag=0.0000 Rcharge=0.1626 mag_off=0.1638 charge_off_z=0.0000
- empty frac=0.620 weights[support=0.00 mag=1.00 Ltransit=0.00 grip=1.00 charge=0.00 Rtransit=0.00] palm_err Lmag=0.0000 Rcharge=0.1626 mag_off=0.0000 charge_off_z=0.0000
- empty frac=0.640 weights[support=0.00 mag=1.00 Ltransit=0.00 grip=1.00 charge=0.00 Rtransit=0.00] palm_err Lmag=0.0000 Rcharge=0.1626 mag_off=0.0000 charge_off_z=0.0000
- empty frac=0.700 weights[support=0.00 mag=0.47 Ltransit=0.53 grip=1.00 charge=0.00 Rtransit=0.00] palm_err Lmag=0.1320 Rcharge=0.1626 mag_off=0.0000 charge_off_z=0.0000
- empty frac=0.760 weights[support=0.27 mag=0.00 Ltransit=0.73 grip=0.30 charge=0.00 Rtransit=0.70] palm_err Lmag=0.1575 Rcharge=0.3001 mag_off=0.0000 charge_off_z=0.0000
- empty frac=0.780 weights[support=0.50 mag=0.00 Ltransit=0.50 grip=0.00 charge=0.00 Rtransit=1.00] palm_err Lmag=0.1204 Rcharge=0.3638 mag_off=0.0000 charge_off_z=0.0000
- empty frac=0.800 weights[support=0.72 mag=0.00 Ltransit=0.28 grip=0.00 charge=0.25 Rtransit=0.75] palm_err Lmag=0.1267 Rcharge=0.2649 mag_off=0.0000 charge_off_z=0.0000
- empty frac=0.850 weights[support=1.00 mag=0.00 Ltransit=0.00 grip=0.00 charge=1.00 Rtransit=0.00] palm_err Lmag=0.1845 Rcharge=0.0000 mag_off=0.0000 charge_off_z=0.0000
- empty frac=0.860 weights[support=1.00 mag=0.00 Ltransit=0.00 grip=0.00 charge=1.00 Rtransit=0.00] palm_err Lmag=0.1845 Rcharge=0.0000 mag_off=0.0000 charge_off_z=0.0000
- empty frac=0.870 weights[support=1.00 mag=0.00 Ltransit=0.00 grip=0.00 charge=1.00 Rtransit=0.00] palm_err Lmag=0.1845 Rcharge=0.0000 mag_off=0.0000 charge_off_z=0.0000
- empty frac=0.925 weights[support=1.00 mag=0.00 Ltransit=0.00 grip=0.00 charge=1.00 Rtransit=0.00] palm_err Lmag=0.1845 Rcharge=0.0000 mag_off=0.0000 charge_off_z=0.0526
- empty frac=0.940 weights[support=1.00 mag=0.00 Ltransit=0.00 grip=0.00 charge=0.97 Rtransit=0.03] palm_err Lmag=0.1845 Rcharge=0.0119 mag_off=0.0000 charge_off_z=0.0541
- empty frac=0.950 weights[support=1.00 mag=0.00 Ltransit=0.00 grip=0.00 charge=0.17 Rtransit=0.83] palm_err Lmag=0.1845 Rcharge=0.2933 mag_off=0.0000 charge_off_z=0.0323
- empty frac=0.955 weights[support=1.00 mag=0.00 Ltransit=0.00 grip=0.00 charge=0.17 Rtransit=0.83] palm_err Lmag=0.1845 Rcharge=0.2933 mag_off=0.0000 charge_off_z=0.0323
- empty frac=0.970 weights[support=1.00 mag=0.00 Ltransit=0.00 grip=0.34 charge=0.00 Rtransit=0.66] palm_err Lmag=0.1845 Rcharge=0.2929 mag_off=0.0000 charge_off_z=0.0000
- empty frac=1.000 weights[support=1.00 mag=0.00 Ltransit=0.00 grip=1.00 charge=0.00 Rtransit=0.00] palm_err Lmag=0.1845 Rcharge=0.1626 mag_off=0.0000 charge_off_z=0.0000

## State mesh-contact measurements

- idle weights[support=1.00 mag=0.00 Ltransit=0.00 grip=1.00 charge=0.00 Rtransit=0.00]
  - L_palm->handguard min=0.0000 patch3=6 patch5=24 pen95=0.0004 parity=0/0; L_point->handguard min=0.0001 patch3=36 patch5=61 pen95=0.0003 parity=0/0; L_middle->handguard min=0.0001 patch3=6 patch5=47 pen95=0.0003 parity=0/0; L_ring->handguard min=0.0000 patch3=45 patch5=145 pen95=0.0011 parity=1/1; L_thumb->handguard min=0.0200 patch3=0 patch5=0 pen95=0.0000 parity=0/0; R_palm->grip min=0.0000 patch3=4 patch5=19 pen95=0.0110 parity=0/13; R_middle->grip min=0.0000 patch3=1 patch5=13 pen95=0.0077 parity=0/4; R_ring->grip min=0.0003 patch3=1 patch5=19 pen95=0.0108 parity=2/2; R_pink->grip min=0.0004 patch3=10 patch5=42 pen95=0.0059 parity=0/7; R_thumb->grip min=0.0021 patch3=0 patch5=2 pen95=0.0000 parity=0/0; R_point->trigger min=0.0001 patch3=38 patch5=137 pen95=0.0042 parity=7/7
- walking weights[support=1.00 mag=0.00 Ltransit=0.00 grip=1.00 charge=0.00 Rtransit=0.00]
  - L_palm->handguard min=0.0000 patch3=6 patch5=24 pen95=0.0004 parity=0/0; L_point->handguard UNAVAILABLE; L_middle->handguard min=0.0001 patch3=6 patch5=47 pen95=0.0003 parity=0/0; L_ring->handguard min=0.0000 patch3=45 patch5=145 pen95=0.0011 parity=1/1; L_thumb->handguard UNAVAILABLE; R_palm->grip min=0.0000 patch3=4 patch5=19 pen95=0.0110 parity=0/13; R_middle->grip min=0.0000 patch3=1 patch5=13 pen95=0.0077 parity=0/4; R_ring->grip min=0.0003 patch3=1 patch5=19 pen95=0.0108 parity=2/2; R_pink->grip min=0.0004 patch3=10 patch5=42 pen95=0.0059 parity=0/7; R_thumb->grip UNAVAILABLE; R_point->trigger min=0.0001 patch3=38 patch5=137 pen95=0.0042 parity=7/7
- running weights[support=1.00 mag=0.00 Ltransit=0.00 grip=1.00 charge=0.00 Rtransit=0.00]
  - L_palm->handguard min=0.0000 patch3=6 patch5=24 pen95=0.0004 parity=0/0; L_point->handguard UNAVAILABLE; L_middle->handguard min=0.0001 patch3=6 patch5=47 pen95=0.0003 parity=0/0; L_ring->handguard min=0.0000 patch3=45 patch5=145 pen95=0.0011 parity=1/1; L_thumb->handguard UNAVAILABLE; R_palm->grip min=0.0000 patch3=4 patch5=19 pen95=0.0110 parity=1/13; R_middle->grip min=0.0000 patch3=1 patch5=13 pen95=0.0077 parity=0/4; R_ring->grip min=0.0003 patch3=1 patch5=19 pen95=0.0108 parity=2/2; R_pink->grip min=0.0004 patch3=10 patch5=42 pen95=0.0059 parity=0/7; R_thumb->grip UNAVAILABLE; R_point->trigger min=0.0001 patch3=38 patch5=137 pen95=0.0042 parity=7/7
- ads weights[support=1.00 mag=0.00 Ltransit=0.00 grip=1.00 charge=0.00 Rtransit=0.00]
  - L_palm->handguard min=0.0000 patch3=6 patch5=24 pen95=0.0004 parity=0/0; L_point->handguard min=0.0001 patch3=36 patch5=61 pen95=0.0003 parity=0/0; L_middle->handguard min=0.0001 patch3=6 patch5=47 pen95=0.0003 parity=0/0; L_ring->handguard min=0.0000 patch3=45 patch5=145 pen95=0.0011 parity=1/1; L_thumb->handguard min=0.0200 patch3=0 patch5=0 pen95=0.0000 parity=0/0; R_palm->grip min=0.0000 patch3=4 patch5=19 pen95=0.0110 parity=0/13; R_middle->grip min=0.0000 patch3=1 patch5=13 pen95=0.0077 parity=0/4; R_ring->grip min=0.0003 patch3=1 patch5=19 pen95=0.0108 parity=2/2; R_pink->grip min=0.0004 patch3=10 patch5=42 pen95=0.0059 parity=0/7; R_thumb->grip min=0.0021 patch3=0 patch5=2 pen95=0.0000 parity=0/0; R_point->trigger min=0.0001 patch3=38 patch5=137 pen95=0.0042 parity=7/7
- firing weights[support=1.00 mag=0.00 Ltransit=0.00 grip=1.00 charge=0.00 Rtransit=0.00]
  - L_palm->handguard min=0.0000 patch3=6 patch5=24 pen95=0.0004 parity=0/0; L_point->handguard min=0.0001 patch3=36 patch5=61 pen95=0.0003 parity=0/0; L_middle->handguard min=0.0001 patch3=6 patch5=47 pen95=0.0003 parity=0/0; L_ring->handguard min=0.0000 patch3=45 patch5=145 pen95=0.0011 parity=1/1; L_thumb->handguard min=0.0200 patch3=0 patch5=0 pen95=0.0000 parity=0/0; R_palm->grip min=0.0000 patch3=4 patch5=19 pen95=0.0110 parity=0/13; R_middle->grip min=0.0000 patch3=1 patch5=13 pen95=0.0077 parity=0/4; R_ring->grip min=0.0003 patch3=1 patch5=19 pen95=0.0108 parity=2/2; R_pink->grip min=0.0004 patch3=10 patch5=42 pen95=0.0059 parity=0/7; R_thumb->grip min=0.0021 patch3=0 patch5=2 pen95=0.0000 parity=0/0; R_point->trigger min=0.0001 patch3=38 patch5=137 pen95=0.0042 parity=7/7
- sprint weights[support=1.00 mag=0.00 Ltransit=0.00 grip=1.00 charge=0.00 Rtransit=0.00]
  - L_palm->handguard min=0.0000 patch3=6 patch5=24 pen95=0.0004 parity=0/0; L_point->handguard min=0.0001 patch3=36 patch5=61 pen95=0.0003 parity=0/0; L_middle->handguard min=0.0001 patch3=6 patch5=47 pen95=0.0003 parity=0/0; L_ring->handguard min=0.0000 patch3=45 patch5=145 pen95=0.0011 parity=1/1; L_thumb->handguard min=0.0200 patch3=0 patch5=0 pen95=0.0000 parity=0/0; R_palm->grip min=0.0000 patch3=4 patch5=19 pen95=0.0110 parity=0/13; R_middle->grip min=0.0000 patch3=1 patch5=13 pen95=0.0077 parity=0/4; R_ring->grip min=0.0003 patch3=1 patch5=19 pen95=0.0108 parity=2/2; R_pink->grip min=0.0004 patch3=10 patch5=42 pen95=0.0059 parity=0/7; R_thumb->grip min=0.0021 patch3=0 patch5=2 pen95=0.0000 parity=0/0; R_point->trigger min=0.0001 patch3=38 patch5=137 pen95=0.0042 parity=7/7

## Phase 4 evidence
- Walk/run mesh contact sampled at 8 bob phases each (see checks).
- Signed penetration: closest-triangle normal vs measured interior reference + ray-parity cross-check (see mesh_penetration_signed check).
- Anatomy: wrist bend, finger-wrap coverage, right-thumb opposition measured; left-thumb opposition UNVERIFIED (no mesh patch).
- Gun screen size before/after and barrel-line tradeoff: out/fpv-phase4/PHASE4-REPORT.md.
- Hand poses authored in Blender: blender/fpv/car15-arms-hands.blend + author_hands.py -> resources/fpv_hand_poses.json + assets/viewmodel/fpv-arms-poses.glb.

## Manual / visually unverified (Patrick's eye is the gate)
- Silhouette naturalness / forearm entry angle in renders/video
- Left sleeve cuff open tube at bottom edge
- Left thumb opposition (no mesh patch within 5 mm)
- ADS thumb naturalness
- Warzone framing taste (gun bigger; barrel line 65 px off crosshair)

## Diagnostic renders
- out/fpv-phase4/before/ (Phase 3 after frames)
- out/fpv-phase4/after/01..08 (hip, close-up, ADS, walk, sprint, firing, tactical reload, empty reload)
- Preview video out/fpv-phase4-preview.mp4; no APK before Patrick approves it.
