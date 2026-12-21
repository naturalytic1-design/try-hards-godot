## ActionCancel — the ONE explicit cancel/interrupt priority table
## for weapon x movement actions (Patrick 2026-12-21: unify before
## shotgun/sniper/LMG actions land, so no new class wires its
## reload/ADS/fire cancels ad hoc the way AK/MP5/pistol grew).
##
## Two systems, one table:
##  - BODY states (death/mantle/dive/slide/prone/sprint/...) keep
##    WZAnimationProfile.PRIORITY / can_interrupt as their order —
##    this table CALLS it, it does not fork it.
##  - WEAPON actions (reload/melee/grenade/swap/fire/ads/inspect)
##    get priorities on the same scale plus an explicit CANCELS
##    matrix, because priority alone cannot express the shipped
##    rules (melee MASKS reload without cancelling it, slide+ADS
##    and slide+fire are legal, regular sprint+reload is legal but
##    tac sprint cancels reload, inspect loses to everything).
##
## How production uses it: PlayerCombat builds the active-action
## list, calls resolve(new_action, active), and if allowed applies
## exactly the returned cancels. New weapon classes add NO cancel
## logic of their own — they inherit this table; a genuinely unique
## mechanic (pump/bolt/belt) is a reload OneShot, not a new rule.
class_name ActionCancel
extends RefCounted

## Same scale as WZAnimationProfile.PRIORITY (death 100 ...
## locomotion 20, upper_body_action 10). Weapon actions sit in the
## upper-body band, ordered by how hard they claim the hands.
const PRIORITY := {
	"death": 100,
	"mantle": 90,
	"ladder": 90,
	"dive": 85,
	"slide": 80,
	"prone_transition": 75,
	"jump_land": 70,
	"jump_air": 65,
	"tac_sprint": 58,
	"sprint": 55,
	"sprint_transition": 55,
	"crouch_transition": 50,
	"melee": 46,
	"grenade": 44,
	"swap": 42,
	"reload": 40,
	"pump": 39,
	"fire": 38,
	"ads": 36,
	"inspect": 30,
	"locomotion": 20,
	"upper_body_action": 10,
}

## CANCELS[new] = active actions the new action interrupts.
## Anything not listed COEXISTS (masked/layered), it is not a bug:
## melee over reload, reload in slide, ADS in slide, grenade cook
## over reload, fire during melee recovery all stay legal.
const CANCELS := {
	# Out of the fight / hands on geometry: everything weapon dies.
	"death": ["reload", "inspect", "ads", "melee", "grenade", "fire", "pump"],
	"mantle": ["reload", "inspect", "ads", "melee", "grenade", "fire", "pump"],
	"ladder": ["reload", "inspect", "ads", "melee", "grenade", "fire", "pump"],
	"dive": ["inspect", "ads"],
	# Slide is a firing platform (Patrick): cancels inspect only.
	"slide": ["inspect"],
	"prone_transition": ["inspect"],
	# Tac sprint is the sprint-cancel (§3): reload + ADS + inspect.
	# Regular sprint lowers the gun: fire + inspect die, reload lives.
	"tac_sprint": ["reload", "inspect", "ads", "fire", "pump"],
	"sprint": ["inspect", "fire"],
	# Weapon actions. Swap is the hard reset (YY included).
	"swap": ["reload", "inspect", "ads", "fire", "grenade", "melee", "pump"], # +cook/pending-melee (mech-oneshot)
	"melee": ["inspect", "pump"],
	"grenade": ["inspect"],
	"reload": ["inspect", "fire", "melee", "pump"], # +burst/pending-melee (mech-oneshot)
	"fire": ["inspect"],
	"ads": ["inspect"],
	# Inspect cancels nothing; it is cancelled by everything above.
	"inspect": [],
	# Pump rack (pump shotgun cycle): starts only off a shot, so
	# nothing starts it through the table; listed so fire/inspect
	# block on it and swap/melee/reload/tac cancel it (above).
	"pump": ["inspect"],
}

## BLOCKED_BY[new] = active actions that prevent the new action
## from starting at all (it does not cancel them, it waits/fails).
const BLOCKED_BY := {
	"inspect": ["ads", "reload", "swap", "melee", "grenade", "pump",
		"sprint", "tac_sprint", "slide", "mantle", "ladder", "death", "dive"],
	"fire": ["reload", "swap", "sprint", "tac_sprint", "pump",
		"mantle", "ladder", "death"],
	"reload": ["reload", "swap", "mantle", "ladder", "death", "tac_sprint"], # tac refuses start (mech-oneshot)
	"swap": ["mantle", "ladder", "death"],
	"melee": ["mantle", "ladder", "death"],
	"grenade": ["mantle", "ladder", "death", "grenade"], # instant throw refused while cooking (mech-oneshot)
	"ads": ["swap", "tac_sprint", "mantle", "ladder", "death"],
	"pump": ["reload", "swap", "melee", "mantle", "ladder", "death"],
}

static func priority_of(action: String) -> int:
	if PRIORITY.has(action):
		return int(PRIORITY[action])
	return WZAnimationProfile.priority_of(action)

## Body-vs-body still answers through the WZ profile (the table
## that shipped tested but uncalled); weapon actions use CANCELS.
const WEAPON_ACTIONS := ["reload", "melee", "grenade", "swap",
	"fire", "ads", "inspect", "pump"]

static func can_interrupt(active_action: String, new_action: String) -> bool:
	if active_action in WEAPON_ACTIONS and CANCELS.has(new_action):
		return (CANCELS[new_action] as Array).has(active_action)
	return WZAnimationProfile.can_interrupt(active_action, new_action)

## The production query. Returns {allowed: bool, cancels: Array}.
## cancels is the subset of `active` the new action interrupts;
## allowed=false when an active action blocks the new one.
static func resolve(new_action: String, active: Array) -> Dictionary:
	var blocked: Array = BLOCKED_BY.get(new_action, [])
	for a in active:
		if blocked.has(a):
			return {"allowed": false, "cancels": []}
	var cancels: Array = []
	var table: Array = CANCELS.get(new_action, [])
	for a in active:
		if table.has(a) and not cancels.has(a):
			cancels.append(a)
	return {"allowed": true, "cancels": cancels}
