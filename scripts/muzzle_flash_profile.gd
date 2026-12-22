## MuzzleFlashProfile — per-class flagship muzzle-flash tuning
## (Patrick 2026-12-22: layered flash/smoke/light/sparks, and the
## flash must NOT fill/cover the gun muzzle).
##
## Warzone comparison (2026-12-22, genuine WZ gameplay refs vs ours):
## WZ flash is ATTACHED at the tip with a blown white-yellow core,
## diameter ~4-8x barrel, irregular torn petals, billowing smoke and
## strong light spill on gun/hands. Ours floated 35-60mm off the tip
## as a thin pale teardrop — detached and weak.
## Design rule (Patrick): flash starts AT the tip (gap ~4mm, neck
## no wider than the muzzle device) and widens FORWARD only, so it
## never covers/fills the muzzle or front sight; the bright mass
## sits ahead of the gun, never centred on it. Suppressed = tiny
## dim wisp + more smoke, almost no light/sparks.
class_name MuzzleFlashProfile
extends RefCounted

## gap: metres forward of muzzle tip before any flash pixel.
## length/width: petal cone size. smoke: 0..1 amount.
## sparks: count. light: Omni energy. secs: visible life.
const PROFILES := {
	"pistol": {"gap": 0.004, "length": 0.30, "width": 0.11,
		"smoke": 0.45, "sparks": 6, "light": 2.2, "secs": 0.055},
	"smg": {"gap": 0.004, "length": 0.34, "width": 0.12,
		"smoke": 0.5, "sparks": 7, "light": 2.5, "secs": 0.052},
	"ar": {"gap": 0.004, "length": 0.46, "width": 0.145,
		"smoke": 0.6, "sparks": 9, "light": 3.2, "secs": 0.06},
	"shotgun": {"gap": 0.005, "length": 0.58, "width": 0.21,
		"smoke": 1.0, "sparks": 12, "light": 4.2, "secs": 0.08},
	"sniper": {"gap": 0.005, "length": 0.72, "width": 0.17,
		"smoke": 0.9, "sparks": 10, "light": 4.5, "secs": 0.09},
	"lmg": {"gap": 0.005, "length": 0.54, "width": 0.16,
		"smoke": 0.8, "sparks": 10, "light": 3.6, "secs": 0.065},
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

## Hard guarantee: flash never starts BEHIND the tip (that would
## cover/fill the muzzle) and never floats detached ahead of it.
static func covers_muzzle(p: Dictionary) -> bool:
	return float(p.get("gap", 0.0)) < 0.0 or float(p.get("gap", 0.0)) > 0.012
