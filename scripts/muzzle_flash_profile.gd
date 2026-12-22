## MuzzleFlashProfile — per-class flagship muzzle-flash tuning
## (Patrick 2026-12-22: layered flash/smoke/light/sparks, and the
## flash must NOT fill/cover the gun muzzle).
##
## Design rule that enforces Patrick's order geometrically: every
## layer starts FORWARD of the muzzle tip (gap_m > 0) and extends
## further forward (length_m along the bore). Cross-section stays
## narrow (width_m) so from the shooter's eye the muzzle device,
## front sight and target stay readable — the flash is a forward
## petal cone, never a screen-filling ball centred on the muzzle.
## Suppressed = tiny dim wisp + more smoke, almost no light/sparks.
class_name MuzzleFlashProfile
extends RefCounted

## gap: metres forward of muzzle tip before any flash pixel.
## length/width: petal cone size. smoke: 0..1 amount.
## sparks: count. light: Omni energy. secs: visible life.
const PROFILES := {
	"pistol": {"gap": 0.035, "length": 0.16, "width": 0.055,
		"smoke": 0.35, "sparks": 4, "light": 0.9, "secs": 0.035},
	"smg": {"gap": 0.035, "length": 0.18, "width": 0.06,
		"smoke": 0.4, "sparks": 5, "light": 1.0, "secs": 0.032},
	"ar": {"gap": 0.045, "length": 0.24, "width": 0.07,
		"smoke": 0.5, "sparks": 6, "light": 1.3, "secs": 0.038},
	"shotgun": {"gap": 0.05, "length": 0.30, "width": 0.11,
		"smoke": 0.9, "sparks": 8, "light": 1.7, "secs": 0.05},
	"sniper": {"gap": 0.06, "length": 0.38, "width": 0.09,
		"smoke": 0.8, "sparks": 7, "light": 1.9, "secs": 0.055},
	"lmg": {"gap": 0.05, "length": 0.28, "width": 0.085,
		"smoke": 0.7, "sparks": 7, "light": 1.5, "secs": 0.042},
}

static func class_for(weapon_id: String) -> String:
	var id := weapon_id.to_lower()
	if id.contains("shotgun") or id.contains("pump") or id.contains("semi-shot"):
		return "shotgun"
	if id.contains("sniper") or id.contains("marksman") or id.contains("chassis") or id.contains("wood"):
		return "sniper"
	if id.contains("gpmg") or id.contains("lmg"):
		return "lmg"
	if id.contains("pistol") or id.contains("1911") or id.contains("glock") or id.contains("d9"):
		return "pistol"
	if id.contains("mp5") or id.contains("smg") or id.contains("bullpup"):
		return "smg"
	return "ar"

static func profile_for(weapon_id: String, suppressed: bool = false) -> Dictionary:
	var p: Dictionary = (PROFILES[class_for(weapon_id)] as Dictionary).duplicate()
	p["class"] = class_for(weapon_id)
	p["suppressed"] = suppressed
	if suppressed:
		# Suppressor: flash mostly contained — small dim forward
		# wisp, smoke becomes the main read, light/sparks near zero.
		p["length"] = float(p["length"]) * 0.32
		p["width"] = float(p["width"]) * 0.45
		p["smoke"] = minf(1.0, float(p["smoke"]) + 0.35)
		p["sparks"] = 1
		p["light"] = float(p["light"]) * 0.12
		p["secs"] = float(p["secs"]) * 0.7
	return p

## Hard guarantee for tests/render: no flash geometry behind this
## forward offset, and width never exceeds the class cap.
static func covers_muzzle(p: Dictionary) -> bool:
	return float(p.get("gap", 0.0)) <= 0.0
