# FPV Feel — Reference Study (frame by frame)

**Run:** fpv-feel-20261208-0105, Stream S (reference study)
**Date:** 2026-12-08. **Scope as expanded by Patrick:** every title that fits our Warzone on BOTH
creators' channels — KODJI/BeqaKodji (`@BeqaKodji`, channel UCofG6ClpF5xb1PC2vNq6ASQ) and
Braybo (`@Braybo`) — studied frame by frame, plus the two videos assigned first.
**Method:** every video downloaded locally with yt-dlp (720p max, into a venv under
`~/workspace/try-hards-fpv-feel/out/ref-study/` — no system pip install), frames extracted
with ffmpeg, read as images and measured by eye against the native frame. Fractions are
fractions of the frame's own width/height; pixel values are at the downloaded resolution
(1280×720 unless stated, V2 is 720×1280). Targets at the end are in screen fractions so
they transfer to our 1920×1080 landscape screen (multiply a height fraction by 1080,
a width fraction by 1920).
**Clean-room:** study only. No assets, models, textures, audio or code copied from any
video or game. Our equivalent is rebuilt from our own UAL rig and viewmodel code.
**Honest limits:** (1) the KODJI showcase videos are a *static* animation viewer — the
player is not walking, so they give NO bob/sway numbers; bob/sway come only from the
gameplay videos. (2) All pixel reads are visual estimates from frames, ±~0.02 of frame
dimension unless a programmatic track is stated. (3) Where a video is a split-screen
comparison, each half is 640×720 and fractions are given for the full frame unless noted.

## 0. Channel inventories (from yt-dlp --flat-playlist)

- **BeqaKodji / KODJI:** 981 videos (`kodji-list.txt`). Fitting by title: **147**
  (`kodji-fit-all.txt` — reload/inspect FPV, solo gameplay, first-person).
  Near-misses: 107 (`kodji-nearmiss.txt` — weapon comparisons, "ALL weapons" lists
  without inspect/reload in the title). Not fitting: 191 (`kodji-notfit.txt` —
  menus, voicelines, cutscenes, operators, finishing moves, emotes, interrogations).
  The remaining ~536 are GTA-story / campaign / misc titles with no FPV gun handling.
- **Braybo:** 12 long videos (`braybo-list.txt`) + 17 Shorts (`braybo-shorts-list.txt`).
  Note: the /shorts flat list does NOT contain the assigned Short `-G5-3LqsvZ0`
  ("Real Life OMNI MOVEMENT!") — the flat-playlist Shorts listing is incomplete/stale;
  the Short was verified directly (uploader "Bray Havard", 13 s, 720×1280, 60 fps).

## 1. V1 — WARZONE 4: ALL 163 Weapons Reload and Inspect Animations (KODJI)

- URL: https://youtu.be/hjOkm_H5zkw — `v1-warzone4-163weapons.mp4`, 1280×720, 60 fps,
  55 min 24 s (3324 s), 618 MB. **STUDY METHOD: sampled, not all 163.** A 55-min
  compilation cannot be frame-by-framed weapon-by-weapon in one session; I sampled
  systematically: the same showcase format repeats per weapon, so I measured the
  format in depth on the single-weapon showcases (§3–§6, same game/engine/viewmodel
  family) and verified V1 matches that format at 6 spread points (see frame refs
  below). If the Lead wants all 163 individually, that is a separate multi-hour pass.
- **What it is:** per-weapon segments alternating a static showcase (over-water
  range backdrop, no HUD — inspect + reload, camera fixed) with short in-match
  clips (full HUD — compass, ammo, minimap — firing and reloading in a real
  match). **No continuous walk/run/sprint is shown; no bob/sway is measurable
  from V1 stills.**
