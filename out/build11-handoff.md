# BUILD 11 — Verify & Ship handover (FINAL — Stream E2, 2026-12-07)

> Final at commit 642e388. Supersedes the Stream E draft (470aa71) and the
> pre-gripfix build. GUT green, APK built + verified, Limrun verified
> including a PLAY AGAIN fix found and proven on-device. One item needs
> Patrick's approval: the Drive anyone-with-link permission (see below).

## Rig decision (Patrick's words, via Lead)
- The 72-joint rig source of truth is now the **UAL 65-joint rig** for the
  animations. The game uses the 65-joint UAL skeleton / CC0 Quaternius
  animations for the third-person body states, replacing the 72-joint
  Cinevva Mixamo rig.
- `viewmodel_arms.gd` is still Cinevva, blocked on the rifle ADS retarget.
- Left hand bunched at the pistol grip, not the foregrip, in aim/fire —
  Patrick's verdict on the blended reel ("the gun wasn't properly in
  hand"). Stream H fixed the grip in the game tree
  (`character_animation.gd` fix-clip generation + rifle prop attachment);
  the fix IS in this APK. The shipped reel still shows the pre-fix grip
  (see Showcase) — whether it is re-rendered is a Lead call, not made here.

## GUT — focused batches GREEN at final commit 642e388 (351 tests, 2083 asserts)
- Batch B (`.gut-batch-b`: test_anim, test_blend_engine, test_logic):
  **86/86, 429 asserts, exit 0.** Log `out/b11-e2-gut-batch-b2.log`,
  junit `out/b11-e2-junit-batch-b2.xml` (re-run at 642e388 after the
  PLAY AGAIN fix; identical totals to the first run).
- Batch G (`.gut-batch-g`): **66/66, 392 asserts, exit 0.**
  Log `out/b11-e2-gut-batch-g.log`, junit `out/b11-e2-junit-batch-g.xml`.
- Batch H (`.gut-batch-h`): **70/70, 461 asserts, exit 0.**
  Log `out/b11-e2-gut-batch-h.log`, junit `out/b11-e2-junit-batch-h.xml`.
- Batch J (`.gut-batch-j`): **50/50, 271 asserts, exit 0.**
  Log `out/b11-e2-gut-batch-j.log`, junit `out/b11-e2-junit-batch-j.xml`.
- Batch K (`.gut-batch-k`): **63/63, 428 asserts, exit 0.**
  Log `out/b11-e2-gut-batch-k.log`, junit `out/b11-e2-junit-batch-k.xml`.
- Batch VM (`.gut-batch-vm`, test_viewmodel_states): **15/15, 96 asserts,
  exit 0.** Log `out/b11-e2-gut-batch-vm.log`, junit
  `out/b11-e2-junit-batch-vm.xml`.
- Batch PA (`.gut-batch-pa`, new PLAY AGAIN regression test):
  **1/1, 6 asserts, exit 0.** Log `out/b11-e2-gut-batch-pa2.log`,
  junit `out/b11-e2-junit-batch-pa2.xml`.
- Two test-timing fixes (commit ed732a9), both pre-existing failures,
  both fixed in the TEST with a comment, not by weakening the game:
  - `test/test_anim.gd:170` `test_death_falls_and_holds`: Stream J's
    clip-played respawn waits for the 1.53 s LayToIdle get-up clip; the
    test waited only 10 frames (~0.17 s) and expected Alive. Now asserts
    Respawn at 10 frames, then Alive after 120 more frames. Verified by
    Stream K via git stash to fail identically on unmodified fe1eb08.
  - `test/test_slide.gd` `test_slide_cancel_pushes_up`: pelvis 0.80 vs
    threshold >0.8 — the exit clip (0.50 s) + 0.25 s fadeout is exactly
    45 frames, so the test sampled the exact end of the fade. Wait
    45 -> 60 frames (matching the sibling phase test). The max-step
    gradual-rise assertion still guards against pops.
- Headless GUT ran WITHOUT `-d` throughout: a pre-existing AudioManager
  compile error in `scripts/player_combat.gd:142` breaks runs with `-d`
  (debugger prompt hangs). Untouched — it does not block the APK build.
