## GunGripData — computed (not hand-measured) hand-grip geometry for
## one weapon, written by tools/compute_grip_points.gd and consumed by
## fpv_bs_rig.gd / viewmodel_arms.gd in place of the old per-weapon
## constants (hp_foregrip, LEFT_GRIP_BASIS, contact_right_grip).
## All vectors are in the weapon GLB's own root-local space — the same
## space fpv_bs_rig.gd already authors HP_GUN / hp_foregrip in, so this
## drops in without moving any other hardpoint math.
class_name GunGripData
extends Resource

@export var left_center := Vector3.ZERO
@export var left_axis := Vector3.UP
@export var left_radius := 0.02

@export var right_center := Vector3.ZERO
@export var right_axis := Vector3.UP
@export var right_radius := 0.02
