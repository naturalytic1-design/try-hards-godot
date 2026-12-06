# Video Mocap Test — Try Hards BUILD 10 (VideoMocap stream)

Date: 2026-12-06. Branch: `100x/pvp-rebuild`. Rig source of truth:
`~/workspace/rust-game/assets/character-cinevva-wz-adjusted.glb`,
MD5 `0ae531c7a1cfc009ba74d70189796125` (verified matches).

## Verdict up front

1. **The slide is ready to build by hand-keyframing** from the YouTube
   reference below. The AI-mocap pipeline test could NOT be run: every
   YouTube video found is Standard-licence (reference only), and no
   Creative Commons video exists for any move in this search. Using one
   as an AI input would be a licence violation, so the test stays blocked
   until a CC/free clip is found or Patrick approves another source.
2. **Plask free is NON-COMMERCIAL — do not use it for this game.** The
   route switches to **Rokoko Vision (free Starter, commercial use OK)**,
   with Autodesk Flow Studio free as backup. Exact browser steps are
   documented in §3 so the upload can be done the moment a licensed clip
   exists.
3. **Recommendation: hand-keyframe the slide first** (the priority move),
   then drop-shot, then mantle. Do NOT wait for AI mocap — the licence
   gate, not the tool, is the blocker, and the references are good enough
   to keyframe from.

## 1. Tool evaluation — done and verified from the vendors' own pages