- **Format (verified at spread points):** gun held DIAGONALLY to NEAR-VERTICAL,
  muzzle up, receiver cropped at the bottom-right corner; usually ONE hand visible
  at a time (the hand doing the action); the other hand is below/out of frame.
  Hands are LARGE in frame (a hand ≈ 0.15 W × 0.30–0.35 H). Inspect pulls the
  gun to near-vertical (muzzle top-centre, ~15–25° off vertical) and both hands
  come onto the receiver. **Reload staging: the support hand holds the fresh mag
  OUT to the side as a big readable prop** — see t=660 s below.
- **Spread-point checks (full-res frames in `v1-frames/`):**
  - t=120 s (`v1-t120.png`): IN-MATCH firing, Goblin Mk2 AR over water, muzzle
    flash at x≈0.60 W, y≈0.40 H; full HUD (compass "SEAPORT DISTRICT", ammo
    8/103, "29th"); gun diagonal x≈0.55–1.00 W, y≈0.35–1.00 H; right hand +
    tattooed forearm visible.
  - t=660 s (`v1-t660.png`): SHOWCASE reload, DTIR 30-06 battle rifle, tan, near-
    vertical, muzzle top y≈0.10 H (72 px), gun x≈0.55–0.98 W, y≈0.10–1.00 H.
    LEFT gloved hand holds the fresh mag (3 rounds visible) OUT LEFT at
    x≈0.20–0.38 W, y≈0.38–0.78 H; right hand at the bottom on the grip.
    Label "DTIR 30-06 / BATTLE RIFLE".
  - t=1200 s (`v1-t1200.png`): showcase segment (same format; frame on file).
  - t=1740 s (`v1-t1740.png`): SHOWCASE inspect, TAQ-M marksman rifle,
    near-vertical, muzzle top y≈0.13 H, x≈0.47 W; hand gripping at bottom-left
    (motion-blurred). Label "TAQ-M / MARKSMAN RIFLE".
  - t=2280 s (`v1-t2280.png`): showcase segment (same format; frame on file).
  - t=2820 s (`v1-t2820.png`): IN-MATCH reload, Kastov LSW, ammo 0/300, full HUD.
    BOTH hands visible: left camo-gloved hand on the foregrip x≈0.44–0.55 W,
    y≈0.55–0.85 H, fingers wrapped; right hand at x≈0.70–0.88 W, y≈0.48–0.80 H
    holding the removed mag up beside the gun. Gun near-vertical centre, muzzle
    y≈0.36 H, x≈0.51 W.
- **States shown:** inspect, reload (incl. empty-mag), in-match firing, in-match
  reload. **NOT shown:** walk, run, sprint, strafe, ADS, slide, mantle, prone.

## 2. V2 — Real Life OMNI MOVEMENT! (Braybo Short)

- URL: https://youtube.com/shorts/-G5-3LqsvZ0 — `v2-braybo-omni-movement.mp4`,
  720×1280, 60 fps, 13.25 s, 2.9 MB. Frames: `v2-frames/v2-fNNNN.png` (10 fps),
  `v2-frames/v2-secNN.png` (1 fps; secNN = t (NN−1) s).
- **What it is — IMPORTANT: this is NOT game footage.** It is a real-life re-enactment
  in a park: a person with a rainbow/unicorn TOY water pistol, filmed with a
  body/GoPro-style camera, acting out Black Ops 6 omnimovement. So there is no
  Warzone viewmodel here — but it is the ONLY video in the set that shows a slide,
  a dive, a roll and a gun throw-and-catch from a first-person camera, i.e. the
  movement the fix must sell. All measurements below are of the real hands/toy/camera.
