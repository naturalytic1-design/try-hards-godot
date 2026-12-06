# QA — BUILD 8 S9+ launch-crash investigation log
Date: 2026-12-05 (23:16–23:35 WAT). QA subagent, branch `100x/pvp-rebuild`.
Device: Samsung Galaxy S9+ (2018, Snapdragon 845 / Exynos 9810, 6 GB RAM,
Android 8–10, Adreno 630 / Mali-G72). Emulator: Limrun Android 15 (API 35),
instance android_usea_01m944hk6jfpgtmmhh9wqfjaex.

## Verdict (blunt)
- **Cause found, not fixed.** `project.godot` lines 38–39 set
  `renderer/rendering_method="compatibility"` and
  `renderer/rendering_method.mobile="compatibility"`. `"compatibility"` is
  NOT a valid Godot 4 rendering-method token. The valid tokens are exactly
  `forward_plus`, `mobile`, `gl_compatibility` (verified in the
  Godot 4.7.2 binary strings: `forward_plus,mobile,gl_compatibility`).
- **Mechanism (proven by logcat, both APKs):** with the invalid token the
  engine logs `ERROR: Cannot instantiate RenderingDevice-based renderer with
  renderer type 'compatibility'. Defaulting to Forward+ renderer.`
  (RendererCompositorRD, renderer_compositor_rd.cpp:385) and runs **Vulkan
  Forward+** instead of the intended OpenGL ES Compatibility renderer.
  Logcat also shows `renderingDevice: vulkan (ProjectSettings)` and
  `Vulkan 1.3.318 - Forward+ - Using Device #0: Intel - Intel(R) Graphics`.