- Integration batch (`test_integration_main.gd`, clean dir
  `.gut-batch-e-int`): **STALLED a third time, killed, NO RESULT.**
  Bounded clean re-run 2026-12-07 01:27–01:37 UTC at commit ed732a9,
  `timeout 600`, exit 124. VM quiet at start (load 1.37, 0 other Godot
  processes). Log `out/b11-e2-gut-batch-int.log`: 208 lines, 0 `[Failed]`,
  last lines "Hosting on port 7777" / "Match stopped" — the same stall
  point as Stream A's 82-min run and Stream E's 17-min run. No junit
  file written. Note: `-gtest=test_net_pvp_wiring` did NOT filter — GUT
  logged "Could not find script: test_net_pvp_wiring" and ran BOTH tests;
  `test_full_pvp_flow` completed (orphan report "28 Orphans"), so the
  stall is inside `test_net_pvp_wiring` after `net.stop_match()` in the
  client phase. Evidence: `out/b11-e-integration-stall.md` (commit
  9e10824). OPEN ITEM, not a build blocker (Lead decision). Re-run needs
  a fix or a different harness.

## PLAY AGAIN bug — FOUND on the emulator, FIXED, PROVEN on-device (commit 642e388)
- Symptom (pre-fix APK, commit 2b861c3): matches started via PLAY AGAIN
  ran with ZERO bots and the player kept the previous match's position.
  Matches 3 and 4 both ran their full duration at HEALTH 100 with no
  bot engagement, no bots seen; both opened mid-arena at the keep
  instead of the south spawn. Evidence: `out/build11-gameplay2.mp4`
  (match 2 end + match 3, 39-frame contact sheet shows ~2 min of
  YOU WIN then match 3, no bots) and `out/build11-gameplay3.mp4`
  (552.5 s, match-3 end + match 4).
- Root cause, verified by reading code:
  - `scripts/match_controller.gd:598` `_sync_bot_filler()`: if
    `want == have` it returned early WITHOUT emitting
    `bots_needed_changed`. `bot_count()` counts bot RECORDS in
    `_players`, not live bot nodes; `desired_bot_count()` = 5 − 1 = 4.
  - `_end_match` (`scripts/menu_controller.gd:624`) calls
    `_spawner.reset()` (target_count=0, bots freed, slots cleared) but
    does NOT clear the MatchController roster (only `quit_to_home`
    clears `_players`).
  - So on PLAY AGAIN → `start_match` → `_sync_bot_filler`: want=4,
    have=4 (stale records) → early return, no emit → spawner target
    stays 0 → zero bots spawn. Fresh PLAY from the menu works because
    the roster starts empty (want=4 ≠ have=0 → emits).
  - Second symptom of the same incomplete rematch reset: player
    position persisted across PLAY AGAIN — no reposition exists in
    `_end_match` or `_on_play_started`; the player is only placed at
    the spawn `(0.0, 1.2, 27.0)` at build time (`scripts/main.gd:733`).
- Fix (commit 642e388, minimal, two places):
  - `match_controller.gd::_sync_bot_filler`: the early return on
    want==have is REMOVED — `bots_needed_changed` now fires on every
    `start_match`. Re-emitting the same count is a no-op for the
    spawner when it is already at target, so join/leave paths are safe.
  - `main.gd::_on_play_started`: reposition the player to the south
    spawn `(0.0, 1.2, 27.0)`, rotation zero, velocity zero, view-rig
    yaw zero on every match start (no-op on first PLAY; solo/demo path
    only — the net flow never emits `play_started`).
- Regression test `test/test_play_again_bots.gd` (lightweight: real
  MatchController + BotSpawner wired as main.gd wires them, no Main
  scene): PLAY → spawner reset (simulating `_end_match`) → PLAY AGAIN,
  asserts spawner target 4 → 0 → 4. PROVEN to catch the bug: with the
  fix stashed it fails `[0] expected to equal [4]` (log
  `out/b11-e2-gut-batch-pa-nofix.log`); with the fix it passes 1/1.
