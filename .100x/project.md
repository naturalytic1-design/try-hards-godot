# fpv-feel — FPV viewmodel feel: step bob + sway, both hands in frame, gun reads

## Brief
<!-- The owner's brief, word for word. -->
```
You are the Lead for ONE focused fix on Try Hards (Godot 4.7.2, Android,
com.tryhards.game) in ~/workspace/try-hards-godot, starting from HEAD (BUILD 13,
commit 1ce7169). Patrick has lifted the pause for THIS fix only. Everything else
stays paused (LAN discovery, HOST IP typing, heat, all other fixes). Use the 100x
workflow and the gamedev-pipeline skill; 100x run id fpv-feel-20261208-0105;
record skill use and stage mapping in .100x/decisions.tsv. You are a coordinator:
spawn child streams for disjoint work, never grade your own work — use a separate
independent judge subagent. Report back to me (the main agent) when done; do NOT
contact Patrick directly.

THE FIX (Patrick approved my verdict — this is the one thing to fix):
1. Step bob + sway tied to the stride. The gun must VISIBLY bob with each step
   and sway with movement, so it feels carried, not pasted on. Today the gun
   sits dead still while the world moves. Check whether the existing sway/bob
   path is actually live before building on it — AdditiveDriver was suspected
   dead in earlier builds; verify, do not assume.
2. Bring the viewmodel up into frame so BOTH hands are fully visible in walk,
   run, sprint, and strafe. Today the left hand is cropped by the bottom frame
   edge in walk, and the hands leave the frame in sprint. The tactical-sprint
   raise must keep both hands in frame.
3. The gun must read: the hands must be visible against it. The gun is dark
   gunmetal against bright ground and the fingers blend into it. Adjust the fill
   light / viewmodel lighting only as needed for the hands to read — do not
   redesign the gun model.

This is procedural viewmodel motion + pose/framing (use the existing UAL-rig IK
grip targets and the BUILD 12/13 viewmodel work as the base). No new animation
clips, no placeholders, ever.

DELIVERABLE — an MP4 of the fixed FPV, showing walk, run, sprint, and strafe
with hands on the gun and the bob/sway visible. To capture it you MUST build a
fresh APK and install it on Limrun (emulator capture only — this APK is for the
recording, nothing else). Do NOT upload anything to Drive and do NOT send Patrick
anything — the MP4 comes back to me and I deliver it. Capture at the highest
resolution the Limrun recorder supports (the old gameplay MP4 was only 808x360;
do better if the recorder allows). Save it under out/ with a clear name (e.g.
fpv-bob-sway-fixed.mp4). WATCH the MP4 yourself before reporting — confirm with
your own eyes that the bob is visible and both hands stay in frame in every state.

VERIFICATION: GUT tests must pass (add a regression test for the bob/sway +
framing if feasible). A separate independent judge subagent must WATCH the MP4
and confirm all four points: both hands fully visible in all four movement
states; bob/sway visibly tied to the steps; hands stay in frame during sprint;
no floating, detached, or clipping hands. The judge re-runs the relevant tests
itself.

SCOPE DISCIPLINE: only this fix. No LAN, no heat, no icons, no audio, no swap
changes, no other fixes. If you find other defects, list them in your report
for later — do not fix them here.
```

## Goal
Deliver an MP4 of the fixed first-person view showing walk, run, sprint, and
strafe with both hands fully in frame, the gun visibly bobbing and swaying with
the steps, and the hands reading against the gun — verified by GUT and by a
separate judge who watched the MP4. Not a shipped build: the APK exists only to
record the MP4, nothing is uploaded to Drive, nothing goes to Patrick from this
run.

## Read first
- ~/workspace/try-hards-godot/shooter-animation-guide-notes.md — the guide + the main-agent verdict this fix answers.
- ~/workspace/try-hards-godot/out/fpv-holding-gun.mp4 — baseline MP4 (45s, 808x360).
- ~/workspace/try-hards-godot/out/mg-base-fp-walk.png, mg-base-fp-run.png, mg-base-fp-sprint.png, mg-base-fp-strafe-left.png — baseline stills.
- scripts/viewmodel.gd, scripts/viewmodel_arms.gd, scripts/additive_driver.gd, scripts/twist_driver.gd, scripts/blend_engine.gd, scripts/player_movement.gd — the code under the fix.
- ~/workspace/custom-skills/gamedev-pipeline/SKILL.md — stage mapping (Stage 4/5/6/7).

