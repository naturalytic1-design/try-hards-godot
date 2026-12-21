# Settings / Controls audit vs CODM — 2026-12-21 (branch bo6-settings-dec21)

## Already at/above CODM depth (verified in code, not re-added)
- Sensitivity: master + camera/firing/sprint + 9 per-scope sliders, accel
  curves (fixed/speed/distance + strength), ADS FOV sync, hip FOV 65–120.
- Gyro: off/ADS-only/all, global + 9 per-scope, deadzone, still calibration.
- Button modes: fire hip/ADS/hybrid, left fire, ADS tap/hold/hybrid,
  joystick fixed/floating/follow + deadzone, crouch/prone tap/hold,
  hide prone, lean hold/tap + peek-ADS, auto-fire, quick swap, fast/split
  throw, reload-cuts-ADS, equipment + arc preview, killcam toggle.
- HUD editor: drag/resize/reset every element incl. joystick/minimap/ping,
  persisted; 3 profile slots + TH1 share codes (validated, all-or-nothing).
- Graphics: tier + device auto-select, adaptive step-down (session only,
  never saved), 30/45/60/90/120 FPS caps, render-res AUTO/custom 40–100%,
  effects quality, animation rate, perf overlay.
- Audio: master/music/SFX/voice split on real buses + footstep boost.
- Crosshair: colour/size/gap/dot/outline, hitmarker styles, damage-number
  styles/size, live preview. Aim assist tiers + magnet/slowdown/snap.
- Every edit persists immediately (settings.cfg), values clamped on load.

## Gaps found and implemented (all wired + persisted + tested)
1. **HUD button opacity was dead data** — stored/applied in FeelHudLayout
   but no editor control could change it. Editor now has OPACITY −/+,
   a selected-element readout (name/size%/opacity%), an orange outline on
   the selected element, a dimmed backdrop, and the toolbar moved to the
   empty centre-left column (it overlapped score/lean/INSP before).
2. **Vertical sensitivity + invert look Y** (SENS page) — pitch-only gain
   in TouchUI._apply_look_delta, before aim assist. Defaults = old feel.
3. **Reverse gyro X/Y** (GYRO page) — FeelGyroAim.invert_yaw/pitch existed
   but were never set from settings; now persisted and applied.
4. **Brightness 70–130%** (GFX page) — tonemap exposure via
   GraphicsAAA.set_brightness, works on Low (no post-pass cost), survives
   adaptive tier steps, applied on load. Device choice: excluded from
   share codes like graphics level.
5. **Crosshair opacity + thickness** (HUD page, live preview) —
   Hitmarker.apply_customisation gains optional params; old callers keep
   the exact old mark.
6. **Factory reset** (PROFILES page, two-tap confirm) — everything to
   defaults, profile slots kept as the recovery path, graphics back to
   device auto tier.
7. **Fine master sensitivity** — MAIN slider step 0.1 → 0.01, 2dp label.
8. **Panel design** — content on one framed card; selected buttons keep
   their border; crosshair preview enlarged (was near-invisible).

New fields ride profile slots + share codes (except brightness) and are
clamped on load/import. Defaults preserve previous behaviour exactly.

## Remaining known gaps (not faked)
- Per-scope sliders for red-dot/tactical/sniper/3x–8x persist and resolve,
  but current_scope_key() only returns standard/ads until scope
  attachments exist (gunsmith stream) — documented in touch_ui.gd.
- No 2/3/4-finger layout presets; profile slots + share codes cover the
  same need without guessing layouts.
- DONE button in HUD editor still overlaps the health label (pre-existing).
- Gyro smoothing is fixed at 12/s (no slider; invert/deadzone/calibration
  cover the CODM surface).
- Shadow distance persists but has no slider by design (baked sun).

## Verification
- test/test_bo6_settings_dec21.gd: 8 tests (defaults, persistence+clamps,
  snapshot/share-code, reset keeps slots, brightness all tiers, crosshair
  clamps, layout opacity, gyro invert sign flip).
- Neighbouring suites: phase8 + feel_layout + feel_settings + button_modes
  + phase3_sens + feel_gyro + feel_sensitivity = 67/67 with the new file.
  (Sparse worktree needs assets/ui in the checkout or TouchUI preloads
  fail and 7 tests error on missing icons — environment, not code.)
- Renders: tools/settings_capture_dec21.tscn → 9 PNGs (8 pages + HUD
  editor) in bo6-swarm-dec21/settings/, viewed and layout-fixed.