- **Why it crashes on the S9+ but not the emulator:** Forward+ runs fine on
  the emulator's Vulkan 1.3 driver. On the S9+ (2018 Adreno 630 / Mali-G72,
  Vulkan 1.0/1.1 drivers) the Vulkan init crashes immediately — and on
  mobile a Vulkan-init crash **cannot** fall back to OpenGL
  (godotengine/godot#111729: "when you try to enable Vulkan, they will begin
  to run and then crash immediately. If the engine crashes, we can't
  gracefully fall back to OpenGL"). Official docs also put Forward+/Mobile
  at **Android 9.0+ minimum** — an Android 8 S9+ is below the minimum
  entirely. The S9+ fully supports the intended path (OpenGL ES 3.2).
- **Fix (for the lead — I did NOT edit it):** `project.godot` lines 38–39
  must read `"gl_compatibility"`. That engages the OpenGL ES 3.0
  Compatibility renderer the S9+ supports.
- **Stale install: RULED OUT.** Patrick did a full uninstall + fresh
  reinstall from the BUILD 8 link; it still crashes on open.
- **Rebuild branch: CARRIES THE SAME BUG.** `100x/pvp-rebuild` project.godot
  still has `"compatibility"` on both lines, and the freshly built rebuild
  APK shows the identical Forward+ fallback line in logcat. It launches on
  the emulator but is NOT S9+-safe until the token is fixed.

## BUILD 8 diff review (4e73400 → b75156a) — SAFE, not the crash
1. `scripts/touch_ui.gd` — JOYSTICK_RADIUS 110 → 150, + STICK_DEADZONE 0.12.
   Pure float math (`(screen_pos - centre) / (_scale * 150.0)`), no
   allocation, no buffer. Cannot crash a device.
2. `scripts/viewmodel.gd` — BOB_BASE_AMPLITUDE 0.008 → 0.022. Max offset
   0.022 × 1.3 ≈ 0.029 m on `_gun_root.position`. Trivial transform offset.
3. `scripts/viewmodel.gd` — handguard box → CylinderMesh, 16 radial
   segments, radii 0.032, height 0.2. A standard primitive; no driver risk.
   (+ BUILD label 7 → 8 in menu_controller.gd.) None of these can produce a
   launch crash on a real phone but not the emulator.

## Startup-path risks checked
- **Renderer:** the Compatibility setting never takes effect (see above) —
  the game has effectively been a Vulkan Forward+ game since at least
  BUILD 5/6, when the same fallback line first appeared in logcat.
- **SDK levels (aapt):** minSdk 24, targetSdk 36, versionCode 1, ARM64-only.
  Safe on Android 8–10; no startup code calls a newer API (grep of
  main.gd/startup path shows only Godot APIs). targetSdk 36 on Android 10
  is forward-compatible.
- **Memory on load:** startup loads the 8.0 MB Cinevva rig GLB (44 clips) +
  extra_library.tres (7.0 MB) + weapon_library.tres (0.37 MB) in
  `main.gd` `_ready` → `_build_player` / `_build_bot_template`, plus the
  arena. Measured PSS on the emulator at menu: **~822 MB total**
  (Native heap 782 MB size, 220 MB alloc). On a 6 GB S9+ this is not an
  OOM by itself — it would need the phone to be under heavy memory
  pressure. Memory is NOT the prime suspect; the renderer is.
- **No main-agent older-emulator logcat arrived** during this session, so
  no S9+ logcat was available to cross-check. The cause above does not
  need one: the invalid token + the fallback line + the S9+ Vulkan
  profile explain the symptom exactly.

## Emulator reproduction attempts (BUILD 8, my rebuild of b75156a)
APK: /tmp/build8/out/try-hards.apk, MD5 cb8e1bab083a06b2ce98bc64cca9a4f2
(43,390,445 B; released BUILD 8 is 43,411,854 B, MD5
3b58ba73a2d0c527337ece5d36d3a770 — same commit, rebuilt locally; size
differs slightly, likely import-cache timestamps).
- Launch → menu (BUILD 8 label, arena + bots behind dialog): OK, pid alive.
- TAP TO PLAY → HUD + gun + bots, timer running: OK
  (out/qa-build8-menu.png, out/qa-build8-play.png).
- Cold start ×3 (force-stop + launch): alive 3/3 (pids 15629/15848/16060).
- Background (HOME) → foreground relaunch: alive.
- **Launch crash NOT reproduced on the Android 15 emulator** — expected:
  the emulator has Vulkan 1.3, so the Forward+ fallback works there. The
  emulator cannot reproduce an S9+-class Vulkan-driver crash (Limrun only
  offers Android 14/15).

## Rebuild branch verification (100x/pvp-rebuild, HEAD 22b3036 at build)
APK: out/try-hards.apk, MD5 84a42fa4d0efc000c7721784b412a997, 43,848,060 B,
verify PASS (documented minSdk 24 deviation only).
- Launch → new home screen (TRY HARDS / PLAY / HOST MATCH / JOIN MATCH /
  SETTINGS, arena + bots behind): OK, pid 18992 alive
  (out/qa-rebuild-menu.png).
- Logcat launch path: splash → `renderingDevice: vulkan` /
  `renderer: compatibility` → `Vulkan 1.3.318 - Forward+` → the SAME
  `Cannot instantiate … Defaulting to Forward+ renderer.` error →
  `[TryHards] Main ready: arena built, player at (0.0, 1.2, 27.0)`.
  **The rebuild still runs Vulkan Forward+, not Compatibility.**
- PLAY → HUD (KILLS/DEATHS, HEALTH 100, timer 4:52), gun with new art,
  bots: OK (out/qa-rebuild-play1.png).
- 6 × FIRE taps, then ~3 min soak: still alive, timer 4:52 → 1:13, ammo
  30 → 24 (all 6 shots registered), health 100, no crash, no FATAL in
  logcat (out/qa-rebuild-play2.png).
- **Rebuild launches + plays cleanly on the Android 15 emulator — but it
  is NOT verified S9+-safe.** It carries the same invalid renderer token,
  so on the S9+ it will attempt the same Vulkan Forward+ launch that
  crashes BUILD 8. Do not ship to the S9+ until project.godot is fixed
  and the logcat shows the OpenGL Compatibility renderer instead.

## Regression test added (committed as `qa:`)
- `test/test_launch_renderer.gd` — 3 tests: rendering_method and
  .mobile are valid tokens, and both equal `gl_compatibility`.
- Run before the fix: **0/3 passed, 4 assertion failures** (all and only
  these failures in the suite run) — the test captures the bug.
- After the lead fixes project.godot lines 38–39, these tests must pass
  (and the APK logcat must show the GL Compatibility renderer, not
  `Defaulting to Forward+`).

## Still needed from Patrick (to close the loop after the fix)
- Exact Android version on the S9+ (8, 9 or 10 — Settings → About phone)
  and which SoC variant (Snapdragon 845 vs Exynos 9810) — narrows whether
  it is the Adreno or Mali Vulkan driver.
- After the fixed build ships: install it fresh and confirm it opens to
  the menu on the S9+. That is the only proof the fix works — the
  emulator cannot prove it.
- If it still crashes after the fix, the next step is a logcat from the
  S9+ itself (`adb logcat` during launch) — that would show the exact
  native crash address/driver call.

## LAN two-instance check (separate task, same session) — DECIDED
- Instance 1 (QA): 192.168.50.125/24, brd 192.168.50.255, wlan0.
- Instance 2 (QA 2, android_assa_01m945ejjsey89adttm2d2ks5j):
  192.168.50.125/24 — **the SAME IP on both instances**.
- Broadcast ping 192.168.50.255: **0 replies** from either instance.
- UDP listener on inst2:7778 received **nothing** from inst1 (inst1's
  toybox `nc` also refuses broadcast sends locally: `nc: connect:
  Permission denied` — missing SO_BROADCAST, a sender-side artifact).
- Routing: only local wlan0 /24 + eth0 default via NAT gateway
  169.254.1.1 + veth-root 10.10.0.0/30. No path between instances.
  Instances DO reach the internet (ping 8.8.8.8 OK) but not each other.
- Discovery code (`scripts/net_manager.gd:54,610`): broadcasts to
  **255.255.255.255:7778** every 0.5 s — stays inside the sender's own
  isolated namespace.
- **DECISION: broadcast discovery CANNOT work between two Limrun
  instances, and direct-IP join CANNOT either — there is no reachable
  address (identical IPs, no route). The two-instance LAN test cannot
  run on Limrun at all.** Workaround for proving ENet + sync + kill:
  adb port-forward tunnel (host instance 1 → `adb forward` →
  sandbox → `adb reverse` → client instance 2, client joins
  127.0.0.1) — see report for exact steps. Broadcast discovery itself
  stays unverified until two real phones on one Wi-Fi test it.
- Join UI (`scripts/join_ui.gd`): discovered-host rows only, **NO manual
  IP entry**. Net's `join_match(address, …)` exists
  (scripts/net_manager.gd:146), so direct-IP join is one UI field away —
  a small addition the lead must arrange before any direct-IP test.