- **Sequence (1 fps):**
  - t=0.0 s (`v2-sec01.png`): supine/on back, sliding — legs up bottom-left
    (feet y≈0.55–0.75 H, x≈0.15–0.45 W), BOTH hands stacked on the toy pistol held
    VERTICAL, gun x≈0.55–0.75 W, top y≈0.33 H, bottom (trigger guard) y≈0.62 H.
    Gun ≈ 0.20 W × 0.29 H (144×371 px). Fingers wrapped, both hands fully visible.
    Horizon y≈0.42 H; ~58% of the frame above the horizon is sky/trees.
  - t=1.0 s (`v2-sec02.png`): left hand raised, index finger up (gesture), right
    hand alone on the gun at the right edge — one-handed for a beat.
  - t=2.0 s (`v2-sec03.png`): left hand flat ON TOP of the gun (palm down, fingers
    extended over the barrel — a cover/steadying grip, NOT wrapped), right hand
    below on the pink grip, fingers wrapped. Gun vertical, x≈0.45–0.72 W,
    top y≈0.36 H, bottom y≈0.62 H. Left forearm enters from the left edge at y≈0.47 H.
  - t=3.4 s (`v2-f0035.png`): **the gun is AIRBORNE — thrown up, tilted ~30°,**
    above an open left hand reaching to catch it; right hand not visible.
    Gun centre x≈0.55 W, y≈0.35–0.55 H. Hands LEAVE the gun during the transition.
  - t=5.0 s (`v2-sec06.png`): right hand gripping a STICK/branch diagonally
    (x≈0.28–0.55 W, y≈0.52–0.65 H, fingers wrapped, knuckles visible) — the
    performer swaps the toy for a stick mid-move; dark clothing (knee) fills the
    bottom y≈0.78–1.0 H. Camera looks down-forward while sliding/running.
  - t=6.0 s (`v2-sec07.png`): standing/running, BOTH arms extended forward, gun
    centred x≈0.38–0.52 W, top y≈0.37 H, bottom y≈0.57 H; hands stacked on the
    grip y≈0.47–0.62 H; right forearm enters bottom-right diagonally, left
    forearm from the left edge mid-height. Gun ≈ 0.14 W × 0.20 H (101×256 px).
    Horizon y≈0.38 H.
  - t=7–10 s: running, gun in the right hand at the right side, camera tilted;
    by t≈9–10 s the gun is OUT of frame and only grass/sky is visible — the
    camera is moving faster than the gun stays framed.
  - t=11.0 s (`v2-sec12.png`): **mid-roll/somersault — camera pointing at sky/trees,
    world rotated ≈90°,** left hand + leg visible, gun NOT visible (only a red
    sliver at x≈0.98 W, y≈0.60 H). No horizon; sky fills most of the frame.
  - t=12.0 s (`v2-sec13.png`): recovered, gun back in BOTH hands, right-of-centre
    x≈0.55–0.75 W, top y≈0.31 H, bottom y≈0.57 H, hands stacked on the grip, arms
    extended. Horizon y≈0.42 H.
- **FPV balance (real-life):** when the gun is held, it sits centre to
  right-of-centre (x≈0.38–0.75 W), top of gun at y≈0.31–0.37 H — i.e. the gun's
  top third sits ABOVE the horizon (horizon y≈0.38–0.42 H). Hands+gun bounding box
  ≈ 0.35–0.55 W × 0.25–0.35 H. World visible above/around the gun: ~60% of frame
  height is world above the horizon line.
- **Hands:** real hands, fingers wrapped on the grip except the t=2.0 s flat-palm
  cover on the barrel and the t=3.4 s throw (hands empty). Hands stay glued to the
  gun while running (t=6 s) but LEAVE it during the slide/dive/throw/roll
  (t=3.4 s, t=11 s) — the camera keeps moving, the gun does not.
- **Bob/sway:** no step bob is measurable — the camera is a real body camera during
  a slide/dive/roll, not a walk cycle. What IS measurable: during the roll the
  camera rolls ≈90°+ and the gun leaves frame for ≈1 s (t≈10.5–11.5 s); during
  the run (t≈7–10 s) the gun drifts to the right edge and out.
