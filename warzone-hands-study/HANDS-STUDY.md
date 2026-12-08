# Warzone Hands Study — frame-by-frame hand measurements (Warzone vs ours)

**Date:** 2026-12-08. **Why:** Patrick called it out correctly — the Warzone hands
study was never finished, and our FPV hands were built without it. This study
measures the hands properly, frame by frame, and turns the gap into a fix spec.

**Sources (exact URLs used):**
1. KODJI — "WARZONE 4 - ALL 163 Weapons Reload and Inspect Animations":
   https://youtu.be/hjOkm_H5zkw — 55 min 24 s, 1280×720, 60 fps.
   Chapters: AR 0:00, Battle Rifle 9:12, SMGs 12:32, Shotguns 20:56, Marksman
   Rifles 25:21, Pistols 31:23, Sniper Rifles 35:35, LMGs 42:02, Launchers 49:15,
   Melees 51:50, Specials 54:54.
2. Braybo Short: https://youtube.com/shorts/-G5-3LqsvZ0 — "Real Life OMNI
   MOVEMENT!", 13.25 s, 720×1280 portrait, 60 fps. Identified from the frames:
   a real-life re-enactment in a park, NOT game footage.

**Method:** both videos were already on disk from the earlier study
(`~/workspace/try-hards-fpv-feel/out/ref-study/` — no re-download needed).
Frames extracted with ffmpeg: 20 targeted frames across all 8 weapon classes
in V1 (2–4 spread points per chapter, catching both static showcase and
in-match segments) plus a 1-per-30 s sweep of the whole 55 min (completed;
all 111 frames landed — the targeted set already covers every class, the
sweep is a supplement pool). Our side: 12
frames from `fpv-complete-showcase-r4.mp4` (38.87 s, 1616×720) at the judge's
sampled times. Every hand/gun in this report was measured TWO ways: a visual
grounding bounding box (0–1000 normalized coordinates) AND a direct visual
read off the full-resolution frame. Where the two disagree the report gives the
range — grounding boxes sometimes include wrist/forearm, so "hand proper"
ranges are stated separately. All sizes are fractions of the frame's own
width/height, so they transfer across resolutions (multiply a W fraction by
1920 and an H fraction by 1080 for our 1920×1080 screen). Uncertainty is
±0.03–0.05 of frame dimension unless stated.

**Clean-room:** study only — feel, placement, balance and mechanisms. No
assets, models, textures, audio, code or animation motion copied from Warzone /
COD or any commercial game. Our equivalent is rebuilt from our own UAL rig,
Cinevva arms and the Mega AK (3dassets.dev, CC0).

**Honest limits:** (1) V1 is a showcase compilation, not continuous gameplay:
it gives inspect / reload / in-match hip holds, but NO walk/run/sprint/strafe
cycle — so Warzone bob/sway numbers do not come from V1 (the prior study
already established this; the only walk-cycle numbers in the set are the
s2ph gameplay ones). (2) The KODJI showcase is a static animation viewer: the
player is not walking, so "hip hold" here means the in-match segments, not the
showcase poses. (3) The Braybo Short is real life with a toy pistol, not a
game viewmodel — it is used only for real-hand behaviour (both-hands-on-gun
while running, hands leaving the gun at transition peaks). (4) One sampled
frame per class/state is a pose sample, not a motion measurement; the numbers
are pose targets, not animation curves.

## 0. What the earlier study already covered vs what was missing

Earlier study: `~/workspace/try-hards-fpv-feel/out/fpv-ref-study.md`
(Stream S, 2026-12-08). It covered: channel inventories (KODJI 981 videos,
147 fitting; Braybo 12 long + 17 Shorts); V1 sampled at 6 spread points with
the showcase format described (gun diagonal to near-vertical, one hand at a
time, hands "large" ≈ 0.15W × 0.30–0.35H); V2's full 1-fps sequence
(slide/dive/roll/throw, hands leaving the gun at transitions); 5 more KODJI
videos (Essex marksman, mag inspect, S3 new weapons, Warzone III, Wardogs vs
Bodycam) with ADS geometry (sights centred, gun low in frame), scope ADS
(0.55H circle), the Bodycam contrast finding (both hands fully visible ONLY
by centring the gun), and a contaminated bob-strip attempt it honestly refused
to report numbers from.

