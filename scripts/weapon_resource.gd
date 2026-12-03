## WeaponResource — per-weapon data, one .tres per weapon.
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

enum WeaponType { HITSCAN, PROJECTILE }

@export_group("General")
@export var weapon_name := ""
@export var weapon_id := 0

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
@export var damage := 34.0
@export var recoil := Vector3(0.05, 0.02, 0.0)
@export var spread_degrees := 0.25
@export var ads_fov := 60.0
@export var ads_sensitivity_multiplier := 0.75
