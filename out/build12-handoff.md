# BUILD 12 — Verify & Ship handover (FINAL — Stream E2, 2026-12-07)

> Final at commit c2bff93. GUT green (561/561), independent judge SHIP,
> APK built + verified, Limrun verified including hands on the gun and
> bots fighting visibly. One item needs Patrick's approval: the Drive
> anyone-with-link permission (see below) — the link does NOT work yet.

## What BUILD 12 fixed (BUILD 11 playtest verdict)
- Hands on the first-person gun (was a floating rifle in every frame).
- World art pass (was flat grey boxes).
- Signature movement: tac-sprint gate + slide-cancel edge trigger.
- Bots fight visibly (were shooting unseen; matches ended 0-0).
- Pistol Reload lookup (spaced name vs UAL `Pistol_Reload`).
- Two playtest reports turned out NOT to be bugs: HUD hitboxes (mis-read
  of FIRE's centre) and PLAY AGAIN (mis-tap in the playtest).

## Judge — SHIP (independent subagent, 2026-12-07 ~17:19 WAT)
- Reviewed the diff cold (base 0c69424 BUILD 11 → HEAD 64b4f37),
  regression checks (gl_compatibility tokens, no new
  FileAccess.file_exists on .gd/.tres, no FPS Hands assets, no
  placeholders), and frame-checked the reel itself (15 frames).
- Verdicts: hands FIXED, hitbox NOT A BUG, movement PARTIAL (tac + ADS
  confirmed, slide code-correct but not captured on-device), world
  FIXED, bots FIXED, PLAY AGAIN FIXED, pistol Reload FIXED.
- No blocking defects. Verdict was "SHIP (subject to GUT green)" —
  GUT is now green (below), so the condition is met.
- Non-blocking notes carried into this handover: draw-call "~100"
  unverified by committed evidence (mesh-count test is the guard);
  17th bot test junit was stale (now covered by the full run);
  `project.godot` silently reformatted in cdb6154 (dropped explicit
  settings = Godot defaults); cosmetic art nits (blank building side
  faces, dark watchtower, pale jersey barriers, dark void beyond the
  map); no player kill in emulator matches.

## GUT — full suite GREEN at final commit c2bff93 (561 tests, 3814 asserts, 0 failing)
- Method: same as BUILD 11 E2 — symlink test files into
  `.gut-b12-<batch>` dirs, headless WITHOUT `-d` (AudioManager compile
  error in `scripts/player_combat.gd:142` breaks runs with `-d`), junit
  per batch. Script `out/b12-e2-run-gut.sh`, run log
  `out/b12-e2-gut-run.log`. (Note: the script's own grand-total parse
  was buggy — it summed per-script testsuite counts as 72. The totals
  here are from the GUT Run Summary lines in each batch log + junit,
  cross-checked.)
- Batch a (test_anim, test_blend_engine, test_logic,
  test_blend_fix_j): **97/97, 505 asserts, exit 0.** Log
  `out/b12-e2-gut-a.log`, junit `out/b12-e2-junit-a.xml`.
- Batch b (movement: test_movement_build11, test_movement_gaps,
  test_movement_phase2, test_slide, test_stream_c_tac_slide): **72/72,
  327 asserts, exit 0.** Log `out/b12-e2-gut-b.log`, junit
  `out/b12-e2-junit-b.xml`.
- Batch c (combat/guns: test_combat_integration, test_gun,
  test_gunsmith, test_gunsmith_wire, test_muzzle_direction,
  test_rifle_grip, test_ads_aim): **85/85, 721 asserts, exit 0.** Log
  `out/b12-e2-gut-c.log`, junit `out/b12-e2-junit-c.xml`.
- Batch d (bots/arena/match: test_bot_engagement, test_arena_pvp,
  test_match_controller, test_play_again_bots, test_round3): **63/63,
  1222 asserts, exit 0.** Log `out/b12-e2-gut-d.log`, junit
  `out/b12-e2-junit-d.xml`. **The 17th bot test
  (`test_last_seen_spent_then_hunts_live_position`) is in this run:
  test_bot_engagement 17/17, 0 failures** (its junit was stale before
  this run).
- Batch e (feel: test_feel_adaptive, test_feel_assist,
  test_feel_damage, test_feel_gyro, test_feel_layout,
  test_feel_sensitivity, test_feel_settings, test_feel_wire): **81/81,
  286 asserts, exit 0.** Log `out/b12-e2-gut-e.log`, junit
  `out/b12-e2-junit-e.xml`.
- Batch f (net/ui/misc: test_net, test_net_adapter, test_join_ip,
  test_launch_renderer, test_ui, test_audio, test_effects,
  test_art_assets, test_break_it, test_remote_rig): first run
  **132/134, 2 failing** — both in test_remote_rig.gd, both STALE
  TESTS (see below). Re-run after the fix (f2): **134/134, 574
  asserts, exit 0.** Log `out/b12-e2-gut-f2.log`, junit
  `out/b12-e2-junit-f2.xml` (134 tests, 0 failures, confirmed by parse).
- Batch g (viewmodel: test_viewmodel_states,
  test_viewmodel_arms_ik): **29/29, 179 asserts, exit 0.** Log
  `out/b12-e2-gut-g.log`, junit `out/b12-e2-junit-g.xml`.
- Batch int (test_integration_main.gd): **STALLED a fourth time,
  killed by `timeout 600`, exit 124, NO RESULT.** Log
  `out/b12-e2-gut-int.log`: 314 lines, 0 `[Failed]`, last lines
  "Hosting on port 7777" / "Match stopped" — the same stall point as
  BUILD 11's three stalls (inside `test_net_pvp_wiring` after
  `net.stop_match()` in the client phase). No junit file written.
  OPEN ITEM, not a build blocker (same Lead decision as BUILD 11).
  Re-run needs a fix or a different harness.
