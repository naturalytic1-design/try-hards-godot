## OneShot cancel priority table (explicit, 2026-12-20).
##
## Before this file the cancel rules lived implicitly in three
## layers that did not always agree: PlayerCombat (authoritative
## gameplay state/timers), CodVmVariant (viewmodel AnimState) and
## CharacterAnimation (body OneShot chain order). This table is
## now the single statement of the rules; combat consults it at
## every starter, and the presentation layers follow it (see
## docs/oneshot-cancel-priority.md for the full matrix + gaps).
##
## Reading: verdict(incoming, active) — what happens to the
## ACTIVE action when INCOMING starts.
##   CANCELS  active ends now (state/timer/presentation cleared;
##            cooldowns are NOT refunded, e.g. melee timer)
##   MASKS    incoming plays over active; active timer/schedule
##            keeps running underneath (§3 melee over reload)
##   BLOCKED  incoming is refused while active runs
##   COEXISTS both run; neither owns the other's presentation
##   RESTARTS same action re-triggers (YY swap)
##
## SWARM MERGE NOTE (2026-12-20): production authority is
## ActionCancel (scripts/action_cancel.gd, Patrick 2026-12-21
## unification); this matrix remains the presentation/verdict
## documentation and its combat rules were folded into that
## table (swap cancels cook/pending-melee, reload refused in
## tac-sprint + cancels burst/pending-melee, dive cancels
## inspect). Do not wire starters to both tables.
##
## Locked rules this encodes: combat §3 reload is interrupted
## only by swap / tac-sprint / mantle-ladder lock / death —
## melee and grenade MASK it, slide/dive mask it, fire is
## BLOCKED by it. §4 fire cancels inspect; inspect is the
## lowest priority and is refused during any other action.
class_name OneShotPriority
extends RefCounted

enum Action {
	INSPECT, FIRE, RELOAD, MELEE, GRENADE, SWAP,
	SLIDE, DIVE, TAC_SPRINT, MANTLE, DEATH,
}

enum Verdict { CANCELS, MASKS, BLOCKED, COEXISTS, RESTARTS }

const ACTION_NAMES := [
	"inspect", "fire", "reload", "melee", "grenade", "swap",
	"slide", "dive", "tac_sprint", "mantle", "death",
]

## Priority rank (higher wins presentation). Ranks alone do NOT
## decide every pair — the matrix below does (e.g. melee ranks
## above reload yet only MASKS it, per §3). Rank is the
## tie-break/documentation of who owns the gun/body visually.
const RANK := {
	Action.DEATH: 100,
	Action.MANTLE: 90, # mantle/ladder/downed hands-lock
	Action.TAC_SPRINT: 85,
	Action.SWAP: 80,
	Action.DIVE: 70,
	Action.SLIDE: 60,
	Action.MELEE: 50,
	Action.GRENADE: 50,
	Action.RELOAD: 40,
	Action.FIRE: 30,
	Action.INSPECT: 10,
}

# Shorthands so the matrix stays readable as a table.
const X := Verdict.CANCELS
const M := Verdict.MASKS
const B := Verdict.BLOCKED
const C := Verdict.COEXISTS
const R := Verdict.RESTARTS

## MATRIX[incoming][active], columns in Action enum order:
##        INSPECT FIRE RELOAD MELEE GRENADE SWAP SLIDE DIVE TAC_SPR MANTLE DEATH
const MATRIX := [
	# INSPECT: refused during any action (§4); lowest priority.
	[B, B, B, B, B, B, B, B, B, B, B],
	# FIRE: cancels inspect (§4) and the melee overlay; blocked
	# by reload/swap/tac-sprint/mantle; legal in slide/dive.
	[X, C, B, X, C, B, C, C, B, B, B],
	# RELOAD: cancels inspect/burst/melee presentation; blocked
	# by swap/tac-sprint/mantle; legal in slide/dive, under cook.
	[X, X, B, X, C, B, C, C, B, B, B],
	# MELEE: cancels inspect; MASKS reload (§3) and swap draw.
	[X, C, M, B, C, M, C, C, C, B, B],
	# GRENADE (cook start / throw): cancels inspect; MASKS
	# reload (§3) and swap; blocked by mantle lock/death.
	[X, C, M, C, B, M, C, C, C, B, B],
	# SWAP: cancels inspect/fire-burst/reload/melee/cook;
	# YY re-swap RESTARTS; legal in slide/dive/tac-sprint.
	[X, X, X, X, X, R, C, C, C, B, B],
	# SLIDE: cancels inspect and tac-sprint; MASKS reload
	# (slide-reload keeps its schedule under the full-body clip).
	[X, C, M, C, C, C, B, B, X, B, B],
	# DIVE: cancels inspect, tac-sprint and the slide it dives
	# out of; MASKS reload like slide.
	[X, C, M, C, C, C, X, B, X, B, B],
	# TAC_SPRINT: sprint-cancels reload (§3) and inspect;
	# slide-cancel on a fresh sprint press.
	[X, X, X, C, C, C, X, B, B, B, B],
	# MANTLE (mantle/ladder/downed lock): hands leave the gun —
	# cancels inspect/reload/cook/burst; a swap already in
	# flight only MASKS (the gun already changed hands).
	[X, X, X, X, X, M, X, X, X, B, B],
	# DEATH: cancels everything.
	[X, X, X, X, X, X, X, X, X, X, B],
]


static func verdict(incoming: int, active: int) -> int:
	if incoming < 0 or incoming >= MATRIX.size():
		return Verdict.BLOCKED
	var row: Array = MATRIX[incoming]
	if active < 0 or active >= row.size():
		return Verdict.BLOCKED
	return int(row[active])


static func cancels(incoming: int, active: int) -> bool:
	return verdict(incoming, active) == Verdict.CANCELS


static func masks(incoming: int, active: int) -> bool:
	return verdict(incoming, active) == Verdict.MASKS


static func blocked_by(incoming: int, active: int) -> bool:
	return verdict(incoming, active) == Verdict.BLOCKED


## True when any action in `active_actions` refuses `incoming`.
static func is_blocked(incoming: int, active_actions: Array) -> bool:
	for active in active_actions:
		if blocked_by(incoming, int(active)):
			return true
	return false


## The subset of `active_actions` that `incoming` cancels.
static func cancelled_by(incoming: int, active_actions: Array) -> Array:
	var out: Array = []
	for active in active_actions:
		if cancels(incoming, int(active)):
			out.append(int(active))
	return out


static func rank(action: int) -> int:
	return int(RANK.get(action, 0))


static func action_name(action: int) -> String:
	if action < 0 or action >= ACTION_NAMES.size():
		return "?"
	return ACTION_NAMES[action]


static func verdict_name(v: int) -> String:
	return Verdict.keys()[v] if v >= 0 and v < Verdict.size() else "?"