- Emulator proof on the FINAL APK (commit 642e388, instance below):
  - Fresh PLAY: HUD live, timer 4:49, spawn view (`out/b11-fix-hud.png`);
    after walking forward HEALTH 100 → 90 (`out/b11-fix-walk1.png`).
  - Match ended on YOU WIN (BOT-1..BOT-4 listed, `out/b11-fix-wait1.png`).
  - PLAY AGAIN: rematch opened at the SOUTH SPAWN view, timer 4:43,
    HEALTH 100, KILLS/DEATHS reset (`out/b11-fix-again1.png`) — vs the
    pre-fix rematches opening mid-arena at the keep.
  - After walking north in the rematch: HEALTH 100 → 35
    (`out/b11-fix-again3.png`, timer 2:58). Bots engage in the rematch.
    The fix works on-device.
- Test coverage note: `test/test_break_it.gd`
  `test_play_again_spam_restarts_one_match` only asserts state ==
  PLAYING and the results screen hides; the new test is the one that
  covers bot refill on PLAY AGAIN.

## APK — FINAL, SHIP IT (commit 642e388)
- Path: `out/try-hards.apk`
- Size: 82,406,393 bytes; MD5: 887de7ecc8a74001df2f6d12f07bab51
- Commit: 642e388 (branch 100x/pvp-rebuild)
- `tools/build_apk.sh` EXIT 0 — its internal `verify_apk.sh` passed
  (apksigner Verifies, zipalign 0 BAD, arm64-v8a). `tools/planted_case.sh`
  EXIT 0 — PLANTED CASE: PASS. Log `out/b11-e2-build-apk4.log`,
  `out/b11-e2-planted4.log`.
- Known deviation: minSdk 24, not 26 (prebuilt export template; Gradle
  build blocked in sandbox).
- Do NOT ship `out/try-hards-b11-pre-gripfix.apk` (82,402,297 B, MD5
  1f81b1fdf3ab80453f6c3f8e5974211d, built at 3601b05 BEFORE the
  grip/blend/aim fixes). The 2b861c3 APK (MD5
  22d7360763bca37315b9d53277b23b1a) is superseded by this build — it has
  the PLAY AGAIN bug.
- Build history this stream: planted-check clip list was stale Cinevva
  names (commit f31ac84 — updated `tools/check_rig_import.gd` to the
  13 UAL clips the driver actually resolves; BROKEN fails with a named
  error, FIXED passes); menu label was hardcoded "BUILD 10"
  (`scripts/menu_controller.gd:218`, commit 2b861c3 — now "BUILD 11").
- Related open item (do NOT paper over): the driver checks bare
  `"Pistol Reload"` (space) at `scripts/character_animation.gd:1486`,
  but the UAL rig has `"Pistol_Reload"` (underscore), so the Reload
  OneShot is skipped with a warning even though the clip exists.
  BUILD 12 follow-up — fix the lookup in the driver.
- APK size: 82.4 MB vs BUILD 10's 43.9 MB because the UAL libraries are
  now included.

## Showcase video (Stream G reel — frame-checked by Stream E2)
- Path: `out/build11-blended-showcase.mp4`
- 95.8 s, 1280x720 H.264, 20 fps, 7,837,325 B,
  MD5 b80278b1dff37e5da0538a63e6291cf8, commit fe1eb08.
- Frame-check (1 frame per 9 s contact sheet, `out/b11-e2-framecheck/`):
  VERDICT — NOT BROKEN, no re-render. Labels legible (JOG→SPRINT,
  CROUCH WALK, NINJA JUMP, AIM→IDLE, LAND→RUN, HEAVY HIT - KNOCKBACK,
  RUN→ROLL (DODGE), OMNI SLIDE EXIT→SPRINT, OMNI SLIDE BACKWARDS,
  OMNI 360 FLOW - BACK TO SPRINT); UAL yellow mannequin with rifle
  throughout. Note: the reel shows the PRE-FIX grip Patrick flagged
  (both hands bunched at the pistol grip in FIRE) — the grip fix is a
  game-tree fix by Stream H and IS in the APK; re-rendering the reel
  is a Lead call.

## Limrun verify — FINAL APK, instance android_usea_01m972mjy3fpz98yhxve3jt1ss (Android 15)
- Install: `adb install -r ./out/try-hards.apk` → Success (reinstall
  over the pre-fix build). Launch via `lim android launch-app
  --detach`; "Got it" dialog dismissed at (1141, 333).