- Two stale-test fixes (commit c2bff93), both pre-existing failures
  from the UAL rig switch, both fixed in the TEST with a comment, not
  by weakening the game (same precedent as BUILD 11 ed732a9):
  - `test/test_remote_rig.gd` bone count 72 → 65: rig source of truth
    switched from the 72-joint Cinevva rig to the 65-joint UAL rig in
    BUILD 11; the test still asserted the old count. Game correct.
  - `test/test_remote_rig.gd` walk step rate 1.0 → 1.59: UAL ladder
    re-measured in c08de96 (Sprint native 3.01, not 4.83), so walk at
    4.8 m/s plays the Sprint clip at 4.8/3.01 ≈ 1.59x — below the
    1.76x leg-blur threshold the old list hit. Walk/sprint differ by
    cadence (same clip, 15% apart); tac is clearly faster. Documented
    in `scripts/character_animation.gd`.
  - Same commit also fixed the stale inline comment at
    `character_animation.gd:1876` (was still claiming the pre-remeasure
    ~0.99 walk rate). Comment-only, no behaviour change.
- GUT run history this stream: the first full-suite attempt was killed
  by a VM/runtime restart ~1 min in (batch a incomplete, no junit —
  safe to restart; second attempt ran to completion).

## APK — FINAL, SHIP IT (commit c2bff93)
- Path: `out/try-hards.apk`
- Size: 83,472,098 bytes; MD5: a47415cec4bf87432d20b65a93701720
- Commit: c2bff93 (branch 100x/pvp-rebuild; HEAD, tracked tree clean)
- `tools/build_apk.sh` EXIT 0 — its internal `verify_apk.sh` passed
  (apksigner Verifies, zipalign 4096 0 BAD, stored .so 0 BAD,
  arm64-v8a only, target 36, landscape, package com.tryhards.game).
  `tools/planted_case.sh` EXIT 0 — PLANTED CASE: PASS (BROKEN fails
  with named error, FIXED passes; assets clean after). Logs
  `out/b12-e2-build-apk.log`, `out/b12-e2-planted.log`.