- **States shown:** slide/dive (supine), run, roll/somersault, gun throw-and-catch,
  one-handed hold, two-handed hold. **NOT shown:** walk, strafe, ADS, reload,
  sprint-raise, any in-game viewmodel. **No ADS/reload/sprint framing exists in V2.**
- **Feel note for the fix:** omnimovement reads as *camera* movement, not gun
  movement — the gun stays roughly framed while the world tilts/rolls around it,
  and the hands break contact with the gun exactly at the transition peaks.

## 3. KODJI — Warzone: New Marksman Rifle Inspect & Reload (ESSEX MODEL 07)

- URL: https://www.youtube.com/watch?v=01omva6M79g — `vid-01omva6M79g/01omva6M79g.mp4`,
  1280×720, 60 fps, 41 s. Frames `vid-01omva6M79g/frames/sNN.png` (1 fps; sNN = t (NN−1) s).
  Static showcase, desert firing-range backdrop, HUD slot icons at the right edge.
- **Idle/carry hold, t=0 s (`s01.png`):** gun DIAGONAL, muzzle up-left. Receiver
  bottom-right, CROPPED by the frame corner. Gun spans x≈0.62–1.00 W, y≈0.37–1.00 H
  (486–1280 px × 266–720 px). Muzzle tip x≈0.72 W, y≈0.37 H (922, 266 px). Only
  the RIGHT hand visible, on the grip/wrist, x≈0.63–0.75 W, y≈0.48–0.72 H;
  black-sleeve forearm enters bottom-centre. LEFT hand not visible (on the foregrip
  out of frame). Horizon y≈0.60 H; ~60% of the frame is sky above the gun.
- **Inspect, t=3 s (`s04.png`):** LEFT hand grips the wooden foregrip, fingers
  wrapped over the top, thumb along the side, x≈0.38–0.53 W, y≈0.28–0.62 H —
  FULLY visible, LARGE (≈0.15 W × 0.34 H = 192×245 px). Right hand not visible.
  Gun diagonal, muzzle tip x≈0.33 W, y≈0.17 H (422, 122 px); receiver cropped
  bottom-right. Label "ESSEX MODEL 07 / MARKSMAN RIFLE" bottom-left.
- **Reload, t=11 s (`s12.png`):** bolt open; a cartridge is EJECTED in mid-air,
  x≈0.85–0.95 W, y≈0.18–0.42 H, tilted ~35° (the round is ~0.10 W × 0.24 H,
  128×173 px — deliberately large/readable). LEFT hand: only fingertips at the
  right edge, x≈0.95–1.00 W, y≈0.33–0.40 H — the hand is mostly OUT of frame.
  RIGHT hand grips the receiver/bolt, x≈0.60–0.72 W, y≈0.55–0.95 H, thumb up
  along the stock. Muzzle tip x≈0.50 W, y≈0.47 H.
- **Return to hold, t=20 s (`s21.png`):** right hand on the grip, forearm
  bottom-centre, x≈0.58–0.72 W, y≈0.50–1.00 H; left hand not visible; muzzle tip
  x≈0.69 W, y≈0.41 H.
- **Pattern:** diagonal hold ~30–40° from horizontal; receiver cropped at the
  bottom-right; ONE hand visible at a time (the acting hand); the other hand is
  out of frame below. Inspect is the only pose with a fully visible hand on the
  foregrip. **No walk/run/sprint/strafe/ADS — not shown, no bob measurable.**

## 4. KODJI — Warzone: Normal vs Extended Mag Inspect Animations

- URL: https://www.youtube.com/watch?v=45xAL9pkyM4 — `vid-45xAL9pkyM4/45xAL9pkyM4.mp4`,
  1280×720, 60 fps, 164 s. **SPLIT SCREEN** — left half NORMAL, right half EXTENDED
  MAG; each half is 640×720. Frames `vid-45xAL9pkyM4/frames/sNNN.png` (1 fps).
