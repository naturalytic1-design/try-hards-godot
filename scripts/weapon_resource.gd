## WeaponResource — viewmodel-facing view DERIVED from GunData
## (ENGINE-SPEC §4 Step 3). One GunData .tres per gun is the source.
##
## Group structure follows Jeh3no's Godot-simple-FPS-weapon-system
## WeaponResource (MIT licence): General / Type / Animation / Ammunition /
## Shoot groups. Deliberately trimmed vs Jeh3no: NO Sound group (Try Hards
## adds no AudioStreamPlayers in Stage 1), no projectile/tilt/bob groups —
## bob and sway live in TryHardsViewmodel and read the FeelPreset instead.
## Values in resources/weapons/*.tres come from weapon_defs.gd (the Unity
## port numbers), not from Jeh3no's example assault rifle.
##
## Field notes:
## - fire_rate is the interval between shots in seconds (Jeh3no's
##   time_between_shots). AK 0.10 = ~600 rpm, MP5 0.075 = ~800 rpm.
## - recoil is (pitch_kick_rad, yaw_random_range_rad, roll_random_range_rad),
##   applied by TryHardsViewmodel as a Jeh3no-style two-phase camera kick.
##   The numbers in the .tres files are TUNED DEFAULTS, not measured values.
## - spread_degrees is the standing hipfire spread from weapon_defs.gd
##   (spread_stand); PlayerCombat still owns moving/airborne/crouch/ADS
##   spread modifiers at runtime.
## - ads_fov / ads_sensitivity_multiplier are per-weapon so a scope can
##   narrow them later; all three launch weapons use the COBRA/Bukkbeek
##   defaults (60 / 0.75).
class_name WeaponResource
extends Resource

const _WPS = preload("res://scripts/weapon_pose_system.gd")

enum WeaponType { HITSCAN, PROJECTILE }

## Derived view of GunData (ENGINE-SPEC §4 Step 3): the viewmodel
## reads this shape; values come from resources/guns/*.tres. The old
## resources/weapons/*.tres are retired.
static func load_for_kind(kind: int) -> WeaponResource:
	var gun := GunData.load_for_kind(kind)
	if gun == null:
		return null
	return from_gun_data(gun, kind)

static func from_gun_data(gun: GunData, kind: int = 0) -> WeaponResource:
	var r := WeaponResource.new()
	r.weapon_name = gun.display_name
	r.weapon_id = kind
	r.viewmodel_id = gun.viewmodel_id
	r.type = WeaponType.PROJECTILE if gun.hit_type == GunData.HitType.PROJECTILE else WeaponType.HITSCAN
	r.reload_secs = gun.reload_tactical_secs
	r.draw_secs = gun.swap_time_secs
	r.equip_time = gun.swap_time_secs
	r.total_ammo_in_mag = gun.mag_size
	r.can_auto_shoot = gun.default_fire_mode() == GunData.FireMode.AUTO
	r.fire_rate = gun.interval_secs()
	r.damage = gun.base_damage
	r.recoil = gun.viewmodel_kick_rot
	r.spread_degrees = gun.hip_spread_deg
	r.ads_fov = gun.ads_fov
	r.ads_time_secs = gun.ads_time_secs
	r.category = int(gun.category)
	r.bolt_action = gun.bolt_action
	r.bolt_cycle_secs = gun.bolt_cycle_secs
	r.ads_sensitivity_multiplier = gun.ads_sensitivity_mult
	# Class base pose fills untouched defaults (refs per class);
	# a gun's own authored base pose always wins.
	var cls := _WPS.class_base_data(int(gun.category))
	var untouched := gun.base_pose_pos == Vector3(0.09, -0.12, -0.44)
	r.base_pose_pos = cls["pos"] if untouched else gun.base_pose_pos
	r.base_pose_rot = cls["rot"] if untouched else gun.base_pose_rot
	r.ads_pose_pos = gun.ads_pose_pos
	r.ads_pose_rot = gun.ads_pose_rot
	r.breathing_amp_m = cls["breathing"] if untouched else gun.breathing_amp_m
	r.bob_scale = cls["bob"] if untouched else gun.bob_scale
	r.strafe_tilt_gain = cls["strafe"] if untouched else gun.strafe_tilt_gain
	r.sway_amount = cls["sway"] if untouched else gun.sway_amount
	# BO6 gunsmith: sway as a RATIO vs the stock .tres so attachment
	# sway scales the class pose sway without changing stock feel;
	# flash/reveal/equipped ids ride through for combat + meshes.
	var stock := GunData.load_for_kind(kind)
	r.sway_mult = gun.sway_amount / stock.sway_amount \
		if stock != null and stock.sway_amount > 0.0 else 1.0
	r.muzzle_flash_mult = gun.muzzle_flash_mult
	r.reveal_on_fire = gun.reveal_on_fire
	r.attachment_ids = gun.equipped_attachments.duplicate()
	r.recoil_curve = gun.recoil_curve
	r.recoil_decay_secs = cls["recoil_decay"] if untouched else gun.recoil_decay_secs
	r.sprint_pose_offset = gun.sprint_pose_offset
	r.sprint_pose_rot = gun.sprint_pose_rot
	r.hip_fire_offset = gun.hip_fire_offset
	r.hip_fire_rot = gun.hip_fire_rot
	return r