- Menu label bumped BUILD 11 → BUILD 12 (commit 64b4f37,
  `scripts/menu_controller.gd`) — verified on-device (menu shows
  BUILD 12).
- Known deviation: minSdk 24, not 26 (prebuilt export template;
  Gradle build blocked in sandbox).
- Do NOT ship `out/try-hards-b11-pre-gripfix.apk` or any BUILD 11 APK
  as BUILD 12. The on-disk APK before this build (MD5 b5f951f2...)
  was a pre-label intermediate — superseded by this build.

## Showcase video (Stream H reel — frame-checked by the Lead + the judge)
- Path: `out/build12-blended-showcase.mp4`
- 91.4 s, 1280x720 H.264, 20 fps, 19,694,310 B,
  MD5 f4f605afee270695291a1935b89313ad, commit 4c8f8b0.
- Lead frame-check PASS (all 12 segments viewed at native res):
  both hands grip in every frame, ADS centred on sights, tac gun
  raised, slide canted with camera dipped, Glock two-handed.
- Judge frame-check (15 frames @ 1 per 6 s): hands grip in idle,
  fire, reload, slide, swap, streets, checkpoint, watchtower; no head
  in frame; world reads as a real town. Honest nits: in the sampled
  ADS frame no hand is visible (occluded behind the gun body); in the
  sampled tac frame only the right hand is clearly visible; 1-frame
  muzzle flash and reload mag-drop moment not visible in sampled
  frames; footer text partly obscured by the gun in ADS. Slide shows
  BOTH hands on the gun — that is the game's real behaviour (IK pins
  both hands to the gun in every pose), not a render failure.

## Limrun verify — FINAL APK, instance android_usea_01m98ntcz3esss1638qzw0ecps (Android 15)
- Install: instance created with `--install ./out/try-hards.apk`.
  Launch via `lim android launch-app --detach`; "Got it" dialog
  dismissed at (1141, 333).
- Verified: menu TRY HARDS + 5 buttons (PLAY/LOADOUT/HOST MATCH/JOIN
  MATCH/SETTINGS) + **BUILD 12 label** (`out/b12-menu2.png`); HUD live
  (KILLS/DEATHS, HEALTH 100 + stamina, 4:5x timer, SLIDE/JUMP/FIRE/
  KNIFE/CROUCH/ADS/RELOAD/SWAP/NADES, AK • AUTO 30, viewmodel rifle
  WITH HANDS) (`out/b12-hud1.png`).
- **Hands on the gun — PROVEN on-device in this APK:**
  `out/b12-hands-crop.png` (2x crop of b12-hud1): left hand fingers
  wrapped around the wooden foregrip, right hand on the pistol grip,
  grey sleeve visible. The BUILD 11 floating gun is gone.
- Renderer proof from `out/b12-logcat.txt` (24,072 lines, captured
  after launch): `renderer: gl_compatibility (ProjectSettings)`,
  `renderingDevice: opengl3 (ProjectSettings)`,
  `OpenGL API OpenGL ES 3.2 Mesa 25.2.0 - Compatibility`, Godot 4.7.2,
  **0 occurrences of "Forward+"**.
- **Bots fight visibly — PROVEN on-device in this APK:**
  `out/b12-move1.png`: THREE bots visible in the open plaza (yellow
  humanoid figures with rifles — UAL mannequins, not capsules) while
  HEALTH reads 45 (dropped 100 → 45 from bot fire). `out/b12-aim1.png`:
  player DIED (DEATHS 1) and RESPAWNED at HEALTH 100 — death +
  respawn work on-device.
- Return fire: 3 taps on FIRE at its true centre (1321, 120) →
  ammo 30 → 27 (`out/b12-fire1.png`). FIRE works at its visual
  position.
