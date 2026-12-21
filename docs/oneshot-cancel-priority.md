# OneShot cancel priority table

Single statement of the cancel rules for reload / inspect / melee /
grenade / swap / slide / dive (+ fire, ADS, tac-sprint, mantle/
ladder lock, death). Code: `scripts/action_cancel.gd`
(`ActionCancel`, the one explicit table) with
`scripts/oneshot_priority.gd` (`OneShotPriority`) answering the
presentation verdicts. Combat (`player_combat.gd`) is the authority:
entry points call `ActionCancel.resolve(new_action, active)` and
apply exactly the returned cancels — no weapon class wires its own
cancel logic, so shotgun/sniper/LMG inherit the table (a unique
mechanic is a reload OneShot, not a new rule). Body states keep
`WZAnimationProfile.PRIORITY` / `can_interrupt` as their order;
the table calls it, it does not fork it. The viewmodel
(`cod_vm_variant.gd`) and body (`character_animation.gd`)
presentation layers follow the same verdicts. FPV states derive
from the procedural pose system (`scripts/weapon_pose_system.gd`);
OneShots layer over that base.

## Verdicts

`verdict(incoming, active)` — what happens to the **active** action
when **incoming** starts:

- **CANCELS** — active ends now (state/timer/presentation cleared;
  cooldowns are not refunded, e.g. the melee timer).
- **MASKS** — incoming plays over active; active keeps its schedule
  underneath (combat §3: melee/grenade over reload).
- **BLOCKED** — incoming is refused while active runs.
- **COEXISTS** — both run; neither owns the other's presentation.
- **RESTARTS** — same action re-triggers (YY swap).

## Priority ranks (presentation ownership)

death 100 > mantle/ladder 90 > dive 85 > slide 80 >
prone transition 75 > jump land 70 > jump air 65 > tac-sprint 58 >
sprint 55 > crouch transition 50 > melee 46 > grenade 44 >
swap 42 > reload 40 > fire 38 > ADS 36 > inspect 30 >
locomotion 20 > upper-body action 10. Rank alone does not decide
every pair — the matrix does (melee ranks above reload yet only
masks it, per §3).

## Matrix (row = incoming, column = active)

| incoming \ active | inspect | fire | reload | melee | grenade | swap | slide | dive | tac-sprint | mantle | death |
|---|---|---|---|---|---|---|---|---|---|---|---|
| inspect | BLOCKED | BLOCKED | BLOCKED | BLOCKED | BLOCKED | BLOCKED | BLOCKED | BLOCKED | BLOCKED | BLOCKED | BLOCKED |
| fire | CANCELS | COEXISTS | BLOCKED | CANCELS | COEXISTS | BLOCKED | COEXISTS | COEXISTS | BLOCKED | BLOCKED | BLOCKED |
| reload | CANCELS | CANCELS | BLOCKED | CANCELS | COEXISTS | BLOCKED | COEXISTS | COEXISTS | BLOCKED | BLOCKED | BLOCKED |
| melee | CANCELS | COEXISTS | MASKS | BLOCKED | COEXISTS | MASKS | COEXISTS | COEXISTS | COEXISTS | BLOCKED | BLOCKED |
| grenade | CANCELS | COEXISTS | MASKS | COEXISTS | BLOCKED | MASKS | COEXISTS | COEXISTS | COEXISTS | BLOCKED | BLOCKED |
| swap | CANCELS | CANCELS | CANCELS | CANCELS | CANCELS | RESTARTS | COEXISTS | COEXISTS | COEXISTS | BLOCKED | BLOCKED |
| slide | CANCELS | COEXISTS | MASKS | COEXISTS | COEXISTS | COEXISTS | BLOCKED | BLOCKED | CANCELS | BLOCKED | BLOCKED |
| dive | CANCELS | COEXISTS | MASKS | COEXISTS | COEXISTS | COEXISTS | CANCELS | BLOCKED | CANCELS | BLOCKED | BLOCKED |
| tac-sprint | CANCELS | CANCELS | CANCELS | COEXISTS | COEXISTS | COEXISTS | CANCELS | BLOCKED | BLOCKED | BLOCKED | BLOCKED |
| mantle | CANCELS | CANCELS | CANCELS | CANCELS | CANCELS | MASKS | CANCELS | CANCELS | CANCELS | BLOCKED | BLOCKED |
| death | CANCELS | CANCELS | CANCELS | CANCELS | CANCELS | CANCELS | CANCELS | CANCELS | CANCELS | CANCELS | BLOCKED |

Locked rules encoded: §3 reload interrupted only by swap /
tac-sprint / mantle-ladder lock / death; §4 fire cancels inspect,
inspect refused during any action. Normal (non-tac) sprint behaves
like tac-sprint for inspect only — sprint+reload stays legal.

Tests: `test/test_action_cancel.gd`, `test/test_oneshot_priority.gd`
(matrix completeness, locked §3/§4 cells, combat integration),
`test/test_anim_interruption.gd` and the VM matrix in
`test/test_vm_centre_protection.gd`.