### Plask Motion — REJECTED (licence)
- Free tier (from Plask's own pricing page): 15 s/day capture, full
  body + hand, multi-person, FBX / GLB / BVH export, 1 GB storage.
- **Commercial use: NO on free.** Plask Terms of Service
  (https://plask.ai/en-US/docs/100002, last updated 2023-04-05):
  "You may only utilize the Service for personal non-commercial use."
  Commercial use is reserved to "Paid Users who subscribe to the
  Commercial subscription plan" — a plan the pricing page does not even
  list (Freemium / Standard $18-mo / Pro $50-mo only). The FAQ's "you
  own the IP in animations you create" does not override the ToS
  default. Do not ship Plask-free mocap.
- API: public API exists (https://pose-api.plask.ai, docs
  https://plask.ai/en-US/docs/8) but needs a paid account + API key +
  paid credits. No free CLI route an agent can run; no sign-ups on the
  owner's behalf.

### Rokoko Vision (Rokoko Create) — PICKED (free, commercial OK)
- Free Starter, free forever: 30 s/month Vision AI video-to-motion,
  FBX export with a **Mixamo skeleton preset** (matches our
  `mixamorig_*` rig directly), unlimited text-to-motion, 5 Studio
  imports/month, 1 month cloud storage. BVH export needs Basic
  ($10/mo billed annually); custom character import needs Basic+.
- **Commercial use: YES on free.** Rokoko Create FAQ: "all generated
  data with text-to-motion and with video-to-motion can be used
  commercially". Rokoko Services Terms 3.1/6.3: Rokoko does not claim
  ownership; the user retains all rights to User Content.
- Limit that matters: 30 s/month is enough for ~10 moves a month
  (a slide is ~1–2 s, a drop-shot ~1–2 s, a mantle ~2–3 s) if the clip
  is trimmed to the move first. A 1-month cloud-storage limit means:
  download the FBX the same day.

### Autodesk Flow Studio — BACKUP (free, commercial OK)
- Free: 300 credits/month (~30 s mocap), FBX export (no BVH),
  commercial use on all tiers per Autodesk's terms. Free rendered
  video is watermarked 720p — that watermark is on the VIDEO output,
  not on the FBX mocap data.

### DeepMotion — REJECTED (licence)
- Free tier is non-commercial (personal projects only). Do not use it
  for this game.

### Move AI — not picked
- Free: 30 one-time credits, videos ≤30 s, iPhone app / API, exports
  FBX / USDC / USDZ / .blend (no BVH for Move One). One-time
  allowance, so it cannot be the pipeline.

## 2. Vetted video list — YouTube only (Patrick's order, 2026-12-06)

Licence method: `yt-dlp --dump-json` returns a CC licence string for
CC videos and nothing for Standard-licence videos. **All 21 videos
checked returned no licence field**; the 8 YouTube pages opened show
no CC notice. **No Creative Commons video was found for any move.**
Every video below is therefore **Standard YouTube Licence — visual
reference for hand-keyframing ONLY, never an AI mocap input.**
Full source + licence table is in `SOURCES.md` (video-mocap section).

### FINAL PICKS

| Move | Link | Uploader / duration | Vetting |
|---|---|---|---|
| **Slide** (priority) | https://www.youtube.com/watch?v=3obl1jzIomI — "SpeedQB SLIDING 101!!!" | n00b soft (Taiwan SpeedQB), 7:06 | Page opened + downloaded + frame-vetted (contact sheets at 1 frame/6 s and a dense 1 fps sheet over 2:30–4:10). Dedicated sliding breakdown; real players sliding low across indoor courts with rifles, third-person angles. Slide demos in gameplay inserts ~2:30–4:10. Tutorial with cuts + talking head — hand-keyframe reference, NOT a mocap take. |
| **Drop-shot / prone** | https://www.youtube.com/watch?v=jwZw43NpT30 — "Dan Brokos - Standing to Prone Carbine Drill" | RECOILtv, 1:56 | Page opened + downloaded + frame-vetted. Standing → kneel → prone → fire → recover, single shooter, outdoor range, good light, mostly static camera. Best drop-shot reference found. |
| **Mantle / climb over wall** | https://www.youtube.com/watch?v=jSADPOMxQHA — "Kong Vault Tutorial" | Parkour Community Teahouse, 1:00 | Page opened + downloaded + frame-vetted. Run, hands on obstacle, legs through, land; single person, side view dominant. Closest parkour vault to a wall mantle. |
| **Tactical sprint** | https://www.youtube.com/watch?v=up8ZN_PLgiU — "Running with a Carbine - Haley Strategic D5 Carbine" | Shofar Defense, 6:40 | Page opened, metadata-verified. Running with a carbine in high/low port, Haley Strategic D5 course. |
| **Jump / landing** | https://www.youtube.com/watch?v=fRenDRUjtyU — "Basic Landing Tutorial \| Learn Parkour" | StormFreerun, 4:58 | Page opened, metadata-verified. Fundamental jump landing techniques, single demonstrator. |
| **Death / collapse** | https://www.youtube.com/watch?v=rMds59dFM8I — "How to do a STUNT FALL (Judo Side Fall)" | Ruustic (stuntman Rustic Bodomov), 6:18 | Page opened, metadata-verified. Judo side fall into a stunt fall, single person, instructional. |
| **ADS / idle** | https://www.youtube.com/watch?v=WzIrxnj2KF4 — "Master Basic Rifle Positioning: Low Ready" | E3 Firearms Association, 3:45 | Page opened, metadata-verified. Low ready → shoulder → on-target rifle positioning, standing. |
| **Warzone timing** | https://www.youtube.com/watch?v=HjlRyvwdmVA — "How To Become a MOVEMENT Demon on Warzone" | Crashers, 3:49 | Page opened, metadata-verified. In-game Warzone slide + slide-cancel — for move TIMING only, never mocap input (Activision game footage). |

### SHORTLIST (backups — metadata-verified via yt-dlp, page NOT opened)

- Slide: https://www.youtube.com/watch?v=bN2L4wZoL_4 — "Airsoft Skill Gaps
  Are Crazy | Speedsoft Tournament Practice", Valiant Airsoft, 8:43.
  Downloaded + frame-vetted: almost all first-person GoPro, only a few
  third-person slide glimpses. Weak backup.
- Drop-shot: https://www.youtube.com/watch?v=UQyKgBWbTsE — "Dropping to
  Prone - Training Drills EP.22", The Tactical Rabbi, 3:26.
- Mantle: https://www.youtube.com/watch?v=t-WQINn-HRU — "Step Vault -
  Learn Parkour", 2:31; https://www.youtube.com/watch?v=9E-QcfGC0rQ —
  "How to DASH VAULT - Parkour Tutorial", 2:46.
- Sprint: https://www.youtube.com/watch?v=nalma_MtAaE — "The Tactical
  Games: GTI 2021 Sprint Bryan Oten", Central VA NAAGA, 2:52.
- Jump: https://www.youtube.com/watch?v=EJb-pkmv-7Y — "How To Do
  Parkour: Landing tutorial", Zoic Nation, 2:49.
- Collapse: https://www.youtube.com/watch?v=ZVzzJ4xDgoE — "How to Fall
  Safely - 3 Breakfall Techniques", GMB Fitness, 4:08.
- ADS: https://www.youtube.com/watch?v=fyM72pMzX7k — "Shooting Stance
  & Grip", UF PRO, 7:17.
- Warzone: https://www.youtube.com/watch?v=kQPN0N38q64 — "The ULTIMATE
  Warzone Movement Guide", Zyro, 52:52.

### REJECTED after checking

- https://www.youtube.com/watch?v=Dj8PcjxlkyQ — "Airsoft - Ball Pit &
  Slide at Airsoft Game" (Airsoft CamMan, 0:51). The "slide" is a
  PLAYGROUND slide + ball pit at an airsoft venue, not a movement
  slide. Page opened; description confirms.
- DVIDS route — dropped on Patrick's order. Checked before the order:
  1031513 (Fort Bragg marksmanship course — standing fire only, no
  slide), 954103 (battle-drill B-roll — wide multi-person shots,
  moving camera), 957988 (obstacle course — downloaded, not vetted).
- Mixkit 855 baseball slide — ground-level head-on camera, player runs
  at the lens, dirt covers it. Not mocap-usable.
- Pexels 6008792 "Man Going Down a Wall" — page verified, download
  blocked by Cloudflare 403.

## 3. Pipeline test — status: BLOCKED ON LICENCE (not on the tool)

**What was done and verified:**
- Tool route verified from the vendors' own pages (Plask ToS → rejected;
  Rokoko FAQ/terms → picked; Flow Studio terms → backup). §1 above.
- Slide reference found, downloaded, frame-vetted (see §2). Downloads
  live outside the repo at `~/workspace/mocap-src/` (not committed,
  not game assets).
- A first trimmed slide clip (178–186 s of the SpeedQB tutorial) was
  checked frame by frame and REJECTED as a reference cut — it is
  mostly the instructor talking at a table, with only a brief slide
  insert. Deleted, not shipped. Lesson recorded: the tutorial's slide
  demos are short inserts inside talking segments; the animator should
  use the 2:30–4:10 window, not one 8 s trim.

**What is NOT done — the one browser step:**
No AI mocap run exists because no licensed input clip exists. When a
Creative Commons (or otherwise clearly free) clip is found, the exact
steps are:
1. Trim the clip to the single move (slide ≈ 1–2 s; keep the full
   body in frame the whole time; 720p+). Trim with ffmpeg; keep the
   CC licence evidence (metadata + page screenshot) with the clip.
2. In the browser, sign in to Rokoko Create (free Starter account;
   needs an account — do not create one on the owner's behalf without
   his go-ahead).
3. Vision AI → upload the trimmed clip → process (counts against the
   30 s/month free allowance).
4. Export FBX with the **Mixamo skeleton preset**. Download the FBX
   the same day (1-month cloud storage on free).
5. Blender cleanup: the slide is a low, fast, ground-contact move —
   expect foot/ground penetration and hand jitter; clean the hand
   contact (one hand planted) and the weapon arm before retargeting.
6. Retarget to the 72-joint Cinevva rig (`mixamorig_*` bones; rig MD5
   above) and import into Godot; check the slide reads: one hand on
   the floor, weapon held ready in the other, body low and sliding.

**Known limits of single-camera AI mocap (honest):** it fails or
degrades on hidden limbs, the body turning away, cuts, and fast
ground contact. The SpeedQB tutorial fails on cuts alone, so even if
its licence allowed it, it would be a poor mocap input — it is a
hand-keyframe reference, full stop.

## 4. Recommendation

1. **Hand-keyframe the slide first** from the SpeedQB tutorial
   (3obl1jzIomI, 2:30–4:10 window). The current in-game slide already
   has BOTH hands trailing on the ground; the new work is the
   asymmetry Patrick specified — ONE hand planted on the floor,
   WEAPON held ready in the other hand. No reference clip has a rifle
   in hand; the weapon is parented in-game, so keyframe the arm as
   "holding ready" and let the weapon bone follow.
2. **Then drop-shot** (Brokos, jwZw43NpT30) and **mantle** (kong vault,
   jSADPOMxQHA) — both are the cleanest single-person, static-camera
   references found.
3. **Do not spend the Rokoko 30 s/month until a CC clip exists.**
   Re-run the licence check (metadata licence string + CC notice on
   the page) on any new candidate before uploading; a "creative
   commons" keyword search does NOT prove a CC licence — four such
   results were checked and all were Standard.
4. If Patrick wants the AI route unblocked faster, the cleanest path
   is a purpose-shot clip: one person, one static camera, good light,
   full body, doing the slide on a clean floor — shot by someone he
   knows, with their permission. That is the only way to get a
   licensed, mocap-grade slide clip without spending money.

## Files

- `SOURCES.md` — video-mocap section: every link above + licence +
  pick/shortlist/rejected status + the Plask/Rokoko/Flow Studio
  licence findings + the DVIDS-drop note.
- This report: `out/video-mocap-test.md`.
- Working downloads + contact sheets (outside the repo, not
  committed): `~/workspace/mocap-src/` — `yt-3obl1jzIomI.webm`,
  `yt-jwZw43NpT30.mkv`, `yt-jSADPOMxQHA.mkv`, `yt-bN2L4wZoL_4.webm`,
  `yt-*-sheet.png`, `yt-slide-dense-sheet.png`.
