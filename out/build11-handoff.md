# BUILD 11 — Verify & Ship handover (DRAFT — Stream E, 2026-12-07 ~00:17 WAT)

> DRAFT STATUS: written while Stream H (grip fix) is still in flight.
> The APK below is the PRE-GRIP-FIX build — DO NOT SHIP IT. Final
> handover, final GUT re-run, final APK, Limrun verify and Drive upload
> happen after H lands. Sections marked PENDING are not done, not faked.

## Rig decision (Patrick's words, via Lead)
- The 72-joint rig source of truth is now the **UAL 65-joint rig** for the
  animations. The game uses the 65-joint UAL skeleton / CC0 Quaternius
  animations for the third-person body states, replacing the 72-joint
  Cinevva Mixamo rig.
- `viewmodel_arms.gd` is still Cinevva, blocked on the rifle ADS retarget.
- Left hand bunched at the pistol grip, not the foregrip, in aim/fire —
  Patrick's verdict on the blended reel ("the gun wasn't properly in
  hand"). Stream H is fixing the grip in the game tree
  (`character_animation.gd` fix-clip generation + rifle prop attachment).

## GUT — focused batches GREEN at commit 3601b05
- Batch B (`.gut-batch-b`: test_anim, test_blend_engine, test_logic):
  **86/86, 419 asserts, exit 0.** Log `out/b11-e-gut-batch-b.log`,
  junit `out/b11-e-junit-batch-b.xml`.
- Batch G (`.gut-batch-g`: test_anim, test_blend_engine,
  test_muzzle_direction, test_slide): **66/66, 382 asserts, exit 0.**
  Log `out/b11-e-gut-batch-g.log`, junit `out/b11-e-junit-batch-g.xml`.
- Integration batch (`test_integration_main.gd`, clean dir
  `.gut-batch-e-int`): **STALLED, killed, NO RESULT.** Ran 22:57–23:14 UTC,
  main thread burned 16:33 CPU at ~99% spinning, log frozen at 187 lines
  since 22:58 UTC, 0 `[Failed]`, last lines "Hosting on port 7777" /
  "Match stopped" — the same stall point as Stream A's 82-min run.
  No junit file written. Evidence: `out/b11-e-integration-stall.md`.
  OPEN ITEM, not a build blocker (Lead decision). Re-run needs a fix or a
  different harness.
- PENDING: re-run the focused batches at the final HEAD (post-H) and
  confirm green before the APK build. Final GUT-green must be at the
  final HEAD, not 3601b05.

## APK — PRE-GRIP-FIX build only (DO NOT SHIP)
- Path: `out/try-hards-b11-pre-gripfix.apk` (renamed from `out/try-hards.apk`
  so the final build cannot be confused with it)
- Size: 82,402,297 bytes; MD5: 1f81b1fdf3ab80453f6c3f8e5974211d
- Commit: 3601b05 (branch 100x/pvp-rebuild)
- `tools/build_apk.sh` EXIT 0 at 23:15 UTC — the build pipeline works.
  Its internal `verify_apk.sh` passed (apksigner Verifies, zipalign 0 BAD,
  arm64-v8a). `planted_case.sh` NOT run on this build (pointless pre-H).
- Known deviation: minSdk 24, not 26 (prebuilt export template; Gradle
  build blocked in sandbox).
- PENDING: after H lands green — rebuild via `build_apk.sh` →
  `verify_apk.sh` → `planted_case.sh`, all three PASS, then record the
  FINAL APK path/size/MD5/commit here.

## Showcase video (Stream G reel — frame-checked by Stream E)
- Path: `out/build11-blended-showcase.mp4`
- 7,075,394 bytes, 92.3 s, 1280x720 H.264, 20 fps,
  MD5 8dbaf68db9547507a5c2c1cfeefc0ed7, commit 3601b05.
- Stream E frame-check (2026-12-07 ~00:16 WAT, 1 frame per 9 s contact
  sheet): VERDICT — NOT BROKEN, no re-render. Labels legible
  (IDLE→WALK, SLIDE EXIT→RUN, RUN→JUMP, FIRE, CLIMB UP 1m, PRONE→STAND,
  RESPAWN→IDLE, OMNI sections); UAL yellow mannequin with rifle attached
  throughout; muzzle aim level-forward in the FIRE frame; slide reads
  low with one hand down. The reel shows the same pre-fix grip Patrick
  flagged (both hands bunched at the pistol grip in FIRE) — the grip fix
  is a game-tree fix by Stream H; whether the reel is re-rendered after
  H is a Lead call, not made here.
- PENDING: real BUILD 11 gameplay capture on Limrun as a second video,
  if the APK + Limrun run succeeds.

## Limrun verify — PENDING (environment prepped)
- `lim` 0.72.1 works; `lim android list` shows no existing instances.
- ADB at `~/workspace/tools/android-sdk/platform-tools/adb`.
- Planned: `npx -y lim android create --model phone --os-version 15
  --display-name "Try Hards" --install ./out/try-hards.apk
  --inactivity-timeout 1h` → connect → `launch-app --detach` →
  tap "Got it" ~(1141, 333) → verify menu + 5 buttons + BUILD 11 label,
  HUD live, improved animations visible, logcat gl_compatibility /
  OpenGL ES and NEVER "Defaulting to Forward+".

## Drive upload — PENDING (flow prepped, not run)
- Flow verified against the BUILD 10 precedent: file
  `1fxPyxqOL_CbG1E38Yf7YviqsL1qPmiyc` (`try-hards-build10.apk`,
  43,941,241 B, MD5 2ac95b778db6f0acb191dc75dba9a948, shared: true).
- Planned: `hatch_gws_cli drive +upload ./out/try-hards.apk --name
  'try-hards-build11.apk'` (NEW file, never overwrite BUILD 10's) →
  permissions create anyone/reader → `drive files get` confirm
  shared: true → record new file ID + link + size + MD5 here.

## Carried forward (honest limits — do NOT claim otherwise)
- test_full_pvp_flow teardown hang (bot-template GLB orphans segfault
  on free); integration re-run open (see above).
- minSdk 24 not 26.
- Self-heal cheat vector open (client can set own health via
  `_rpc_report_health`).
- Toughness/scavenger perks have no consumers.
- Two-phone LAN test NEVER run (Patrick's validation — steps: install on
  both phones, Phone 1 HOST MATCH, Phone 2 JOIN MATCH, host START MATCH,
  first to 10 or 5:00 timer).
- S9+ gl_compatibility fix unproven on the real phone.
- Mantle climb-over needs the scripted translation (B: pose correct,
  translation is movement's).
- NO game ADS/aim state on UAL yet (G's aimfix/AimFixed exists and is
  tested, but the game tree has no aim node to wire it to).
- Left hand bunched at the pistol grip, not the foregrip, in aim/fire
  — Stream H fixing; this handover's final APK must include the fix.
- Rifle ADS/reload retarget not done (blocks coupling 8,
  viewmodel_arms.gd still Cinevva).
- FPS Hands reel blocked (needs Patrick's fresh plain-words confirmation
  after the execution-risk flag).
- No dolphin-dive clip exists anywhere; no backwards clip exists (Walk
  compromise, never fake with reversed forward).

## Handover card
- What passed: [PENDING — final numbers after H lands]
- What is still broken: [PENDING]
- What was guessed: nothing in the shipped APK. [PENDING — confirm]
- What is NOT yet tested: the live two-phone LAN test; the S9+ launch;
  real-phone frame rate / low-end performance.
- Files: [PENDING — final APK + Drive link + gameplay video]
- Not yet played by a person.