**What was missing — and what this study adds:** no systematic HAND
measurement per weapon class (no hand size / hand position / finger-wrap /
forearm / gun-angle table); no Warzone-vs-ours side-by-side comparison; no
reload mag-staging measurement; no pistol hands-dominate finding; no numeric
fix spec a Blender artist can build from. All of that is below.

## 1. Warzone — hand measurements by weapon class

All Warzone frames are 1280×720. "Hand proper" = fingers + palm + knuckles
only, excluding wrist/forearm. "Grounding box" = the visual-grounding bbox,
which usually includes wrist and some forearm — reported so the numbers are
checkable.

### 1.1 Assault rifle — INSPECT (MTZ-556, showcase, t=400 s) — `wz-ar-inspect-mtz556.png`

The money shot for hands. Gun pulled close, diagonal muzzle up-left.
- **Left hand (gloved, foregrip):** hand proper ≈ **0.15W × 0.34H**,
  centre ≈ (0.25W, 0.61H). Grounding box 0.26W × 0.46H (incl. forearm).
  Fingers wrapped OVER the top of the foregrip, thumb along the side, finger
  segments and knuckles clearly visible; camo glove with seams.
- **Right hand (gloved, pistol grip):** hand proper ≈ **0.17W × 0.40H**,
  centre ≈ (0.57W, 0.80H). Grounding box 0.23W × 0.31H. Fingers wrapped
  around the grip, thumb visible along the side, glove texture + seams.
- **Gun:** 0.85W × 0.79H — fills the frame diagonally, receiver cropped
  bottom-right. Muzzle tip (0.14W, 0.26H). **Angle ≈ 26° from horizontal**
  (muzzle up-left), from muzzle (185,190) to receiver corner (1280,720).
- **Forearms:** tattooed, long, enter from bottom-left (left) and bottom edge
  (right); visible length ~0.35–0.45H.
- **Contrast:** tan camo gloves against dark gunmetal receiver — high
  contrast, hands read instantly. Mag has orange stripes — a readable prop.

### 1.2 Assault rifle — HIP HOLD, in-match (AK-74, t=60 s) — `wz-ar-hip-ak74.png`

The closest Warzone analogue to our walk/idle hip hold.
- **Right hand (gloved, grip):** ≈ **0.09–0.13W × 0.27–0.42H**,
  centre ≈ (0.44W, 0.79H). Grounding box 0.088W × 0.265H (tight on the
  glove); visual read 0.13W × 0.42H (incl. wrist).
- **Left hand:** NOT visible — on the foregrip behind the gun body, out of
  frame. (Warzone hip hold is normally a ONE-hand visible pose.)
- **Gun:** 0.32W × 0.49H, **near-vertical, ~10° off vertical**, muzzle at
  (0.45W, 0.42H) — just ABOVE screen centre. The gun points at/above the
  crosshair, not below it.
- **Forearm:** tattooed, enters bottom-left, ~0.30H visible.

### 1.3 Battle rifle — RELOAD (DTIR 30-06, showcase, t=660 s) — `wz-br-reload-dtir.png`

- **Left hand (gloved) holding the fresh mag OUT LEFT:** hand proper ≈
  **0.16W × 0.33H**, centre ≈ (0.24W, 0.61H). Grounding box (hand+forearm)
  0.25W × 0.38H.
- **The magazine (the prop):** ≈ **0.10–0.16W × 0.36–0.46H** — a BIG
  readable prop, held UP and OUT at mid-frame height, tilted, 3 brass rounds
  facing the camera. Grounding box 0.16W × 0.46H.
- **Right hand:** bottom on the grip, mostly out of frame (≈ 0.11W × 0.11H
  visible).
- **Gun:** 0.42W × 0.89H, near-vertical, muzzle top at (0.56W, 0.08H).
- **Forearm:** tattooed, horizontal across the lower-left, ~0.45W long.
- **Reload staging rule:** the support hand holds the fresh mag OUT TO THE
  SIDE as a big readable prop at mid-frame height while the gun goes
  near-vertical. The mag is staged, not hidden.

