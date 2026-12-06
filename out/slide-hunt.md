# Slide Hunt — Try Hards BUILD 10 (SlideHunt stream)

Date: 2026-12-06. Branch: `100x/pvp-rebuild`. Rig source of truth:
`~/workspace/rust-game/assets/character-cinevva-wz-adjusted.glb`,
MD5 `0ae531c7a1cfc009ba74d70189796125` (verified matches).

## Verdict up front

1. **No video anywhere shows a real person doing the EXACT Warzone slide**
   (feet-first, ONE hand on the floor, WEAPON in the other hand, full body
   visible). This survived a focused hunt across YouTube, Instagram and
   Facebook (~15 search rounds, 8 videos downloaded and frame-vetted). Every
   real-person slide found is a KNEE-slide with the weapon held two-handed
   (aiming). The hand-on-floor asymmetry exists only in the game animation
   itself. **Keyframe the slide from the references below and add the planted
   hand from the game's own reference — do not wait for a real clip of the
   exact pose.**
2. **Best new find: Chris Caputo's paintball slide-cancel** (Instagram,
   https://www.instagram.com/reel/DSDVEpSj8C1/) — the cleanest third-person
   slide for keyframing: single player, slow motion, full body, bright sun,
   slide ≈ 3.5–6.0 s. Marker two-handed, so it still isn't the exact pose.
3. **Big licence finding: the slide still has NO legal AI-mocap input** — every
   slide clip is Standard licence (reference only). But the **mantle DOES**:
   DVIDS 955921 is U.S. Army public-domain footage, so it is free to use as
   an AI-mocap input. **Run the mantle through Rokoko first, not the slide.**
   The jump gap is partly closed the same way: FC-11 (Wikimedia Commons,
   public domain) has a running-leap shot, 3:55.6–4:02.7.
4. **The Rokoko upload is a BROWSER step and is NOT done.** Everything up to
   it is prepared below (best clips, exact windows, trim + upload + retarget
   steps). It waits on the main agent. Plask free is NON-COMMERCIAL — never
   use it. DeepMotion free is also non-commercial — never use it.

## 1. How this hunt ran (and what changed mid-hunt)

- Spawned as a YouTube-only hunt. While running, Patrick lifted the source
  rules twice: first Instagram approved (no login needed), then "use any
  useful video from any source, pick the best ones". The final brief extends
  the hunt to EVERY animation, not just the slide.
- Prior work built on, not duplicated: the VideoMocap picks (commit
  `eb4347b`, `out/video-mocap-test.md`) and the 10 final picks the main agent
  already sent to the owner. This report adds what is NEW: 2 new slide
  candidates, frame-vetting of 4 slide picks, verification of the 3 sunhart
  sprint reels, the DVIDS mantle video, the Fall Girl collapse reel, and the
  FC-11 jump candidate — plus per-move time windows and the licence verdict.
- Verification honesty: I cannot watch video myself and cannot operate a
  live browser. What I did instead: opened pages (title/description/author/
  date), pulled metadata with yt-dlp (title/uploader/duration/licence
  field), downloaded 8 videos and read their frames via ffmpeg contact
  sheets + individual frames. "Page opened" / "downloaded + frame-vetted" /
  "metadata only" is stated per link. Anything I did not download is marked
  as such — its window is from the page/summary, not from frames I saw.

## 2. New links found (not in any earlier list)

