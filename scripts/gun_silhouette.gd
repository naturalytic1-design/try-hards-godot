## GunSilhouette — code-drawn side-profile silhouette for every gun
## kind (BO6 wave 3 loadout pass, 2026-12-21). No image assets exist
## for the 17 guns, so each profile is drawn from its real layout:
## stock type, magazine shape/position, optic, barrel length, pump
## tube, belt box, drum, bipod — an AK's curved mag, a bullpup's
## rear mag and a chassis sniper's scope read at card size. One ink
## colour (white on dark cards, orange when equipped); detail parts
## step down in value so the profile never reads as a flat blob.
class_name GunSilhouette
extends Control

var kind: int = WeaponDefs.WeaponKind.AK:
	set(value):
		kind = value
		queue_redraw()
var ink := Color(0.86, 0.89, 0.92):
	set(value):
		ink = value
		queue_redraw()

# Per-kind profile params. len: muzzle x (0..1 of width, stock at
# ~0.03). stock: fixed|wire|bullpup|chassis|wood|none. mag:
# curved|straight|box|drum|belt|grip|none. optic: irons|dot|scope.
# tube: shotgun magazine tube + pump. bipod/carry/suppressor flags.
const PROFILES := {
	WeaponDefs.WeaponKind.AK: {"len": 0.97, "stock": "fixed", "mag": "curved", "optic": "irons", "guard": 0.62},
	WeaponDefs.WeaponKind.MP5: {"len": 0.90, "stock": "wire", "mag": "straight", "optic": "irons", "guard": 0.58},
	WeaponDefs.WeaponKind.GLOCK: {"len": 0.78, "stock": "none", "mag": "grip", "optic": "irons", "guard": 0.0},
	WeaponDefs.WeaponKind.COLT1911: {"len": 0.76, "stock": "none", "mag": "grip", "optic": "irons", "guard": 0.0, "hammer": true},
	WeaponDefs.WeaponKind.PUMP_SHOTGUN: {"len": 0.97, "stock": "wood", "mag": "none", "optic": "irons", "guard": 0.60, "tube": true, "pump": true},
	WeaponDefs.WeaponKind.MAG_SHOTGUN: {"len": 0.94, "stock": "fixed", "mag": "box", "optic": "dot", "guard": 0.64, "tube": true},
	WeaponDefs.WeaponKind.SEMI_SHOTGUN: {"len": 0.96, "stock": "wood", "mag": "none", "optic": "irons", "guard": 0.62, "tube": true},
	WeaponDefs.WeaponKind.CHASSIS_SNIPER: {"len": 0.99, "stock": "chassis", "mag": "box", "optic": "scope", "guard": 0.66, "bipod": true},
	WeaponDefs.WeaponKind.WOOD_SNIPER: {"len": 0.98, "stock": "wood", "mag": "box", "optic": "scope", "guard": 0.58},
	WeaponDefs.WeaponKind.BATTLE_MARKSMAN: {"len": 0.98, "stock": "fixed", "mag": "curved", "optic": "scope", "guard": 0.70, "bipod": true},
	WeaponDefs.WeaponKind.GPMG: {"len": 0.98, "stock": "fixed", "mag": "belt", "optic": "irons", "guard": 0.66, "bipod": true, "carry": true},
	WeaponDefs.WeaponKind.BULLPUP_SMG: {"len": 0.88, "stock": "bullpup", "mag": "straight", "optic": "dot", "guard": 0.72},
	WeaponDefs.WeaponKind.CLASSIC_SMG: {"len": 0.95, "stock": "wood", "mag": "drum", "optic": "irons", "guard": 0.60, "foregrip": true},
	WeaponDefs.WeaponKind.FOLDING_SMG: {"len": 0.84, "stock": "wire", "mag": "grip", "optic": "irons", "guard": 0.55},
	WeaponDefs.WeaponKind.MEGA_AR: {"len": 0.97, "stock": "fixed", "mag": "straight", "optic": "dot", "guard": 0.72},
	WeaponDefs.WeaponKind.SHORT_CARBINE: {"len": 0.90, "stock": "wire", "mag": "straight", "optic": "dot", "guard": 0.60, "suppressor": true},
	WeaponDefs.WeaponKind.SERVICE_PISTOL: {"len": 0.78, "stock": "none", "mag": "grip", "optic": "irons", "guard": 0.0},
}

func _init(p_kind: int = WeaponDefs.WeaponKind.AK) -> void:
	kind = p_kind
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func _p() -> Dictionary:
	return PROFILES.get(kind, PROFILES[WeaponDefs.WeaponKind.AK])