### 1.4 SMG — HIP HOLD, in-match (BAS-P, t=1000 s) — `wz-smg-hip-basp.png`

- **Right hand (gloved, grip):** ≈ **0.10W × 0.25H**, centre ≈ (0.42W, 0.85H).
- **Left hand:** not visible.
- **Gun:** near-vertical, centre-right, muzzle up at ≈ (0.55W, 0.30H).
  Gun ≈ 0.30W × 0.65H. Same one-hand hip pattern as the AR.

### 1.5 Shotgun — HIP HOLD, in-match (Marine SP, t=1300 s) — `wz-shotgun-hip.png`

- **Hands:** NONE visible in this sampled frame — the gun is vertical and
  the hands are below/out of frame (a mid-transition moment). Honest note:
  even Warzone has handless moments mid-animation; the hip hold normally
  shows the right hand on the grip.
- **Gun:** near-vertical, centre-right, muzzle up at (0.55W, 0.28H).
  Gun ≈ 0.25W × 0.72H.
- **Bodycam reference (prior study §7):** shotgun hold, right gloved hand on
  the pump ≈ 0.13W × 0.35H, centre ≈ (0.69W, 0.73H); gun vertical
  centre-right, barrel top y≈0.22H.

### 1.6 Marksman — INSPECT (Essex Model 07, prior study §3, re-used)

- **Left hand (foregrip):** fingers wrapped over the top, thumb along the
  side, ≈ **0.15W × 0.34H**, centre ≈ (0.46W, 0.45H) — fully visible, LARGE.
- **Gun:** diagonal ~30–40° from horizontal, muzzle up-left, receiver
  cropped bottom-right. Same inspect pattern as the AR: one hand at a time,
  the acting hand big in frame.

### 1.7 Pistol — HIP HOLD, in-match (9mm PM, t=1950 s) — `wz-pistol-9mm.png`

- **BOTH hands stacked on the grip:** ≈ **0.19W × 0.25H** (grounding, pair),
  centre ≈ (0.53W, 0.88H). Hands proper ≈ 0.12–0.19W × 0.20–0.28H.
- **Gun:** TINY — **0.051W × 0.195H**, vertical, centred, muzzle at
  ≈ (0.52W, 0.55–0.65H).
- **Finding:** for pistols the hands DOMINATE the frame — the hands are ~4×
  the gun's width. The gun is small; the hands are the subject.

### 1.8 Sniper — HIP HOLD, in-match (XRK Stalker, t=2400 s) — `wz-sniper-xrk.png`

- **Left hand (gloved, forend):** hand proper ≈ **0.15W × 0.33H**,
  centre ≈ (0.24W, 0.78H). Grounding box (hand+forearm) 0.22W × 0.30H.
  Fingers wrapped, glove camo with white seams.
- **Right hand:** not visible (below frame on the grip).
- **Gun:** 0.58W × 1.00H — fills the frame, diagonal, muzzle off-frame top.
  The SCOPE is the highest point (objective y≈0.18–0.46H, x≈0.57–0.74W),
  not the muzzle.

### 1.9 LMG — RELOAD (Kastov LSW, showcase, t=2800 s) — `wz-lmg-reload-kastov.png`

- **Left hand (gloved, on the mag well):** hand proper ≈ **0.19W × 0.39H**,
  centre ≈ (0.33W, 0.67H). Grounding box 0.33W × 0.39H (incl. forearm).
  Fingers wrapped, knuckles visible, glove camo + white finger seams.
- **Right hand:** partially visible bottom-centre ≈ 0.14W × 0.11H.
- **Gun:** 0.64W × 1.00H, steep diagonal, muzzle top at (0.31W, 0.06H).
- **Forearm:** tattooed, horizontal across the lower-left, very prominent.
- **Mag:** a large dark box/drum mag below the receiver, ≈ 0.16W × 0.30H.

### 1.10 Braybo Short — real life, RUNNING (t=6 s) — `braybo-run-both-hands.png`