- Verified: menu TRY HARDS + 5 buttons (PLAY/LOADOUT/HOST MATCH/JOIN
  MATCH/SETTINGS) + BUILD 11 label (`out/b11-menu.png`); HUD live
  (KILLS/DEATHS, HEALTH 100 + stamina, 4:5x timer, SLIDE/JUMP/FIRE/
  KNIFE/CROUCH/ADS/RELOAD/SWAP/NADES, AK • AUTO 30, viewmodel rifle)
  (`out/b11-hud.png`, `out/b11-hud2.png`, `out/b11-fix-hud.png`).
- Renderer proof from `out/b11-logcat2.txt` (logcat started before a
  fresh launch): `renderer: gl_compatibility (ProjectSettings)`,
  `OpenGL API OpenGL ES 3.2 Mesa 25.2.0 - Compatibility`, Godot 4.7.2,
  **0 occurrences of "Forward+"**. Also: "Adaptive quality: avg 30 fps
  < 45, graphics stepped down to 0 (session only, not saved)"; HITCH
  warnings ~1/s while PLAYING (`menu_controller.gd:692`, only when fps
  >= 20 and frame > 25 ms).
- Match flow verified end to end: fresh PLAY → walk → bots engage
  (HEALTH 100 → 90) → YOU WIN end screen with scoreboard (YOU,
  BOT-1..BOT-4, kills/deaths, DEATHS / ACCURACY line, PLAY AGAIN /
  HOME) → PLAY AGAIN → spawn + bots engage again (HEALTH 100 → 35).
  See the PLAY AGAIN section above for the full evidence.
- Bots: engagement PROVEN by health drops in the fresh match and in
  the PLAY AGAIN rematch. Bots NOT clearly confirmed visually as the
  UAL rig at close range — across all matches (~30 min of play) no bot
  was ever clearly visible in a screenshot or recording frame; they
  hold far north until the player crosses z=20 (`BotController._holding`,
  `scripts/bot_spawner.gd` Round-6 F2 comment) — standing still sees an
  empty courtyard by design. Best visual evidence: a distant yellow
  humanoid figure by a blue barrel in `out/b11-fix-again3.png`, cropped
  in `out/b11-e2-gamecheck/fix-fig3.png` (small, consistent with the
  yellow UAL mannequin, not a close-up proof). A yellow sliver in
  `out/b11-m3-walk3.png`/`walk4.png` turned out on crop to be a yellow
  crate, not a bot.
- Emulator input limits (all observed): `lim android tap` is a quick
  tap — cannot hold FIRE (10 FIRE taps left ammo at 30) or hold the
  joystick (taps deflect the knob but the player barely moves).
  `lim android scroll up` at the joystick (268, 588) walks the player
  forward; `scroll left/right` at (1200, 360) turns the camera but also
  pitches it down; `scroll up` re-levels pitch. Pause-button tap did
  not pause. Game time runs slower than wall time on the emulator
  (~3x: a 5:00 match took ~13 min wall).
- Gameplay videos (all in `out/`):
  - `build11-gameplay-fixed.mp4` — FINAL-build gameplay, 454.8 s,
    808x360, 62,294,506 B, MD5 4213ba443f0dfa68447a7009dedaa1fd:
    fresh PLAY + walk + HEALTH 90, match end, PLAY AGAIN + spawn +
    HEALTH 35. The second handover video.
  - `build11-gameplay3.mp4` — PRE-FIX evidence, 552.5 s, 75,731,143 B,
    MD5 5ccae3e91d09196d03c9ececef23298a: match-3 end screen + match 4
    (PLAY AGAIN, no bots, HEALTH 100 throughout).
  - `build11-gameplay2.mp4` — 387.2 s, 52,996,694 B: match-2 end +
    match 3 (pre-fix PLAY AGAIN, no bots).
  - `build11-gameplay.mp4` — 209.5 s, 28,559,678 B: match 2 (fresh
    PLAY, bots engaged, HEALTH 100 → 85).
  - `build11-gameplay-raw.mp4` — 116.7 s, 15,799,196 B: match 1.

