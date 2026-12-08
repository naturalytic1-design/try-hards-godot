# State

Stage: HANDS REBUILD (post-r4). Judge passed r4 (GO, 616/616) but Patrick rejected the hands — placements weird, hands ~3–4x too small, no gloves, one static pose. Warzone hands study done (HANDS-STUDY.md): the measurement source for this round.
Next: Stream A (Blender) rebuilds hands — bigger (camera-closer lever), gloves + finger separation, per-state poses, arms-only rig to kill the torso blob. Then Godot integration stream (viewmodel camera closer, per-state pose wiring, HIP retune to the spec: muzzle (0.45–0.50W, 0.40–0.45H), barrel through crosshair ≤5 px, hip gun near-vertical 10–20° off vertical), then fresh capture stream (complete MP4, labelled, bots-off), then a separate independent judge re-watches with frame measurements against the spec targets and re-runs GUT. MP4 back to the main agent; no Drive, no APK link.
Open risks:
- Stream A scope is large (gloves, per-state poses, arms-only rig) — the riskiest unknown is whether the camera-closer lever keeps framing (gun ≥0.30W × 0.48H, receiver cropped bottom-right) without breaking the tac/slide poses.
- GUT baseline 616/616 (round 4 judge clean rerun). One known timing flake: test_bot_shoots_player_facing_it (health 100.0 vs 95.0 under VM load) — passes on clean rerun.
- Headless import leaves untracked .import churn in the worktree (kaykit .gltf.import) — harmless.
- Warzone video/channel study is CLOSED for this round — the hands study (HANDS-STUDY.md) is the measurement source; do not re-open the channel survey.
- Flat-beige ground (arena_pvp.gd:897 Image.load_from_file fails in export; fix is load()) still open from r3/r4 — NOT this round's scope unless it blocks the judge.

To continue: read project.md, decisions.tsv and this file, then `git log --oneline -10`.