Portrait 720×1280. Real bare hands, toy pistol — NOT a game viewmodel.
- **Both hands stacked on the grip, centred:** hands proper ≈ 0.25W × 0.17H,
  centre ≈ (0.33W, 0.46H). Arms enter from BOTH bottom corners in a V;
  forearms long (dark sleeves), hands meet at centre.
- **Gun:** small, centred, top at y≈0.30H. Hands sit BELOW the gun,
  supporting from underneath. Gun top third sits ABOVE the horizon
  (horizon y≈0.38–0.42H).
- **Behaviour (from the full sequence):** hands stay glued to the gun while
  running; hands LEAVE the gun exactly at the transition peaks (throw at
  t≈3.4 s, roll at t≈11 s) and the gun leaves frame for ~1 s during the roll.
  Omnimovement reads as CAMERA movement — the gun stays roughly framed while
  the world tilts/rolls around it.

## 2. Ours — hand measurements (fpv-complete-showcase-r4.mp4, 1616×720)

Same method, same quantities. Frames: `frames/ours/ours-t*.png`.

### 2.1 IDLE (t=4.0) and WALK (t=9.5) — hip hold — `ours-idle.png`, `ours-walk.png`

- **Right hand (BARE skin, pistol grip):** ≈ **0.050W × 0.17–0.19H**,
  centre ≈ (0.58W, 0.67H). Grounding: 0.050W × 0.185H (IDLE),
  0.050W × 0.165H (WALK).
- **Left hand (BARE skin, foregrip):** ≈ **0.038–0.040W × 0.08–0.12H**,
  centre ≈ (0.55W, 0.56H). Grounding: 0.040W × 0.115H (IDLE),
  0.038W × 0.083H (WALK).
- **Gun (Mega wood-stock AK):** ≈ **0.24W × 0.40H**. Muzzle tip
  (0.53W, 0.54H); butt (0.74W, 0.92H). **Angle ≈ 38° from horizontal**
  (muzzle up-left), from muzzle (850,390) to butt (1200,660).
- **Barrel line vs crosshair:** ~16 px below the crosshair at IDLE
  (r4 judge measurement, 720p).
- **Fingers:** wrapped, but smooth / mitten-like — NO knuckle separation,
  NO finger segments visible at 720p. Bare pale skin, no gloves, no texture.
- **Forearms:** bare skin, long, enter from the bottom edge; left forearm
  ~0.35H visible. Pale mannequin skin tone.
- **Contrast:** pale skin hands against tan wood + black receiver — readable
  but the fingers BLEND into the tan wood (similar light tone). The grey
  vest/torso blob sits at bottom-centre (~0.53–0.62W, 0.83–1.00H) in every
  frame.
- **Hands+gun bounding box:** ≈ 0.25W × 0.50H — hands and gun occupy only
  the lower-right quadrant.

### 2.2 TAC SPRINT (t=18.5) — `ours-tac-sprint.png`

- Gun steeper (~48° per the r4 judge), muzzle (0.57W, 0.56H).
- **Right hand:** ≈ 0.050W × 0.14H, centre ≈ (0.58W, 0.77H).
  Grounding: 0.050W × 0.14H.
- **Left hand:** ≈ 0.036W × 0.08H, centre ≈ (0.56W, 0.65H).
- Both hands still on the gun — same small size as hip hold. Stamina bar
  draining (red).

### 2.3 SLIDE (t=25.8) — `ours-slide.png`

- Gun lower, muzzle (0.53W, 0.53H).
- **Right hand:** ≈ 0.065W × 0.19H, centre ≈ (0.57W, 0.67H).
- **Left hand:** ≈ 0.055W × 0.13H, centre ≈ (0.54W, 0.58H).
- Left forearm very prominent entering from the bottom; torso blob visible
  at bottom-centre.

### 2.4 PRONE (t=7.0) and JUMP (t=35.0)

- **IDENTICAL hand/gun geometry to IDLE.** The viewmodel does not change
  pose per state — only the camera/world moves. Prone drops the camera to
  ground level; jump raises it; the hands and gun stay in the exact same
  hip pose. This is a finding, not a measurement error: our viewmodel is ONE
  static pose with bob/sway layered on top, while Warzone re-poses the
  hands/gun per state (inspect pulls the gun close and big; ADS centres the
  sights; reload stages the mag out).