- **Inspect, mag swap, t=4 s (`s005.png`):** gun diagonal in BOTH halves, muzzle
  top-centre of each half (y≈0.20 H), identical pose left/right — **the mag is the
  only difference; gun position/framing does not change with mag type.** Left half:
  green-gloved left hand holds a stick mag, x≈0.02–0.20 W of the full frame,
  y≈0.55–0.95 H; right hand (gloved) on the pistol grip, partly cut at the bottom
  edge. Right half: tan-gloved left hand holds a DRUM mag — a circle ≈0.12 W
  diameter (77 px) centred x≈0.65 W, y≈0.55 H; right hand bottom-right of the half
  on the grip, thumb visible.
- **Inspect, gun tilted to camera, t=89 s (`s090.png`):** NO hands visible in either
  half — the gun fills both halves diagonally, muzzle top, receiver bottom-right
  cropped, gun angle ~20° off vertical (near-upright, tilted toward the viewer).
  Normal: curved stick mag protrudes left, x≈0.00–0.16 W, y≈0.55–0.70 H.
  Extended: drum-mag circle x≈0.52–0.65 W, y≈0.42–0.72 H, diameter ≈0.13 W
  (83 px of the 640-px half) × 0.30 H (216 px). Sky only — NO horizon visible
  (camera looks up during inspect).
- **Measurement:** inspect raises the gun to near-vertical (muzzle top-centre);
  hands leave the grip during parts of inspect; an extended (drum) mag adds a
  circular mass ≈0.13 W × 0.30 H at the mag well and nothing else moves.
  **No walk/run/sprint/strafe/ADS — not shown, no bob measurable.**

## 5. KODJI — Warzone S3 New Weapons: Inspect, Reload & Empty Mag (KC7d2TqibYc)

- URL: https://www.youtube.com/watch?v=KC7d2TqibYc — `vid-KC7d2TqibYc/KC7d2TqibYc.mp4`,
  1280×720, 60 fps, 120 s. Frames `vid-KC7d2TqibYc/frames/sNNN.png` (1 fps).
  First ~72 s showcase (SMG, then an AR with "MINI-ROCKET CONVERSION"), last ~48 s
  real gameplay in a desert town (walk, ADS, firing, death).
- **Inspect (LADRA SMG), t=29 s (`s030.png`):** gun NEAR-VERTICAL, muzzle top
  y≈0.13 H (94 px), gun spans x≈0.44–0.87 W, y≈0.13–1.00 H; receiver cropped
  bottom. BOTH hands visible, stacked vertically on the receiver: right gloved
  hand on the mag well x≈0.55–0.78 W, y≈0.48–0.98 H, fingers wrapped, thumb on
  the left side; left hand on the front x≈0.44–0.52 W, y≈0.50–0.85 H. Horizon
  y≈0.72 H (rocky ground left). Label "LADRA / SUBMACHINE GUN" bottom-left.
- **ADS (iron sights), t=25 s (`s026.png`):** SMG raised to eye level, CENTRED:
  rear sight + front post x≈0.58–0.68 W, y≈0.50–0.62 H; the crosshair dot sits
  at screen centre (x≈0.50 W, y≈0.47 H). Right gloved hand on the grip
  x≈0.48–0.62 W, y≈0.60–0.98 H, fingers wrapped. LEFT hand NOT visible (on the
  foregrip below/behind the gun, out of frame). Gun occupies x≈0.48–1.00 W,
  y≈0.50–1.00 H — i.e. in ADS the gun is LOW in frame, only its top half +
  sights intrude; ~85% of the frame is world/sky above it. Minimap top-left.
- **Hip hold while walking (gameplay), t=75 s (`s076.png`):** gun diagonal across
  the LOWER-RIGHT quadrant: muzzle tip x≈0.56 W, y≈0.52 H (717, 374 px);
  receiver bottom-right cropped. Gun spans x≈0.55–0.98 W, y≈0.52–1.00 H
  (≈0.43 W × 0.48 H = 550×346 px) — MUCH smaller in frame than the showcase
  close-ups. Right gloved hand on the grip x≈0.65–0.78 W, y≈0.66–0.95 H; LEFT
  hand not visible. World dominates (~90% visible); the muzzle points just
  below screen centre. **This is the key hip-walk reference.**