- Match flow verified end to end: fresh PLAY → walk north → bots
  engage (HEALTH 100 → 45 → death) → respawn → match end **BOT-4
  WINS** with a real scoreboard (BOT-4 1 kill / 0 deaths, YOU 0 / 1,
  DEATHS 1 • ACCURACY 0%) (`out/b12-end1.png`) → PLAY AGAIN → rematch
  opened at the south spawn, timer 4:54, HEALTH 100, KILLS/DEATHS
  0/0, ammo 30 (`out/b12-rematch1.png`). No 0-0 default win this time.
- Tac sprint: NOT re-captured in this session (scroll-based stick
  pushes are too brief to hold max deflection; gun stayed in normal
  carry in `out/b12-tac1.png` / `out/b12-tac2.png`, stamina full).
  Stream C PROVED it on-device with the same movement code
  (commit 8e0b4ca — runs 1/5/7/8, gun raise + stamina drain measured;
  no movement-code change since). Carried as proven-by-C, not
  re-proven here.
- Slide: NOT captured on-device (1 attempt this session + Stream C's
  8 runs / ~25 attempts, zero slides — the scroll swipe cannot hold
  the sprint precondition into the SLIDE tap window). GUT proves the
  code (edge trigger + cancel branch covered in batch b). Still owed
  a human tap to prove live.
- Gameplay video: `out/b12-gameplay.mp4` — 306.7 s, 808x360 H.264 +
  AAC, 41,909,586 B, MD5 dce9cd7a2d1512d21cb642f43af457a8: menu,
  match 1 (bots engage, death, respawn), firing, slide/tac attempts,
  match end, PLAY AGAIN rematch.
- Emulator input limits (all observed): `lim android tap` is a quick
  tap — cannot hold the joystick or FIRE. `lim android scroll up` at
  the joystick (280, 590) walks the player forward but the stick
  recentres; `scroll left/right` at (1200, 360) turns the camera but
  also pitches it; `scroll up` re-levels pitch. No player kill in
  this session (tap-only aiming cannot track a strafing bot) — needs
  a human playtest.