## 3. Comparison table — Warzone vs ours

Fractions of frame W/H. "—" = not visible in that pose.

| Quantity | Warzone INSPECT (AR) | Warzone HIP, in-match (AR) | Warzone RELOAD (BR/LMG) | Warzone PISTOL | OURS hip (IDLE/WALK) | OURS tac / slide |
|---|---|---|---|---|---|---|
| Right hand size (W×H) | 0.17 × 0.40 | 0.09–0.13 × 0.27–0.42 | ~0.11 × 0.11 (mostly out) | both hands 0.19 × 0.25 | **0.050 × 0.17–0.19** | 0.050 × 0.14 / 0.065 × 0.19 |
| Right hand centre | (0.57W, 0.80H) | (0.44W, 0.79H) | bottom edge | (0.53W, 0.88H) | **(0.58W, 0.67H)** | (0.58W, 0.77H) / (0.57W, 0.67H) |
| Left hand size (W×H) | 0.15 × 0.34 | — (not visible) | 0.16 × 0.33 (BR) / 0.19 × 0.39 (LMG) | (stacked with right) | **0.040 × 0.08–0.12** | 0.036 × 0.08 / 0.055 × 0.13 |
| Left hand centre | (0.25W, 0.61H) | — | (0.24W, 0.61H) / (0.33W, 0.67H) | (0.53W, 0.88H) | **(0.55W, 0.56H)** | (0.56W, 0.65H) / (0.54W, 0.58H) |
| Mag as prop (W×H) | orange-striped mag on gun | — | **0.10–0.16 × 0.36–0.46, held out left at mid-height** | — | — (no reload in showcase) | — |
| Gun size (W×H) | 0.85 × 0.79 | 0.32 × 0.49 | 0.42 × 0.89 / 0.64 × 1.00 | 0.051 × 0.195 | **0.24 × 0.40** | 0.17 × 0.39 / 0.22 × 0.35 |
| Gun angle | ~26° from horizontal | ~10° off vertical | near-vertical | vertical | **~38° from horizontal** | ~48° / ~35° from horizontal |
| Muzzle position | (0.14W, 0.26H) | (0.45W, 0.42H) | (0.56W, 0.08H) / (0.31W, 0.06H) | (0.52W, ~0.60H) | **(0.53W, 0.54H)** | (0.57W, 0.56H) / (0.53W, 0.53H) |
| Muzzle vs crosshair | above centre | just above centre | top of frame | at centre | **barrel line ~16 px below crosshair** | — |
| Gloves / skin | camo tactical gloves, seams, knuckles | same | same | same | **BARE pale skin, smooth, no detail** | same |
| Finger wrap | fingers over top, thumb along side, segments visible | wrapped, segments visible | wrapped on mag, rounds visible | stacked grip, both hands | **wrapped but mitten-like, no segments** | same |
| Forearm | tattooed, ~0.35–0.45H, enters bottom-left | tattooed, ~0.30H | tattooed, horizontal, ~0.45W | gloved, enters bottom | **bare pale tube, ~0.35H, + grey torso blob** | same |
| Hands vs gun contrast | tan gloves vs dark gunmetal — high | same | brass rounds catch light | dark gloves vs dark slide | **pale skin vs tan wood — low, fingers blend** | same |
| Hands visible | BOTH, big | ONE (right) | LEFT stars (mag), right mostly out | BOTH stacked | BOTH, small | BOTH, small |
| Pose changes per state | yes — inspect pulls gun close/big | — | yes — gun vertical, mag out | — | **NO — same pose in idle/walk/prone/jump** | same pose, steeper in tac |

## 4. The gaps — and how our hands must change

### The 3 biggest gaps

1. **HAND SIZE — ~3–4× too small. This is what Patrick is seeing.**
   Our right hand is 0.050W wide; Warzone's is 0.09–0.13W at hip and
   0.17W in inspect. Our left hand is 0.040W wide; Warzone's is 0.15W in
   inspect and 0.16–0.19W in reload. Our hands are roughly ONE-THIRD the
   width and HALF the height of Warzone's. At 720p on a phone they read as
   small pale blobs, not hands.