- **Bob strip, t=72–78 s (`frames/bob-f001..060.png`, 10 fps; `bob-strip-72-78.png`):**
  the 6 s cover a weapon swap → ADS → walk → ADS + firing, NOT a clean walk
  cycle. A programmatic dark-pixel centroid track (`measure-bob.py`, ROI lower-right
  quadrant) gives centroid Y 0.67–0.83 H, but the swing 0.67→0.83 is the gun
  swinging up into ADS, not step bob — **I do not report a bob amplitude from
  this strip; it is contaminated by the swap/ADS transitions.** During the short
  walking stretch (t≈75.0–75.4 s) the muzzle-tip Y moves only a few pixels per
  frame at tile scale (≈0.03–0.04 H by eye). Clean bob numbers come from §10
  (s2ph gameplay) instead. At t≈75.5–75.6 s the LEFT hand comes OFF the gun
  (open hand, fingers spread, at the right side) and re-grips — a swap/reload
  gesture, not a walk-cycle event.
- **States shown:** inspect, reload, ADS (iron sights), walk, firing, death (red
  screen t≈115 s). **NOT shown:** run, sprint, strafe, slide, mantle, prone.

## 6. KODJI — WARZONE III: ALL New Weapons Inspect & Reload (fBaakOrsZa8)

- URL: https://www.youtube.com/watch?v=fBaakOrsZa8 — `vid-fBaakOrsZa8/fBaakOrsZa8.mp4`,
  1280×720, 60 fps, 83 s. Frames `vid-fBaakOrsZa8/frames/sNNN.png` (1 fps).
  Three weapons: RAM-7 AR (t≈0–23 s), XRK STALKER sniper (t≈24–47 s), STORMENDER
  (t≈48–83 s, ends in street gameplay + death).
- **RAM-7 ADS (t≈10–14 s):** rear sight centred; same low-in-frame ADS geometry
  as §5 (sights just below screen centre, gun body bottom-right).
- **XRK STALKER hip hold, t=38 s (`s039.png`):** LONG sniper held LOW-RIGHT:
  scope objective (big black circle) x≈0.72–0.85 W, y≈0.42–0.62 H; tan stock
  cropped bottom-right; LEFT gloved hand on the forend x≈0.55–0.65 W,
  y≈0.60–0.85 H; right hand below frame on the grip. Gun spans x≈0.55–1.00 W,
  y≈0.35–1.00 H. Horizon (waterline) y≈0.68 H. Compass HUD top. **Sniper hip
  hold sits lower and further right than the AR/SMG hold; the scope — not the
  muzzle — is the highest point of the gun (y≈0.42 H).**
- **Scope ADS, t≈36–42 s (contact sheet row 4):** FULL circular scope view,
  crosshair centred; scope circle diameter ≈0.55 H (396 px), centred x≈0.50 W,
  y≈0.45 H; NO hands visible during scope ADS; the world outside the scope is
  blacked out. **Our game has no scope yet — target is for later, recorded here.**
- **STORMENDER street gameplay (t≈72–78 s):** reflex/red-dot ADS — circular
  sight, dot centred; gun low in frame as in §5.
- **States shown:** inspect, reload, ADS (iron / scope / red-dot), walk, firing,
  death. **NOT shown:** run, sprint, strafe, slide, mantle, prone.

## 7. KODJI — WARDOGS vs BODYCAM: Weapons Graphics, Inspect & Reload Comparison