| Link | What it shows | Verdict | How verified |
|---|---|---|---|
| https://www.instagram.com/reel/DSDVEpSj8C1/ — "Rate the slide cancel", Chris Caputo (@chriscaputo14) | Single paintball player, outdoor turf, bright sun, slow motion. Runs toward camera, drops to one knee, slides across turf with gold-barrel marker held up aiming, rises to feet. Slide ≈ 3.5–6.0 s of a 9.8 s clip. | **PICK — best clean third-person slide for keyframing.** Marker two-handed, so not the exact Warzone pose. Slow-mo: re-time for the game, do not feed slow-mo to AI mocap as-is. | Page opened + downloaded + frame-vetted (contact sheet + frames). Standard licence — reference only. |
| https://www.instagram.com/reel/DSIuNGVEuFi/ — slide elimination, HOSTILE AIRSOFT | Indoor paintball arena, player rises from behind an obstacle and slides while holding a marker, aiming at a second player ("sliding into that last elimination"). | Candidate, not a pick. | Page opened + summary-verified. NOT downloaded/frame-vetted. Standard licence — reference only. |
| https://www.youtube.com/shorts/IABRXFQQIdw — "SLIDE CANCEL IN REAL LIFE... #Paintball #Airsoft #Shorts", CJK | Real player on an outdoor paintball field runs, drops into a low knee-slide with marker shouldered, pops up behind a bunker. Slide ≈ 3.6–4.4 s of a 5.3 s clip. | Near-miss (one line): knee-slide, marker two-handed, not the exact pose. | Page opened + downloaded + frame-vetted (frames at 4.0/4.4 s). Standard licence — reference only. |
| FC-11 Obstacle Course B-Roll Part 1 (2011), https://findanyfootage.com/films/fc-11-obstacle-course-b-roll-part-1-2011 (Wikimedia Commons) | U.S. military B-roll, Fuerzas Comando 2011. Shot 609383 (3:55.6–4:02.7): soldiers running and leaping over low obstacles. Shot 609390 (4:32.7–4:43.2): soldier jumping over a wooden obstacle wall. Shot 609371 (1:51.8–2:01.7): soldier jumping down from an elevated frame. | **JUMP candidate — public domain, AI-mocap-legal once frame-checked.** Closest thing to a plain running jump found. Trimmed MP4 per shot available from Find Any Footage. | Page opened, shot list quoted. Full reel NOT downloaded. Verify shot 609383 by downloading + frame-check before any Rokoko run. |
| https://www.instagram.com/reel/DPhWJxOiP5T/ — DDG slide-cancel fail, StreamCreamTv | Streamer attempts a real-life slide cancel and tumbles (Peter Griffin fall). | Rejected: a fail/tumble, not a clean slide. | Search-result summary. Not downloaded. |