## Rules
- Procedural viewmodel motion + pose/framing, not new animation clips.
- Verify the existing bob/sway path is live before building on it; never assume.
- One thing only: no LAN, no heat, no icons, no audio, no swap changes.
- No placeholders, ever.

## Riskiest unknown
Whether the existing sway/bob path (AdditiveDriver) is actually live in the
running game — earlier builds suspected it dead. First try answers: is the
driver invoked and does the viewmodel move with it? If no, the fix drives the
viewmodel from a live path instead of building on the dead one.

## Asks
- [ ] 1. Step bob + sway visibly tied to the stride (evidence: MP4 frames + GUT regression test).
- [ ] 2. Both hands fully visible in walk, run, sprint, and strafe, including through the tactical-sprint raise (evidence: MP4 + stills per state).
- [ ] 3. Hands read against the gun — fill-light/viewmodel lighting adjustment only (evidence: MP4 stills, hands distinguishable from the gun body).
- [ ] 4. MP4 at the best resolution the Limrun recorder supports (evidence: out/fpv-bob-sway-fixed.mp4, ffprobe).
- [ ] 5. GUT green + regression test for bob/sway + framing (evidence: GUT log).
- [ ] 6. Separate judge watches the MP4 and confirms all four points, re-running the relevant tests itself (evidence: judge report).
- [ ] 7. Report back to the main agent; nothing to Patrick from this run (evidence: this report).

## Scope
In: viewmodel bob/sway, viewmodel framing/pose, viewmodel fill light. Out:
LAN, HOST IP, heat, icons, audio, swap, any other fix. Platforms: Android
(Limrun emulator for the recording). Work lives in the worktree
~/workspace/try-hards-fpv-feel on branch 100x/fpv-feel from HEAD 1ce7169.
The recording APK is never delivered; the MP4 is copied to the main repo's
out/ for the parent agent.

## Test material
- Baseline: main repo out/fpv-holding-gun.mp4 + out/mg-base-fp-*.png (read only).
- Fresh APK built in the worktree with tools/build_apk.sh, verified with
  tools/verify_apk.sh + tools/planted_case.sh, installed on Limrun.
- GUT suite run headless in the worktree.

## Do not
- Do not touch the main repo's uncommitted BUILD 14 LAN changes (parked).
- Do not push to GitHub; do not upload to Drive; do not contact Patrick.
- Do not change renderer tokens (gl_compatibility) or minSdk claims.

## Assumptions
- The worktree is the clean BUILD 13 base; the main repo's parked LAN changes
  stay untouched.
- The Limrun recorder can beat the old 808x360; if not, best available is used
  and the limit is reported.
- The emulator shows bob/sway clearly enough to judge; a real phone is the
  final proof but is Patrick's, not this run's.

## Must not break
The two-hand grip: both hands stay on the gun (right on grip, left on
foregrip) through every movement state, with no floating, detached, or
clipping hands. Kind: visual + logic (grip targets + bob driver).

## Properties
- State: viewmodel offset (bob phase, sway offset) + grip targets, per
  movement state (walk/run/sprint/strafe).
- Transitions: bob phase advances only while the stride advances; sway follows
  movement direction; tac-sprint raise keeps hands in frame.
- Preconditions: player moving on ground with a weapon equipped.
- Postconditions: after N steps, bob has completed N cycles; hands remain
  within the viewport in all four states.
- Invariants: grip targets stay attached to the weapon sockets; no hand leaves
  the frame; gun never detaches from the hands.
- Liveness: bob/sway update every physics frame while moving.

## Moment
Patrick watches the MP4 and the gun finally looks carried — it rises and falls
with each step and both hands stay on it through every move, like Warzone.

## Judge focus
1. Are both hands FULLY visible in walk, run, sprint, and strafe?
2. Is the bob/sway visibly tied to the steps (not a static gun, not random shake)?
3. Do the hands stay in frame through the tactical-sprint raise?
4. Do the hands read against the gun, with no floating, detached, or clipping?

## Stack and run
Godot 4.7.2, Android ARM64, Limrun emulator. Run: GUT headless in the
worktree; APK via tools/build_apk.sh; record on Limrun.

## Modifiers
none

## Pre-flight
- Goal: fixed FPV feel on MP4 (bob/sway + both hands in frame + gun reads).
- Asks: none open — the brief is explicit and Patrick approved the verdict.
- Moment: the gun looks carried, not pasted on.
- Riskiest unknown: whether the existing bob/sway path is live.
- The one thing that must not break: the two-hand grip in all four states.
- Number phrases: none.
- Time: no clock set; finish when the judge confirms the MP4.