## Point in profile space: x 0..1 across width, y 0..1 down height.
func _pt(x: float, y: float) -> Vector2:
	return Vector2(x * size.x, y * size.y)

func _poly(points: Array, color: Color) -> void:
	var pts := PackedVector2Array()
	for p in points:
		pts.append(_pt(p.x, p.y))
	draw_colored_polygon(pts, color)

func _rect(x0: float, y0: float, x1: float, y1: float, color: Color) -> void:
	draw_rect(Rect2(_pt(x0, y0), _pt(x1, y1) - _pt(x0, y0)), color)

func _line(x0: float, y0: float, x1: float, y1: float, color: Color, w: float = 0.045) -> void:
	draw_line(_pt(x0, y0), _pt(x1, y1), color, maxf(w * size.y, 1.5), true)

## Slanted quad (grip / magazine): top centre x, width, drop, slant.
func _slant(cx: float, top: float, w: float, drop: float, slant: float, color: Color) -> void:
	_poly([Vector2(cx - w / 2, top), Vector2(cx + w / 2, top),
		Vector2(cx + w / 2 + slant, top + drop),
		Vector2(cx - w / 2 + slant, top + drop)], color)

func _draw() -> void:
	if size.x < 8.0 or size.y < 8.0:
		return
	var p := _p()
	var dark := ink.darkened(0.38)
	var mid := ink.darkened(0.18)
	var muzzle: float = p["len"]
	var stock: String = p["stock"]
	if stock == "none":
		_draw_pistol(p, dark, mid)
		return
	# Receiver band y 0.40..0.56; stock rear at x 0.03.
	var rx0 := 0.30 # receiver rear
	if stock == "bullpup":
		rx0 = 0.16
	# --- Stock ---
	match stock:
		"fixed":
			_poly([Vector2(0.035, 0.34), Vector2(rx0, 0.40), Vector2(rx0, 0.56),
				Vector2(0.10, 0.60), Vector2(0.045, 0.66), Vector2(0.03, 0.62)], dark)
		"wood":
			_poly([Vector2(0.035, 0.36), Vector2(rx0, 0.40), Vector2(rx0, 0.57),
				Vector2(0.12, 0.62), Vector2(0.05, 0.70), Vector2(0.03, 0.64)], dark)
		"wire":
			_line(0.05, 0.42, rx0, 0.44, dark, 0.05)
			_line(0.05, 0.42, 0.05, 0.62, dark, 0.06)
			_line(0.05, 0.58, rx0 - 0.04, 0.54, dark, 0.035)
		"chassis":
			_poly([Vector2(0.035, 0.36), Vector2(0.16, 0.38), Vector2(0.16, 0.46),
				Vector2(0.06, 0.50), Vector2(0.06, 0.62), Vector2(0.035, 0.62)], dark)
			_line(0.14, 0.52, rx0, 0.52, dark, 0.05)
		"bullpup":
			_poly([Vector2(0.03, 0.36), Vector2(0.20, 0.38), Vector2(0.20, 0.60),
				Vector2(0.05, 0.64), Vector2(0.03, 0.58)], dark)
	# --- Receiver + handguard + barrel ---
	var guard_end: float = p["guard"]
	_rect(rx0, 0.38, 0.50, 0.58, ink)
	_rect(0.48, 0.405, guard_end, 0.565, mid) # handguard
	for i in 4: # handguard slots
		var sx := lerpf(0.52, guard_end - 0.03, float(i) / 3.0)
		_rect(sx, 0.465, sx + 0.012, 0.50, dark)
	if bool(p.get("tube", false)):
		_rect(0.48, 0.555, muzzle - 0.04, 0.60, dark) # mag tube
		if bool(p.get("pump", false)):
			_rect(0.56, 0.53, 0.68, 0.625, ink) # pump grip
	_rect(guard_end - 0.02, 0.435, muzzle - 0.025, 0.50, ink) # barrel
	if bool(p.get("suppressor", false)):
		_rect(muzzle - 0.13, 0.41, muzzle, 0.525, dark)
	else:
		_rect(muzzle - 0.03, 0.415, muzzle, 0.52, dark) # muzzle device
	# --- Top rail + optic ---
	_rect(rx0 + 0.02, 0.375, guard_end, 0.40, dark)
	match String(p["optic"]):
		"irons":
			_rect(rx0 + 0.04, 0.32, rx0 + 0.065, 0.38, ink)
			_rect(muzzle - 0.09, 0.33, muzzle - 0.07, 0.45, ink)
		"dot":
			_rect(0.40, 0.35, 0.46, 0.40, dark)
			_rect(0.405, 0.26, 0.455, 0.36, ink)
			draw_circle(_pt(0.43, 0.31), 0.028 * size.y, Color(1.0, 0.30, 0.0))
		"scope":
			_rect(0.36, 0.335, 0.40, 0.40, dark)
			_rect(0.47, 0.335, 0.51, 0.40, dark)
			_rect(0.33, 0.27, 0.55, 0.345, ink)
			_rect(0.52, 0.255, 0.565, 0.36, dark) # objective bell
			_rect(0.315, 0.28, 0.345, 0.335, dark) # eyepiece
	if bool(p.get("carry", false)):
		_line(0.42, 0.38, 0.44, 0.27, ink, 0.04)
		_line(0.44, 0.27, 0.58, 0.27, ink, 0.04)
		_line(0.58, 0.27, 0.60, 0.40, ink, 0.04)
	# --- Grip + trigger ---
	var grip_x := 0.36 if stock != "bullpup" else 0.52
	_slant(grip_x, 0.56, 0.055, 0.32, -0.035, dark)
	_line(grip_x + 0.045, 0.56, grip_x + 0.10, 0.64, mid, 0.03)
	_line(grip_x + 0.10, 0.64, grip_x + 0.10, 0.56, mid, 0.03)
	if bool(p.get("foregrip", false)):
		_slant(0.58, 0.54, 0.04, 0.24, 0.01, dark)
	# --- Magazine ---
	var mag_x := 0.465
	if stock == "bullpup":
		mag_x = 0.30 # behind the grip: the bullpup read
	match String(p["mag"]):
		"curved":
			_poly([Vector2(mag_x - 0.026, 0.55), Vector2(mag_x + 0.026, 0.55),
				Vector2(mag_x + 0.055, 0.78), Vector2(mag_x + 0.085, 0.94),
				Vector2(mag_x + 0.028, 0.97), Vector2(mag_x - 0.012, 0.80)], ink)
		"straight":
			_slant(mag_x, 0.56, 0.052, 0.38, 0.035, ink)
		"box":
			_slant(mag_x, 0.56, 0.065, 0.26, 0.015, ink)
		"drum":
			draw_circle(_pt(mag_x, 0.72), 0.17 * size.y, ink)
			draw_circle(_pt(mag_x, 0.72), 0.075 * size.y, dark)
		"belt":
			_rect(0.42, 0.56, 0.55, 0.82, ink) # belt box
			_rect(0.42, 0.56, 0.55, 0.615, dark)
		"grip":
			pass # mag lives in the grip (folding SMG)
	if bool(p.get("bipod", false)):
		_line(0.66, 0.55, 0.60, 0.94, dark, 0.04)
		_line(0.66, 0.55, 0.74, 0.94, dark, 0.04)