2. **NO GLOVES, NO FINGER DETAIL — the hands read as mannequin plastic.**
   Warzone hands are camo tactical gloves with finger seams, knuckle ridges
   and visible finger separation, on tattooed/sleeved forearms. Ours are
   bare pale skin, smooth, mitten-like, with no knuckle or finger separation
   — and the pale skin blends into the tan wood of the AK's handguard.
3. **THE VIEWMODEL IS ONE STATIC POSE — Warzone re-poses per state.**
   Our idle, walk, prone and jump frames show IDENTICAL hand/gun geometry.
   Warzone inspects pull the gun close and big with BOTH hands large in
   frame; reloads stage the mag out as a readable prop; ADS centres the
   sights. Ours has no inspect pose, no reload staging, and the gun sits at
   a flat ~38° diagonal ~16 px below the crosshair instead of near-vertical
   and pointing at the crosshair.

### Fix spec — for the Blender artist rebuilding the viewmodel hands

Targets are fractions of frame (landscape 16:9). Multiply W by 1920 and H
by 1080 for our screen. Verify every target ON SCREEN with a rendered
frame, not by trusting a Blender viewport number.

1. **Hand scale — make the hands ~2.5–3× bigger on screen.** Targets at
   hip hold: right hand ≥ **0.12W × 0.28H**, centre ≈ (0.50W, 0.72H);
   left hand ≥ **0.12W × 0.25H** in any pose where it is on the gun. In
   inspect/reload poses: left hand ≥ **0.15W × 0.33H**, centre ≈
   (0.25–0.35W, 0.45–0.65H). The cleanest lever is moving the viewmodel
   camera CLOSER to the hands (it enlarges hands and gun together — the gun
   also needs to grow: hip gun ≥ 0.30W × 0.48H). Scaling the hand meshes
   alone is the fallback if the camera move breaks framing.
2. **Gloves — give the hands tactical gloves.** Dark/camo gloves with
   finger seams, knuckle ridges and visible finger separation: 4 fingers
   wrapped over the top of the foregrip/grip + thumb along the side. No
   more bare pale skin. If gloves are out of scope for this round, the
   minimum is: separated fingers with knuckle geometry + a darker
   glove/skin material that CONTRASTS with the tan wood (hands must read
   against the gun — gloves darker than the wood, lighter than the black
   receiver). Sleeve the forearms (dark fabric) or add sleeve/tattoo
   detail; forearms enter from the bottom corners in a V.
3. **Gun framing at hip — bigger, steeper, pointing at the crosshair.**
   Muzzle at ≈ **(0.45–0.50W, 0.40–0.45H)** — just above screen centre.
   Barrel line THROUGH the crosshair (≤5 px off at 720p), not 16 px below.
   Gun angle at hip: **near-vertical, 10–20° off vertical** (muzzle up),
   not the current ~38° flat diagonal. Receiver cropped bottom-right, as now.
4. **Left-hand poses — the left hand is a star, not an appendage.** Foregrip
   grip: fingers wrapped OVER the top, thumb along the side, hand FULLY
   visible (never cropped by the frame edge). Reload: stage the fresh mag
   OUT to the side at mid-frame height, tilted, rounds visible — mag ≥
   **0.10W × 0.30H** as a readable prop; right hand stays on the grip.
   (Reload itself is a later one-at-a-time piece; the HAND POSE for it is
   specified here so the rig is built right the first time — magazine on
   Child Of, gun → wrist, per the Haydn Cooper notes.)
5. **Per-state hand poses — stop reusing one pose.** Build separate
   viewmodel poses: idle/walk hip hold (near-vertical, §4.3); tac-sprint
   raise (~45°, BOTH hands on the gun, no floating forearm); slide (gun
   low, hands stay glued to it); ADS (sights centred at screen centre, gun
   low in frame, right hand on grip); inspect (gun pulled close,
   near-vertical, BOTH hands big in frame, 0.15W+ each); reload (mag out
   as a prop, §4.4). Each pose must be verified with a rendered frame
   against the targets above.