## Drive upload — UPLOADED, but NOT yet anyone-with-link (needs approval)
- NEW file (BUILD 10's file untouched): `try-hards-build11.apk`
- File ID: `1_Sl8pIYS8XhsftGb_hPNDmc4A6i7d95w`
- Link: https://drive.google.com/file/d/1_Sl8pIYS8XhsftGb_hPNDmc4A6i7d95w/view?usp=drivesdk
- Size: 82,406,393 bytes; MD5: 887de7ecc8a74001df2f6d12f07bab51
  (confirmed by `drive files get` — matches the local APK exactly).
- **NOT YET SHARED: `shared: false`.** The anyone/reader permission
  step was NOT performed: the approval card for
  `drive permissions create` (approval
  `connector-attempt-539adcf233dcc3714ff48e57610d4c989dffab84223bea7ee3157038afd20b71`)
  timed out unanswered, and the instruction is not to retry it without
  being asked. The card may remain available for future work — the
  permission still needs Patrick's (or the Lead's) approval to make the
  link anyone-with-link. Until then the file is private to
  naturalytic1@gmail.com. Upload log `out/b11-e2-drive-upload.log`,
  permission log `out/b11-e2-drive-perm.log`, confirm log
  `out/b11-e2-drive-get.log`.
- BUILD 10 precedent (untouched): file `1fxPyxqOL_CbG1E38Yf7YviqsL1qPmiyc`
  (`try-hards-build10.apk`, 43,941,241 B, MD5
  2ac95b778db6f0acb191dc75dba9a948, shared: true).

## Carried forward (honest limits — do NOT claim otherwise)
- Integration batch stalled a third time (open item, evidence in
  `out/b11-e-integration-stall.md`); test_full_pvp_flow teardown hang
  (bot-template GLB orphans).
- minSdk 24 not 26.
- "Pistol Reload" lookup gap (driver checks the spaced name, rig has
  the underscore name) — BUILD 12 follow-up.
- Self-heal cheat vector open (client can set own health via
  `_rpc_report_health`).
- Toughness/scavenger perks have no consumers.
- Two-phone LAN test NEVER run (Patrick's validation — steps: install on
  both phones, Phone 1 HOST MATCH, Phone 2 JOIN MATCH, host START MATCH,
  first to 10 or 5:00 timer).
- S9+ gl_compatibility fix unproven on the real phone.
- Mantle climb-over needs the scripted translation (pose correct,
  translation is movement's).
- No dolphin-dive clip exists anywhere; no backwards clip exists (Walk
  compromise, never fake with reversed forward); no prone-crawl clip.
- No knockback OneShot in the game (FADE_IN_HEAVY is reel-only until
  one lands).
- ADS-walk foot slide: no aim-walk clip exists (BUILD 12 follow-up).
- Locomotion grip is a carry, not a held grip (BUILD 12 follow-up for
  fixed locomotion clips).
- Rifle ADS/reload retarget not done (blocks coupling 8,
  viewmodel_arms.gd still Cinevva).
- FPS Hands reel blocked (needs Patrick's fresh plain-words confirmation
  after the execution-risk flag).
- Bots not clearly confirmed visually as the UAL rig at close range
  (engagement proven by health drops; best visual is the distant
  yellow figure in `out/b11-e2-gamecheck/fix-fig3.png`).

## Handover card
- What passed: GUT 351/351 (2083 asserts) at 642e388; build +
  verify + planted all PASS; final APK 82,406,393 B, MD5
  887de7ecc8a74001df2f6d12f07bab51; Limrun menu/HUD/renderer/match
  flow verified; PLAY AGAIN bug fixed and proven on-device
  (rematch spawns at the south spawn, bots engage HEALTH 100 → 35);
  showcase reel frame-checked NOT BROKEN; Drive file uploaded with
  matching MD5.
- What is still broken: Drive file is NOT anyone-with-link yet
  (`shared: false` — permission approval timed out, needs approval);
  integration batch stalls (open item); "Pistol Reload" lookup gap;
  self-heal cheat vector; perks without consumers.
- What was guessed: nothing in the shipped APK.
- What is NOT yet tested: the live two-phone LAN test; the S9+ launch;
  real-phone frame rate / low-end performance; bots as the UAL rig at
  close range.
- Files: `out/try-hards.apk` (82,406,393 B, MD5
  887de7ecc8a74001df2f6d12f07bab51); Drive
  https://drive.google.com/file/d/1_Sl8pIYS8XhsftGb_hPNDmc4A6i7d95w/view?usp=drivesdk
  (private until the permission is approved); `out/build11-gameplay-fixed.mp4`
  (454.8 s); `out/build11-blended-showcase.mp4`.
- Not yet played by a person.
