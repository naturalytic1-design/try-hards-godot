# OneShot cancel priority table (2026-12-20)

Single statement of the cancel rules for reload / inspect / melee /
grenade / swap / slide / dive (+ fire, tac-sprint, mantle lock,
death). Code: `scripts/oneshot_priority.gd` (`OneShotPriority`,
pure/static). Combat (`player_combat.gd`) is the authority and
consults the table at every starter via `_oneshot_blocked()` /
`_apply_oneshot_cancels()`; the viewmodel (`cod_vm_variant.gd`) and
body (`character_animation.gd`) presentation layers follow the same
verdicts.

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

death 100 > mantle/ladder lock 90 > tac-sprint 85 > swap 80 >
dive 70 > slide 60 > melee 50 = grenade 50 > reload 40 > fire 30 >
inspect 10. Rank alone does not decide every pair — the matrix does
(melee ranks above reload yet only masks it, per §3).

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

## Audit findings fixed by this change

1. **Inspect ran under sprint/slide/dive** — nothing cancelled it;
   the body full-body clip masked it and the timer kept running.
   Now combat's movement poll cancels inspect on sprint/tac/slide/
   dive, and `start_inspect` is refused during melee/cook/slide/
   dive/sprint (table BLOCKED row).
2. **Cook did not cancel inspect until throw** — `start_cook` now
   applies the grenade row (cancels inspect at pin-pull).
3. **Swap did not cancel a cook** — the fuse kept burning across the
   swap and release threw with the new gun. Swap now cancels cook.
4. **Mantle/ladder lock left cook/burst/pending-melee alive** — the
   lock poll now applies the mantle row. `throw_grenade` also
   refuses during the lock and during a cook already in hand.
5. **Reload could start in tac-sprint** and was cancelled a frame
   later by the sprint poll — now refused at the starter (same
   outcome, no one-frame reload).
6. **VM melee during swap stomped `AnimState.SWAP` to MELEE**, so
   `swap_finished` could no longer settle the draw to IDLE. Melee
   now masks swap exactly like it masks reload.
7. **Body knife/grenade OneShots masked swap/reload arms** — they
   sit outside Swap/Reload in the chain and nothing faded them.
   `_cancel_action_shots()` now fades them on swap/reload/death;
   death also cancels a draw in flight.

## Known gaps (not changed here)

- **No viewmodel grenade presentation**: grenade has a body OneShot
  and combat state, but `CodVmVariant` has no grenade state/clip —
  the throw is invisible in first person beyond inspect cancelling.
  Needs a real clip/offset, not a placeholder.
- **VM `play_*` direct calls force-interrupt** (e.g. VM
  `play_inspect` interrupts a reload) while combat refuses inspect
  during reload. This is deliberate internal-API behaviour locked
  by the approved VM interruption-matrix test
  (`test_vm_centre_protection`); combat gating means players cannot
  reach it. Unifying would break that approved test.
- **Swap during mantle only masks**: the gun already changed hands,
  so the draw timer completes under the climb instead of cancelling.
- **Remote/bot bodies** have no inspect timer; slide/dive masking
  inspect on the body is presentation-only there.
- Legacy `TryHardsViewmodel` keeps its own interruption logic
  (covered by `test_anim_interruption`); it does not consult the
  table. It is not the main viewmodel (CoD variant is).

Tests: `test/test_oneshot_priority.gd` (matrix completeness, locked
§3/§4 cells, combat integration) plus the existing
`test/test_anim_interruption.gd` and VM matrix in
`test/test_vm_centre_protection.gd`.