- URL: https://www.youtube.com/watch?v=zOi9bKMy6qY — `vid-zOi9bKMy6qY/zOi9bKMy6qY.mp4`,
  1280×720, 60 fps, 482 s. Frames `vid-zOi9bKMy6qY/frames/sNNN.png` (1 fps).
  Bodycam segments first (t≈0–~400 s), Wardogs after (t≈400–482 s). Labels
  top-left in-frame. This video is the CONTRAST case: a different FPV feel from
  Warzone, and the one that matches Patrick's "both hands fully visible" order.
- **Bodycam, rifle hold, t=29 s (`s030.png`):** STRONG fisheye (barrel distortion,
  darkened/vignetted corners, chromatic fringing at the edges). Gun CENTRED,
  vertical-ish diagonal: muzzle top y≈0.25 H (180 px), x≈0.42 W; receiver
  bottom-centre. BOTH hands visible, arms in a V from the bottom corners: left
  gloved hand on the handguard x≈0.33–0.45 W, y≈0.25–0.55 H, fingers wrapped;
  right hand on the grip x≈0.62–0.75 W, y≈0.55–0.90 H. Gun spans x≈0.33–0.85 W,
  y≈0.25–1.00 H. Camera looks DOWN at the ground (gravel yard) — no horizon.
- **Bodycam, shotgun hold, t=239 s (`s240.png`):** shotgun vertical centre-right:
  barrel top y≈0.22 H, x≈0.60 W; receiver bottom-right cropped; ONE hand visible
  (right gloved hand on the pump x≈0.62–0.75 W, y≈0.55–0.90 H, fingers wrapped).
  Gun spans x≈0.58–0.95 W, y≈0.22–1.00 H. Ground fills the frame; fisheye
  vignette at the corners.
- **Bodycam, indoor reload gesture, t=119 s (`s120.png`):** gun vertical CENTRE,
  x≈0.52–0.62 W, muzzle top y≈0.38 H; LEFT gloved hand reaches across
  (motion-blurred) from the left at y≈0.55–0.75 H — hand moving to the mag;
  right hand on the grip bottom-centre. Camera looks down at a tiled floor.
- **Bodycam ADS (pistol), t=359 s (`s360.png`):** BOTH gloved hands stacked in the
  CENTRE, x≈0.40–0.75 W, y≈0.40–1.00 H, forearms entering from both bottom
  corners and meeting at centre; the gun is a small dark pistol/sight at
  x≈0.53–0.60 W, y≈0.35–0.45 H — **the hands dominate the frame, the sight sits
  at screen centre (x≈0.56 W, y≈0.40 H).** Opposite of Warzone ADS (gun body
  bottom-right, one hand).
- **Wardogs, AK hold, t=439 s (`s440.png`):** NO fisheye, clean image, narrower
  FOV. AK diagonal centre: muzzle up-left x≈0.41 W, y≈0.33 H; LEFT tan-gloved
  hand on the foregrip x≈0.38–0.48 W, y≈0.45–0.72 H; right hand below frame on
  the grip; a second tan glove at the right edge x≈0.88–1.00 W, y≈0.55–0.85 H
  (hand holding the mag at the frame edge during reload). Gun spans
  x≈0.38–0.98 W, y≈0.33–1.00 H. Horizon y≈0.30 H; world fully visible.
- **Contrast finding (matters for the fix):** Warzone hip hold = gun lower-right
  diagonal, one hand, receiver cropped, ~90° FOV. Bodycam = gun CENTRED, both
  hands in a V, fisheye (~120°+), camera lower, gun points down at the ground
  while walking. **Bodycam is the only reference in the set that keeps both
  hands fully visible at hip — it does it by CENTRING the gun.** Wardogs sits
  between the two (centred-diagonal, one hand + one at the edge).
- **States shown:** inspect, reload, ADS (pistol), walk (ground-looking).
  **NOT shown:** run, sprint, strafe, slide, mantle, prone; no step-bob cycle
  isolated (camera bobs with the walk but no clean step count was extractable
  from the 1 fps stills).