## Drive upload — UPLOADED, but NOT yet anyone-with-link (needs approval)
- NEW file (BUILD 11's file untouched): `try-hards-build12.apk`
- File ID: `1R1kTsoTs98kfFoAtuwf3-4rmtLXadqTK`
- Link: https://drive.google.com/file/d/1R1kTsoTs98kfFoAtuwf3-4rmtLXadqTK/view?usp=drivesdk
- Size: 83,472,098 bytes; MD5: a47415cec4bf87432d20b65a93701720
  (confirmed by `drive files get` — matches the local APK exactly).
- **NOT YET SHARED: `shared: false`.** The anyone/reader permission
  step was NOT performed: the approval card for
  `drive permissions create` (approval
  `connector-attempt-259133db9bd2d0e16e8532dcb483f9f66beaa05dc17942b73258ae2df60f8429`)
  timed out unanswered, and the instruction is not to retry it without
  being asked. The card may remain available for future work — the
  permission still needs Patrick's approval to make the link
  anyone-with-link. Until then the file is private to
  naturalytic1@gmail.com. Upload log
  `out/b12-e2-drive-upload.log`, permission log
  `out/b12-e2-drive-perm.log`, confirm logs
  `out/b12-e2-drive-get.log` / `out/b12-e2-drive-get2.log`.
- Anonymous download check (after the timeout): returns Google's
  sign-in page, NOT the download page — **the link does NOT work yet.
  Do NOT present it as working until `shared: true` is verified + an
  anonymous download check passes.** (BUILD 11 precedent: Patrick
  approved the same sharing later and the link then worked.)
- BUILD 11 file (untouched): `1_Sl8pIYS8XhsftGb_hPNDmc4A6i7d95w`
  (`try-hards-build11.apk`, anyone-with-link, verified working).

## Carried forward (honest limits — do NOT claim otherwise)
- Integration batch stalled a fourth time (open item; same stall
  point as BUILD 11); re-run needs a fix or a different harness.
- minSdk 24 not 26.
- Slide not captured on-device (GUT proves the code; tooling limit).
  Tac sprint proven by Stream C on the same code, not re-captured
  in this session.
- No player kill in emulator matches (tap-only aiming) — needs a
  human playtest. Patrick has not yet killed a bot.
- Self-heal cheat vector open (client can set own health via
  `_rpc_report_health`).
- Toughness/scavenger perks have no consumers.
- Two-phone LAN test NEVER run (Patrick's validation — steps: install
  on both phones, Phone 1 HOST MATCH, Phone 2 JOIN MATCH, host START
  MATCH, first to 10 or 5:00 timer).
- S9+ gl_compatibility fix unproven on the real phone.
- Real-phone frame rate / low-end performance unproven (emulator
  only). Draw-call "~100" figure unverified by committed evidence
  (the committed guard is the mesh-count test in test_arena_pvp.gd).
- `project.godot` was silently reformatted by the editor in cdb6154,
  dropping explicit settings (`physics_ticks_per_second=60`,
  `physics_jitter_fix=0.5`, `msaa_3d=0`, `screen_space_aa=0`,
  `resizable`, handheld orientation) — all equal Godot defaults as
  far as the judge could tell; GUT is the backstop.
- Walk/sprint bot gaits differ by cadence only (same UAL Sprint clip
  at 1.59x vs 1.83x) — documented UAL-ladder trade-off, not a bug.
- ADS-walk foot slide: no aim-walk clip exists.
- Locomotion grip is a carry, not a held grip.
- Rifle ADS/reload retarget not done (viewmodel_arms.gd still
  Cinevva).
- No dolphin-dive clip exists anywhere; no backwards clip exists
  (Walk compromise, never fake with reversed forward); no
  prone-crawl clip.
- No knockback OneShot in the game (FADE_IN_HEAVY is reel-only until
  one lands).
- Mantle climb-over needs the scripted translation (pose correct,
  translation is movement's).
- FPS Hands reel blocked (needs Patrick's fresh plain-words
  confirmation after the execution-risk flag).
- Enterable buildings are a near-future feature (Patrick, 2026-12-07):
  buildings are solid in BUILD 12, each its own scene instance so
  interiors can be added per-building later. Easiest shops to open
  first: DiagE (building_A) at (20,6) and DiagW (building_B) at
  (-20,-6).

## Handover card
- What passed: GUT 561/561 (3814 asserts, incl. the 17th bot test)
  at c2bff93; independent judge SHIP; build + verify + planted all
  PASS; final APK 83,472,098 B, MD5
  a47415cec4bf87432d20b65a93701720; Limrun menu/HUD/renderer/match
  flow verified; HANDS ON THE GUN proven on-device (crop);
  bots fight visibly on-device (3 bots in the open, HEALTH 100 → 45
  → death → respawn, BOT-4 WINS); PLAY AGAIN rematch proven
  on-device; showcase reel frame-checked by Lead + judge; Drive file
  uploaded with matching MD5.
- What is still broken: Drive file is NOT anyone-with-link yet
  (`shared: false` — permission approval timed out, needs Patrick's
  tap; link returns a sign-in page until then); integration batch
  stalls (open item); self-heal cheat vector; perks without
  consumers.
- What was guessed: nothing in the shipped APK.
- What is NOT yet tested: the live two-phone LAN test; the S9+
  launch; real-phone frame rate / low-end performance; slide
  on-device; a player kill (needs a human playtest).
- Files: `out/try-hards.apk` (83,472,098 B, MD5
  a47415cec4bf87432d20b65a93701720); Drive
  https://drive.google.com/file/d/1R1kTsoTs98kfFoAtuwf3-4rmtLXadqTK/view?usp=drivesdk
  (private until the permission is approved); `out/b12-gameplay.mp4`
  (306.7 s); `out/build12-blended-showcase.mp4`.
- Not yet played by a person.
