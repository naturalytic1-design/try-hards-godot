## FeelPreset — one .tres per feel (COBRA FPS Feelkit pattern).
##
## Source of the numbers: COBRA FPS Feelkit, config/Feel_Arcade.tres
## (MIT licence). COBRA's feel numbers are copied verbatim into
## resources/feel_arcade.tres; this script is only the field layout.
##
## IMPORTANT — movement speeds are NOT COBRA's: Try Hards keeps the
## Unity/GameConfig numbers (walk 4.8 / sprint 5.5 / tac sprint 7.0,
## crouch 2.5). Only the *feel* numbers come from COBRA (FOV, sensitivity,
## recoil/shake scale, ADS lerp). The move_speed/sprint_speed/crouch_speed
## fields below exist so a preset can be inspected/compared, but
## PlayerMovement never reads them — GameConfig is the authority.
class_name FeelPreset
extends Resource

@export var move_speed := 6.5
@export var sprint_speed := 10.0
@export var crouch_speed := 3.5
@export var jump_force := 4.5
@export var mouse_sensitivity := 0.14
@export var ads_sensitivity_multiplier := 0.75
@export var hip_fov := 90.0 # 2026-12-11: raised 80 -> 90, measured step toward Blood Strike's 100-120 (BS-FPV-STUDY.md); viewmodel renders at its own 77 via the E19 clip shader. Final FOV call needs a phone test.
@export var ads_fov := 48.0 # 90->48 = 1.9x zoom (Patrick: ADS zoom too weak)
@export var ads_fov_lerp_speed := 16.0
@export var recoil_scale := 0.7
@export var shake_scale := 0.5