6. **Kill the torso blob.** The grey vest/torso blob at bottom-centre
   (~0.53–0.62W, 0.83–1.00H) is in EVERY ours frame. Full clearance needs
   the arms-only rig (already known, out of scope for the FPV rounds so
   far) — do not present the hands as fixed while the blob is still there.
7. **Pistol rule (for the pistol viewmodel, when its turn comes):** the
   hands DOMINATE — both hands stacked on the grip, hands ~4× the gun's
   width, gun small and centred. Do not scale the pistol up to rifle size;
   scale the HANDS up.

## 5. Reference stills

Saved under `~/workspace/try-hards-godot/references/warzone-hands-study/`:

**Key stills — `frames/key/` (the artist's set):**

| File | What it is |
|---|---|
| `wz-ar-inspect-mtz556.png` | Warzone AR inspect — BOTH hands big (THE hand reference) |
| `wz-ar-hip-ak74.png` | Warzone AR hip hold in-match — one hand, gun near-vertical |
| `wz-br-reload-dtir.png` | Warzone BR reload — left hand holds mag out, rounds visible |
| `wz-smg-hip-basp.png` | Warzone SMG hip hold — one hand, near-vertical |
| `wz-shotgun-hip.png` | Warzone shotgun hip — gun vertical, hands below frame |
| `wz-pistol-9mm.png` | Warzone pistol — BOTH hands stacked, hands dominate |
| `wz-sniper-xrk.png` | Warzone sniper — left hand on forend, scope highest point |
| `wz-lmg-reload-kastov.png` | Warzone LMG reload — big left hand on the mag well |
| `braybo-run-both-hands.png` | Braybo Short, real life — both hands on the gun while running |
| `ours-idle.png` | Ours — IDLE hip hold (the problem, for comparison) |
| `ours-walk.png` | Ours — WALK hip hold |
| `ours-tac-sprint.png` | Ours — TAC SPRINT raise |
| `ours-slide.png` | Ours — SLIDE, gun low |

**Full pools:**
- `frames/warzone/wz-*.png` — 20 targeted frames, 2–4 per weapon class
  (ar-60/200/400/520, br-600/700, smg-800/1000/1200, sg-1300/1450,
  mk-1600/1750, pi-1950/2050, sn-2200/2400, lmg-2600/2800/2900).
- `frames/warzone/v1-sNNNN.png` — 1-per-30 s sweep of the whole 55 min
  (111 frames, complete).
- `frames/warzone/sheet1.png`, `sheet2.png` — contact sheets of the 20
  targeted frames (5×2 each).
- `frames/ours/ours-t*.png` — 12 frames from our r4 showcase
  (t=4.0, 7.0, 9.5, 12.5, 15.5, 18.5, 21.5, 24.0, 25.8, 28.4, 30.3, 35.0).
- Prior study frames (re-used, not copied): `~/workspace/try-hards-fpv-feel/
  out/ref-study/v1-frames/v1-t120.png` (in-match firing),
  `v1-t1200.png`, `v1-t1740.png` (TAQ-M inspect), `v1-t2280.png`,
  `v1-t2820.png` (LMG in-match reload, both hands),
  `v2-frames/v2-secNN.png` (Braybo full 1-fps sequence).

## Appendix — method notes

- Grounding boxes are 0–1000 normalized coordinates from the visual
  grounding tool; visual reads are my direct pixel estimates off the
  full-resolution frame. The two agree within ±0.03–0.05 except where noted
  (pistol hands: grounding 0.43–0.62W vs visual 0.34–0.48W — the union
  0.34–0.62W is reported as the range).
- Grounding boxes for hands often include wrist/forearm; the "hand proper"
  numbers in §1–§2 are the visual reads of fingers+palm+knuckles only.
- Gun angle is computed from muzzle-tip to receiver/butt pixel positions:
  angle = atan(Δy_px / Δx_px) from horizontal, on the frame's own pixels.
- Warzone frames are 1280×720 (V1 download); ours are 1616×720 (r4
  capture). All comparisons use fractions of frame, so the resolutions do
  not matter.
- No Warzone walk/run/sprint/strafe footage exists in V1 — the hip-hold
  numbers come from the in-match segments, the inspect/reload numbers from
  the showcase segments. Our walk numbers come from a real walk cycle.
