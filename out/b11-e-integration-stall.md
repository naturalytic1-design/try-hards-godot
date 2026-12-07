# Integration batch stall — evidence (Stream E, 2026-12-06 23:14 UTC)

- Command: Godot 4.7.2 headless, GUT 9.6.1, `-gdir=res://.gut-batch-e-int`
  (clean dir, only `test_integration_main.gd` symlink — no leftover
  `test_integration_main.gd` from the shared `.gut-batch/`).
- Started 22:57 UTC, killed by Stream E at 23:14 UTC (SIGTERM, `process.kill`).
- Wall time ~17 min; main Godot thread (PID 9456) burned 16:33 CPU, state R
  (running, userspace spin, no I/O wait), 98.8–99.5% CPU the whole time.
- Log `out/b11-e-gut-batch-int.log`: frozen at 187 lines from 22:58 UTC,
  0 `[Failed]` lines. Last lines:
  `[Net] Hosting on port 7777 as 'YOU' (peer 1)` / `[Net] Match stopped`.
- Both tests STARTED (`* test_full_pvp_flow` line 10,
  `* test_net_pvp_wiring` line 119). Neither produced a GUT per-test
  result or a run summary. No junit file was written
  (`out/b11-e-junit-batch-int.xml` does not exist).
- This is the SAME stall point as Stream A's run (killed by SIGTERM after
  ~82 min): the run reaches `net.stop_match()` in `test_net_pvp_wiring`
  (client phase) and then spins. The stall is AFTER the host phase
  (peer join/leave, pvp_kill attribution, killed_by death all ran past
  their asserts with no failure printed) — but with stdout block-buffered
  to file, the exact assert reached cannot be proven from the log.
- Known background: BUILD 10 handoff records the same test's teardown
  hang (bot-template GLB orphans segfault on free) and that a clean GUT
  summary for this one test is unobtainable headless. This run adds:
  the spin happens while the test is still executing, not only at
  teardown, and it reproduces on a quiet VM (load 0.35 at start, no
  other Godot processes).
- Focused batches are green and are the basis for the build:
  batch-b 86/86 (419 asserts), batch-g 66/66 (382 asserts).
- Status: OPEN, not a build blocker (Lead decision). Re-run needs a
  fix or a different harness (e.g. run the two tests in separate
  processes, or a scene probe instead of GUT for this flow).

---

# E2 re-run (Stream E2, 2026-12-07 01:27–01:37 UTC, commit ed732a9)

- Command: Godot 4.7.2 headless, GUT 9.6.1, `-gdir=res://.gut-batch-e-int`
  (clean dir, only `test_integration_main.gd` symlink), `-gtest=test_net_pvp_wiring`
  with `timeout 600`. NOTE: `-gtest` did NOT filter — GUT logged
  `[ERROR]: Could not find script: test_net_pvp_wiring` and ran BOTH tests
  (test_full_pvp_flow first, then test_net_pvp_wiring), same as Stream E.
- Killed by `timeout` (exit 124) after 600 s; no Godot process remained.
- VM was quiet at start (load 1.37, 0 other Godot processes).
- Log `out/b11-e2-gut-batch-int.log`: 208 lines, 0 `[Failed]`, last lines
  `[Net] Hosting on port 7777 as 'YOU' (peer 1)` / `[Net] Match stopped`
  — the SAME stall point as Stream A (82 min) and Stream E (17 min).
  No junit file written (`out/b11-e2-junit-batch-int.xml` does not exist).
- test_full_pvp_flow DID complete its run (orphan report "28 Orphans" at
  line 117, then `* test_net_pvp_wiring` started at line 130); the stall
  is inside test_net_pvp_wiring, after `net.stop_match()` in the client
  phase — third reproduction at the same point.
- Status: OPEN, not a build blocker (Lead decision, carried from Stream E).