func _draw_pistol(p: Dictionary, dark: Color, mid: Color) -> void:
	# Slide + frame, grip raked back, trigger guard. Centred: pistols
	# are short, so the profile starts further right.
	var x0 := 0.22
	var muzzle: float = p["len"]
	_rect(x0, 0.30, muzzle, 0.44, ink) # slide
	_rect(x0, 0.44, muzzle - 0.06, 0.52, mid) # frame
	_rect(muzzle - 0.035, 0.30, muzzle, 0.40, dark)
	for i in 3: # slide serrations
		var sx := x0 + 0.03 + i * 0.035
		_line(sx, 0.33, sx - 0.012, 0.42, dark, 0.03)
	_rect(x0 + 0.02, 0.24, x0 + 0.045, 0.30, ink) # rear sight
	_rect(muzzle - 0.05, 0.25, muzzle - 0.035, 0.30, ink) # front sight
	if bool(p.get("hammer", false)):
		_poly([Vector2(x0, 0.34), Vector2(x0 - 0.045, 0.40),
			Vector2(x0 - 0.03, 0.46), Vector2(x0, 0.44)], dark)
	# Grip (magazine inside), raked.
	_poly([Vector2(x0 + 0.02, 0.50), Vector2(x0 + 0.15, 0.50),
		Vector2(x0 + 0.09, 0.96), Vector2(x0 - 0.03, 0.96)], dark)
	_rect(x0 - 0.035, 0.94, x0 + 0.10, 0.985, ink) # baseplate
	# Trigger guard.
	_line(x0 + 0.16, 0.52, x0 + 0.30, 0.52, mid, 0.035)
	_line(x0 + 0.30, 0.52, x0 + 0.28, 0.64, mid, 0.035)
	_line(x0 + 0.28, 0.64, x0 + 0.13, 0.64, mid, 0.035)