Also checked and rejected: "When You Forget to Slide Cancel IRL (Airsoft)"
(https://www.youtube.com/watch?v=6nGibU2RSGY, Captain Buddy, 8 s) — the
description confirms it is "just a little spill", a fall, not a controlled
slide. The "HOW TO PLAY COD WARZONE" staircase meme
(https://www.facebook.com/reel/908226445269694/, Cane John, 13.5 s) is a
tumble, not a clean slide — reference only. The @evaderszn Diablo reaction
(https://www.instagram.com/reel/DRtpK80jkt4/) is the SAME Diablo footage as
pick #1, not new material.

Search terms tried (YouTube / Instagram / Facebook): tactical slide rifle,
speedqb sliding tutorial, warzone slide real life one hand on ground rifle,
knee slide rifle drill, slide cancel real life airsoft, airsoft sliding
tutorial, combat slide drill tactical movement, powerslide airsoft CQB,
omnimovement real life slide, speedsoft slide movement gameplay, "slide
cancelling irl" instagram reel, "slide cancel" irl real life instagram reel
airsoft, "Diablo" airsoft "Rebirth Island" slide, parkour jump landing
tutorial, soldier jumping obstacle wall, standing/vertical jump slow motion
athlete. Instagram/Facebook search surfaces mostly reposts and reaction
videos of the same 2–3 clips (Diablo, world.clips6, Hollow Point) — the
meme pool is small and heavily recycled.

## 3. Per-move clip prep (slide first)

Local working copies (outside the repo, not committed, not game assets):
`~/workspace/mocap-src/` — `ig-DSDVEpSj8C1.mp4`, `ig-DfcjzDiMBe1.mp4`,
`ig-Dd_0Dm7MsXd.mp4`, `fb-2137610943668619.mp4`, `ig-DW7RerDDRqf.mp4`,
`yt-IABRXFQQIdw.mp4`, `ig-DcauZKsKHiu.mp4`, `ig-DOyn7-CERs0.mp4`,
`dvids-955921.mp4`; contact sheets + frames in
`~/workspace/mocap-src/frames-slidehunt/`.

### SLIDE — hand-keyframe (no legal AI-mocap input exists)

- **Caputo** (IG DSDVEpSj8C1, 9.8 s): slide **3.5–6.0 s**. Cleanest
  third-person slide: slow-mo, full body, good light, camera follows.
  Marker two-handed. Re-time from slow-mo to game speed (~1–1.5 s).
- **Hollow Point #1** (IG DfcjzDiMBe1, 13.9 s): first slide **2.0–3.5 s**
  (run → drop to knee-slide → kneel fire). Rifle in hand, outdoor gravel.
- **Hollow Point #2** (IG Dd_0Dm7MsXd, 12.4 s): slide **0.5–1.5 s**
  (run → low slide → kneel, then prone behind barricades). Rifle in hand.
- **Aggo Play / Diablo** (FB 2137610943668619, 29.8 s): reaction video —
  streamer PiP on top half most of the time, captions overlaid. Underlying
  slides ≈ 6–8 s, ≈ 15–17 s (double slide), ≈ 26–28 s. Small in frame,
  cuts. Vibe reference only.
- **world.clips6** (IG DW7RerDDRqf, 14.7 s): first-person, dark, toy
  blaster. No body visible — not a pose reference.
- **Warzone timing** (YT MUbSk8GJQgg, Ekota, 21:08, in-game): slide-cancel
  2:09, slide to prone 3:31, slide to prone through door 14:03, movement
  combos 16:32. Timing only.
- Keyframe recipe: legs + torso from Caputo/Hollow Point (knee-slide,
  body low, forward momentum); weapon arm held ready from Hollow Point
  (rifle up, two-handed); the planted hand is NEW — take it from the
  in-game Warzone slide (pick #5) and the current in-game clip's ground
  hand, i.e. one hand down, weapon in the other. Do NOT wait for a real
  clip of the exact pose — after this hunt, none is known to exist.

### TACTICAL SPRINT — hand-keyframe

- **sunhart** (IG DcauZKsKHiu, 160 s): third-person run **14–26 s** (runs
  away from camera down a grass path, full kit ~30 lbs, back view), POV
  run 26–32 s, fires AK then pistol 40–60 s. Back view + POV cut = keyframe
  reference, poor mocap input. Backups DbGEQCcKExw / DdkBItmKwZJ
  (metadata-verified only, not frame-vetted).

### DROP-SHOT / PRONE — hand-keyframe

- **Tactical Shooting Positions** (YT l4bKNAqZP94, Range 11 Tactical,
  5:49): standing → kneeling → prone, 5 rounds each. Pin exact seconds on
  re-watch. The earlier Brokos drill (jwZw43NpT30, RECOILtv, 1:56) remains
  the cleaner single-shooter drop-shot; use Brokos for the move, l4bKNAqZP94
  for the transitions.

### MANTLE — AI-MOCAP-LEGAL (run this through Rokoko FIRST)

- **DVIDS 955921** (2:48, 4K, PUBLIC DOMAIN): shot list windows — climb
  over obstacle **0:12–0:20**, climb over log 0:18–0:23, inverted wall
  **0:31–0:37**, climb obstacle 1:27–1:32, climb net 1:37–1:42, climb down
  net + fall on cushion 1:44–1:50. Frame strip checked at 0:12/0:18/0:31/
  1:27/1:37 — soldiers climbing over obstacles/logs/walls confirmed.
  Trim 0:12–0:20 (≈ 2–3 s after tightening) as the first Rokoko input.

### DEATH / COLLAPSE — hand-keyframe

- **Fall Girl** (IG DOyn7-CERs0, 16.6 s): kitchen-floor collapse
  **4.5–6.5 s** (man steadying her), bathroom drop 6.5–8 s, stair tumble
  8–9.5 s, then slow-mo replays. Montage, cuts, second person in frame,
  medium/close framing — visual reference for how a body collapses, poor
  for mocap. The earlier Ruustic judo side-fall (rMds59dFM8I) remains the
  cleaner single-person collapse reference.

### JUMP — partly closed (public-domain candidate)

- **FC-11 shot 609383** (3:55.6–4:02.7, 7.1 s): soldiers running and
  leaping over low obstacles — closest to a plain running jump. Public
  domain, so AI-mocap-legal AFTER a download + frame-check. Shot 609390
  (4:32.7–4:43.2): jump over a wooden wall. Shot 609371 (1:51.8–2:01.7):
  jump down from an elevated frame (landing). No clean single-take plain
  jump was found on YouTube/Instagram/Facebook; the earlier StormFreerun
  landing tutorial (fRenDRUjtyU) remains the jump/landing reference.

### ADS / IDLE / RIFLE DRILLS / MOVEMENT — hand-keyframe

- Ronin Tu Lam (kUH84f34nz0, 23:21), Instructor Zero Yankee Hostile
  (ng4DofEr1IA, 3:50), VTAC 9-Hole (teoDcbe9u3A, 2:57), D.O.P.E. Drill
  (XgCiKBr0Enw, 29:55). All Standard licence, metadata-verified. Pin
  per-drill segments on re-watch.

## 4. Rokoko route — exact steps (from `out/video-mocap-test.md` §3)

Route: **Rokoko Vision (Rokoko Create, free Starter, commercial use OK)**.
FBX export with a Mixamo skeleton preset → Blender cleanup → retarget to
the 72-joint Cinevva rig (`mixamorig_*` bones) → import into Godot.
**Plask free is NON-COMMERCIAL (Plask ToS, https://plask.ai/en-US/docs/100002)
— never use it. DeepMotion free is also non-commercial — never use it.**
Backup tool: Autodesk Flow Studio free (300 credits/month, FBX export,
commercial use OK on all tiers).

1. Trim the clip to the single move with ffmpeg (keep the full body in
   frame the whole time; 720p+). Mantle first: DVIDS 955921, 0:12–0:20
   (≈ 2–3 s after tightening). Jump second, once FC-11 shot 609383 is
   frame-checked. Example trim:
   `ffmpeg -ss 12 -i dvids-955921.mp4 -t 3 -vf scale=1280:-1 -c:v libx264 -crf 18 mantle-trim.mp4`
   (adjust `-ss`/`-t` to the exact move after watching the trim).
2. Keep the licence evidence with the clip (DVIDS page + shot list; the
   file is a U.S. Army video = public domain).
3. **BROWSER STEP (main agent — not done, cannot be done by a subagent):**
   sign in to Rokoko Create (free Starter account; do not create one on
   the owner's behalf without his go-ahead) → Vision AI → upload the
   trimmed clip → process (counts against the 30 s/month free allowance).
4. Export FBX with the **Mixamo skeleton preset**. Download the FBX the
   same day (1-month cloud storage on free).
5. Blender cleanup: the mantle is a hands-on-obstacle, legs-through move —
   expect hand/ground contact jitter and limb occlusion; clean the hand
   contacts and the leg swing before retargeting.
6. Retarget to the 72-joint Cinevva rig (`mixamorig_*` bones; rig MD5
   above) and import into Godot; check the mantle reads: hands on the
   obstacle, legs through, land and recover.
7. Do NOT spend the Rokoko 30 s/month on any Standard-licence clip. Every
   slide/sprint/drop-shot/collapse/ADS clip in this hunt is Standard
   licence — hand-keyframe those. Only DVIDS (mantle) and FC-11 (jump,
   after frame-check) are legal AI-mocap inputs.

Known limits of single-camera AI mocap (honest): it fails or degrades on
hidden limbs, the body turning away, cuts, and fast ground contact. The
DVIDS mantle shots are single-person and mostly static-camera, but the
obstacle itself occludes the legs mid-climb — expect cleanup in Blender.
The sunhart sprint (back view + POV cut) and the Aggo reaction video
(overlay + cuts) would both fail as mocap inputs even if their licences
allowed it.

## 5. Files

- `SOURCES.md` — slide-hunt + full move list section: all 15 picks + new
  finds, licences, windows, vetting method.
- This report: `out/slide-hunt.md`.
- Working downloads + contact sheets (outside the repo, not committed):
  `~/workspace/mocap-src/` — `ig-*.mp4`, `fb-*.mp4`, `yt-IABRXFQQIdw.mp4`,
  `dvids-955921.mp4`, `frames-slidehunt/*-sheet.png`, `slide-t*.png`,
  `dvids-mantle-strip.png`.