## A COPY with a WeaponTuning applied (legacy gunsmith path; the
## loadout now tunes GunData directly and derives this view).
func with_tuning(t: WeaponTuning) -> WeaponResource:
	var r := duplicate() as WeaponResource
	r.weapon_name = t.weapon_name
	r.weapon_id = t.weapon_id
	r.damage = t.damage_close
	r.fire_rate = t.fire_rate
	r.can_auto_shoot = t.automatic
	r.total_ammo_in_mag = t.mag_size
	r.reload_secs = t.reload_secs
	r.draw_secs = t.draw_secs
	r.recoil = Vector3(t.recoil_vertical, t.recoil_horizontal, 0.0)
	r.spread_degrees = t.hip_spread_deg
	return r

@export_group("General")
@export var weapon_name := ""
@export var weapon_id := 0
## Viewmodel shape id from GunData (mega_ak/car15/madson_d9/
## colt_1911). Missing until 2026-12-13: CodVmVariant.set_weapon
## read it off this resource, got null, String(null) script-errored
## and aborted before rig visibility changed — AK held forever.
@export var viewmodel_id := "car15"

@export_group("Type")
@export var type: WeaponType = WeaponType.HITSCAN

@export_group("Animation")
@export var anim_blend_time := 0.12
@export var equip_anim_name := "equip"
@export var equip_anim_speed := 1.0
@export var unequip_anim_name := "unequip"
@export var unequip_anim_speed := 1.0
@export var shoot_anim_name := "shoot"
@export var shoot_anim_speed := 1.0
@export var reload_anim_name := "reload"
@export var reload_anim_speed := 1.0
@export var equip_time := 0.5
@export var unequip_time := 0.2
## Reload duration in seconds; mirrors weapon_defs.gd reload_secs.
@export var reload_secs := 2.0
## Draw duration in seconds; mirrors weapon_defs.gd draw_secs.
@export var draw_secs := 0.5

@export_group("Ammunition")
@export var total_ammo_in_mag := 30

@export_group("Shoot")
@export var can_auto_shoot := true
## Seconds between shots (Jeh3no: time_between_shots).
@export var fire_rate := 0.1
@export var damage := 10.0
@export var recoil := Vector3(0.05, 0.02, 0.0)
@export var spread_degrees := 0.25
@export var ads_fov := 60.0
@export var ads_time_secs := 0.28
@export var category := 0
@export var bolt_action := false
@export var bolt_cycle_secs := 0.9
@export var ads_sensitivity_multiplier := 0.75
## Base-pose data derived from GunData (one base pose per weapon;
## WeaponPoseSystem derives every FPV state from these).
@export var base_pose_pos := Vector3(0.09, -0.12, -0.44)
@export var base_pose_rot := Vector3(0.06, 0.20, 0.04)
@export var ads_pose_pos := Vector3(0.0, -0.175, -0.40)
@export var ads_pose_rot := Vector3.ZERO
@export var breathing_amp_m := 0.004
@export var bob_scale := 1.0
@export var strafe_tilt_gain := 1.0
@export var sway_amount := 1.0
## Gunsmith attachment state (2026-12-21): sway ratio vs stock,
## muzzle-flash scale, minimap reveal, slot->id for visual meshes.
@export var sway_mult := 1.0
@export var muzzle_flash_mult := 1.0
@export var reveal_on_fire := true
var attachment_ids: Dictionary = {}
@export var recoil_curve: Curve
@export var recoil_decay_secs := 0.35
@export var sprint_pose_offset := Vector3(0.0, -0.90, 0.0)
@export var sprint_pose_rot := Vector3(0.30, 0.0, 0.0)
@export var hip_fire_offset := Vector3(0.0, 0.0, 0.045)
@export var hip_fire_rot := Vector3(0.06, 0.0, 0.0)
