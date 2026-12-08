---
name: gamedev-pipeline
description: "One pipeline for building Try Hards (Godot 4.7.2 Android FPS) from idea to shipped APK, merging three skill repos — awesome-gamedev-agent-skills (Godot 4.7 engine skills), ForgeSkills (game-feel and verification), Donchitos claude-code-game-studios (studio process) — into stages with the exact skills to load at each stage, overlap resolutions, a task router, and this project's standing rules. Use at the start of any non-trivial game task, or when deciding which skill to load."
license: MIT
---

# gamedev-pipeline — Try Hards: one pipeline, three repos

**Project:** Try Hards, a Warzone-style FPS. **Engine:** Godot 4.7.2. **Target:** Android, landscape, ARM64, app id `com.tryhards.game`. **Performance bar:** runs very well on a low-end phone from 2019. **Repo:** `~/workspace/try-hards-godot/` (branch `100x/pvp-rebuild`; master is BUILD 8, do not touch until the rebuild is verified).

**What this skill is:** the merger of three skill repos into ONE workflow. It does not replace the individual skills — it tells you which ones to load, in what order, at each stage, and which one wins when two cover the same ground.

**The three sources (all installed under `~/workspace/custom-skills/`):**
- **awesome-gamedev-agent-skills** (Apache 2.0) — engine reference skills, pinned to Godot 4.7. Prefixes: `godot-*`, plus disciplines (`game-feel`, `level-design`, …) and `prototype-fast`.
- **ForgeSkills** (MIT) — game-feel, motion, VFX, debugging, testing and verification skills. Prefix: `gamedev-*`. Its shared tooling lives in this skill's `tools/` (Blender scripts, Godot ablation capture/report, `validate_skills.py`) and its technique knowledge base in this skill's `docs/knowledge-base/`.
- **Donchitos claude-code-game-studios** (MIT) — studio process skills (brief → prototype → stories → verify → polish → ship). Short names: `prototype`, `dev-story`, `create-stories`, `team-*`, `qa-plan`, `cut`, …

**How to use this skill:** read the stage you are in, load ONLY the skills that stage names (2–3 at a time), and follow them. Do not load the whole library. If a task is small and you already know the skill to load, use the ROUTER section instead of walking the stages.

## Standing rules — these override any skill's generic advice

Read `100x/SKILL.md` first: **100x is the default coding workflow** for any job that deserves a plan, a test and a review. The judge is a separate spawned subagent — never the builder grading its own work.

1. **BUILD 7 fix — NEVER use `FileAccess.file_exists()` on `.gd` / `.tres` paths in an export.** In an exported APK those sources are compiled to `.gdc` and remapped, so the check returns FALSE on Android (true in the editor) and the game silently builds the wrong thing. Use `ResourceLoader.exists()` instead. This bug once killed the menu and HUD on every build.
2. **Renderer tokens in `project.godot` must stay `gl_compatibility`** (both desktop and mobile lines). Never `compatibility` (not a valid Godot 4 token — the engine silently falls back to Vulkan Forward+, which crashes on old phones at launch) and never `mobile`. The S9+ launch crash was caused by this.
3. **The 72-joint Cinevva rig source of truth is `~/workspace/rust-game/assets/`.** Copies under `~/workspace/rust-game/wz-rust/assets/` are the OLD 66-joint rig — do not use them.
4. **NO PLACEHOLDERS.** Never ship a stand-in for the real thing. If the real thing is not ready, say so and do not ship. (A capsule remote player once shipped as a placeholder — it is being replaced with the real rig.)
5. **GUT tests must stay green.** Add tests for new systems. Run the suite headless before claiming anything works.
6. **A separate judge subagent reviews before any delivery.** Never the builder grading its own work.
7. **APKs are verified with `tools/verify_apk.sh` and `tools/planted_case.sh`, then emulator-verified** (Limrun Android 14/15, `lim android` commands) before delivery. Never deliver an unverified APK.
8. **No GitHub push.** Blocked — no token. Do not attempt it.
9. **No copying CODM / LWRP code, art, or animation motion.** Clean-room study only; rebuild equivalents from our own Mixamo/Cinevva assets. Record every source + licence in `SOURCES.md`.
10. **Min SDK note:** shipped builds are minSdk 24 (a Gradle build is needed to raise it to 26; Gradle is blocked in the sandbox). Document the deviation, do not silently claim 26.

## Stage 0 — Orient: where are we?

Load when starting work, returning after a break, or when asked "where are we / what next".
- `project-stage-detect` — analyse project state, detect the stage, identify gaps, recommend next steps.
- `next-step` — names the one next step when stuck or after finishing something.
- `reverse-document` — writes missing design/architecture docs from code, when the code has run ahead of the docs.
- `milestone-review` — milestone progress review: completeness, quality metrics, risk, go/no-go.

Gate: you can state the current stage, the next milestone, and the three biggest open risks before moving on.

## Stage 1 — Brief & concept: what are we building?

Load when a new feature, mode, map or system is proposed.
- `brainstorm` — guides finding and choosing the concept; use when the idea is still vague.
- `prototype` — asks a few questions, writes the one-page brief (`design/game-brief.md`), then builds a throwaway spike. **ADAPTATION:** use the `--path engine` form. Do NOT use its browser/HTML one-shot path (this is a Godot Android game, not a browser game), and do NOT run its Claude Code hooks/scripts (`.claude/scripts/*`, `hooks/yaml-helper.sh` were not installed). The brief, the questions and the verify-against-the-brief shape are what we take from it.
- `map-systems` — decompose the concept into individual systems, map dependencies, prioritise design order.
- `create-architecture` — author the architecture blueprint before code; validates decisions against the pinned engine (Godot 4.7.2), flags knowledge gaps.
- `architecture-decision` — record each technical decision as an ADR (context, alternatives, consequences).
- `estimate` — estimate effort from complexity, dependencies, velocity, risk, with confidence levels.
- `scope-check` — scope-creep check: current scope versus the original plan; flags additions, quantifies bloat.

Gate: a one-page brief exists, the systems and their dependencies are mapped, the architecture has ADRs, and the estimate fits the milestone. No code before the brief.

## Stage 2 — Design: how does it look, feel and play?

Load after the brief, before implementation.
- `design-system` — section-by-section design-doc authoring for one system (walk through each required section, cross-reference dependencies).
- `design-review` — review one design doc for completeness, internal consistency, implementability. Before handing to programmers.
- `art-bible` — author the Art Bible: the visual identity that gates asset production. Run before `map-systems` work on art and before any asset production.
- `asset-spec` — per-asset visual specs plus generation prompts, from the design docs and character profiles. After the Art Bible.
- `gamedev-art-direction` — make mixed-source assets look like one game: one-page art bible, then a cheapest-first unification pass (grade, palette, materials, texel density, silhouettes), measured.
- `level-design` — lay out the level: player metrics from the real controller, key/ability gating with a soft-lock check, pacing.
- `ux-design` — section-by-section UX spec for a screen, flow or HUD; reads the player journey; accessibility.
- `ux-review` — validate a UX spec / HUD design: accessibility, design-doc alignment, readiness.
- `create-control-manifest` — build the short must-do / never-do coding rules per system from accepted ADRs. **This is where the standing rules above live for the team.**
- `game-feel` — design input at this stage: what juice does each action need (shake, hit-stop, squash & stretch, knockback) before it is built.
- `quick-design` — lightweight spec for small changes (tuning, minor mechanics); embeds directly into stories, skips the full design doc.

Gate: the design doc passes `design-review`, the Art Bible exists, the UX spec passes `ux-review`, and the control manifest lists the must-do/never-do rules for the system.

## Stage 3 — Prototype & vertical slice: prove it before committing

Load to answer one question fast, or to prove the full loop is achievable.
- `prototype-fast` — throwaway playable prototype in about an hour to answer ONE question ("is this mechanic fun?"): one-question brief, greybox, debug HUD, playtest, keep / kill / retune call. **Use this to answer a question.**
- `prototype` — the full first build (brief → playable → verify against the brief). **Use this to start a game or a major feature.** Same adaptations as Stage 1: engine path only, no browser path, no Claude Code hooks.
- `vertical-slice` — pre-production validation: end-to-end build confirming the full loop is achievable before committing to production. After design docs, architecture, and systems map.
- `gate-check` — ready to advance between stages? PASS / CONCERNS / NOT ASSESSED / FAIL with blockers and required artifacts.

Gate: the vertical slice plays end-to-end, the question is answered keep/kill/retune, and `gate-check` passes. A failed gate means fix or cut, not push on.

## Stage 4 — Build in stories: the work itself

Load when the slice is approved and the feature is built for real.
- `gamedev-orchestrator` — plan ONE multi-stage task from brief to verified build: stages, which skills apply, acceptance gates. Use at the start of any non-trivial task, or when one is stalling or sprawling.
- `create-epics` — turn the design docs and architecture into epics, one per architectural module.
- `create-stories` — break one epic into implementable stories with acceptance criteria.
- `sprint-plan` — new or updated sprint plan from the milestone, completed work and capacity. **ADAPTATION:** its Claude Code hooks were not installed; run the planning by hand.
- `sprint-status` — fast sprint snapshot: burndown and emerging risks.
- `story-readiness` — check whether a story is ready to implement: clear acceptance criteria, no open questions, valid ADR and dependencies.
- `dev-story` — implements one story in code with tests, following its ADRs. **100x WINS over `dev-story`:** 100x is this project's default coding workflow. Use `dev-story` only for its story-acceptance shape (verify each acceptance criterion) inside a 100x run, never as a replacement for 100x.
- `100x` — the default coding workflow: brief → plan → test → review → report. Judge is a separate subagent.
- `story-done` — close a finished story: verify each acceptance criterion, check for design/ADR deviations, update status.
- `team-combat`, `team-level`, `team-ui`, `team-qa`, `team-audio`, `team-polish`, `team-release`, `team-live-ops` — orchestrate a subagent team for that area (design through implementation). **These orchestrate WHO does the work; the engine skills in Stage 5 supply HOW.** A team skill without its engine skills is an empty team. **ADAPTATION:** their Claude Code hooks were not installed; orchestration runs through our subagent spawning, not their scripts.
- `project-settings` — show or change one project setting and where its value comes from.

Gate: every story closes through `story-done` with its acceptance criteria verified, and the GUT suite is green.

## Stage 5 — Engine implementation: the Godot skills (load by system)

Load the 2–3 skills for the system you are touching. Do not load the whole stage.

**Movement & animation**
- `godot-2d-movement` — 2D movement (only for 2D UI/menu motion; the game itself is 3D).
- `godot-3d-essentials` — 3D scene, nodes, transforms, cameras: the 3D foundation.
- `gamedev-locomotion` — movement FEEL: acceleration curves, coyote time, jump buffering, turn response, stamina/sprint, surface transitions. Use when movement feels floaty or wrong and the animation is already correct.
- `godot-animation` — AnimationPlayer, AnimationTree state machines, blend spaces, `travel()`, blend positions, with a headless state test. The mechanism for every clip and blend.
- `godot-animation-tree` — (pre-existing skill) deep AnimationTree / BlendSpace reference. Use for blend-tree and state-machine design — the blending engine.
- `gamedev-animation` — procedural animation juice: springy locomotion, squash & stretch, hit reactions, follow-through.
- `godot-physics` — physics bodies, collision, raycasts, areas. The shooting raycast and the player body live here.
- `physics-tuning` — physics tuning: fixed timestep and interpolation, CCD against tunnelling, damping, solver iterations, collision-layer matrices. Use when bodies jitter or fast objects pass through walls.
- `input-systems` — input architecture: named actions, stick deadzones, buffered presses, rebinding with conflict checks. The touch joystick deadzone lives here.

**Combat & gameplay rules**
- `gamedev-gameplay-systems` — gameplay systems: enemy/bot behaviour, combat with damage stages, inventory, carry/snap, wave spawning, spec-first balance. Designs the RULES.
- `godot-multiplayer` — ENet host and join, `@rpc` with `rpc_id()`, MultiplayerSpawner, MultiplayerSynchronizer, two-instance headless test. The netcode our LAN PvP uses.
- `game-ai` — enemy/NPC AI design: pick FSM, behaviour tree, utility or GOAP; perception, steering, A* pathfinding. Our bots are FSM.
- `ai-behavior-trees-utility-ai` — behaviour-tree and utility-AI code: blackboard, reactive composites, decorators, response-curve scoring. Use when a bot needs richer decisions than the FSM gives.
- `gamedev-vfx-impact` — hit feedback and effects: layered impact FX, hitstop, impact-triggered screen shake, fracture, flipbook VFX.

**World, map & look**
- `level-design` — level layout (Stage 2) — also load here when iterating the arena.
- `gamedev-modular-kit` — build environments from reusable parts on a grid.
- `gamedev-procedural-modeling` — 3D geometry from parameters and code: lofts, capsules, sweeps, scattered props, fracture-ready shapes. Our gun viewmodel and map props are built this way.
- `gamedev-world-from-data` — terrain, roads, rivers from real height data. Only for a future large map from real terrain — NOT the PvP arena.
- `gamedev-lighting` — light a scene: key, fill, rim, shadow budget.
- `gamedev-godot-visual-polish` — make a Godot 4 3D scene read finished using engine settings only (fog, tonemap, SSAO, glow), then measure each setting's frame cost.
- `godot-shaders` — writing Godot shaders.
- `shader-programming` — shader maths: dissolve, outline, fresnel rim, post effects.
- `gamedev-texture-authoring` — author textures: roughness/normal/AO from albedo, seamless tiles, texel density, atlases, baking.
- `gamedev-reference-reconstruction` — rebuild a reference image as a real 3D asset matching silhouette, proportions and palette.
- `gamedev-blender-headless` — script Blender for builds, batches, renders, exports (FBX/GLB). Blender is installed (`/usr/bin/blender`). Used for the mocap cleanup and retargeting to the 72-joint rig. Shared Blender scripts live in this skill's `tools/blender/`.

**UI, audio & data**
- `godot-ui-control` — Godot UI controls, anchors, containers, signals.
- `game-ui-ux` — HUD/menu design rules: anchors and containers, scaling, safe areas, gamepad focus, event-driven HUDs, accessibility minimums.
- `godot-audio` — Godot audio: buses, players, 3D sound.
- `audio-design` — mixing: bus layout, volume sliders in decibels, loudness, ducking, adaptive music, SFX variation.
- `gamedev-audio-wire` — wire chosen SFX/music to gameplay events, record the licence for each file.
- `godot-resources` — resources, resource loading, saving.
- `godot-nodes-scenes` — scenes, node paths, instancing; includes `scripts/check_godot_project.py` — run it after editing `.tscn` files, it catches broken resource paths and bad `parent=` paths.
- `godot-signals-groups` — signals and groups: decoupled communication between systems.
- `godot-gdscript` — GDScript language: types, patterns, pitfalls.
- `godot-csharp` — C# in Godot. We do not use C#; load only if a C# question ever comes up.
- `godot-tilemap` — TileMaps. The game is 3D; load only for 2D menu/map work.
- `gamedev-camera` — camera DESIGN: focal length, framing, third/first-person rigs, cinematic moves, camera-side shake trauma.
- `camera-systems` — camera IMPLEMENTATION and tuning: follow with deadzone and look-ahead, third-person orbit, first-person look, split-screen.
- `game-feel` — juice: trauma-based screen shake, hit-stop, eased tweens, squash & stretch, knockback.

**Project wiring**
- `gamedev-godot-pipeline` — wire a Godot 4.x project: scene/node structure, exported scenes and resources, import settings, autoloads, input map, headless verification. Load when the project is mis-wired.
- `setup-engine` — set up and pin the engine version. **ADAPTATION:** always name Godot; our pin is Godot 4.7.2, never "web".

## Stage 6 — Verify: prove it before claiming it

Load in this order: plan → run tests → look at it → fix what failed.
- `qa-plan` — QA test plan for a sprint: classify stories by Logic / Integration / Visual / UI; automated tests, manual cases, smoke scope.
- `smoke-check` — critical-path smoke gate before QA hand-off; runs the automated suite. A failed check means the build is NOT QA-ready.
- `godot-gdscript-headless-testing` — run Godot tests headless with a SceneTree runner that exits non-zero on failure. The mechanics of running tests. (Our suite is GUT; the principle is identical: headless, non-zero exit on failure, read the log because Godot exits 0 after errors.)
- `gamedev-game-testing` — WHAT to test: smoke tests, state assertions, visual regression, loop tests. Test design.
- `gamedev-verification` — prove work is finished by inspecting the ACTUAL result — screenshots, emulator, phone — before reporting done. For writing repeatable tests use `gamedev-game-testing`.
- `gamedev-debugging` — diagnose broken work systematically: reproduce, isolate, instrument, bisect to a single cause.
- `gamedev-visual-artifacts` — find the cause of a rendering artifact or stutter by symptom: shimmer, banding, shadow acne, light leaks, halos, ghosting, z-fighting, popping, shader hitches, jitter.
- `test-evidence-review` — quality review of test files and evidence: assertion coverage, not just existence. ADEQUATE / INCOMPLETE / MISSING / NOT ASSESSED per story.
- `regression-suite` — map test coverage to critical paths, find fixed bugs lacking regression tests, flag drift from new features.
- `test-flakiness` — find flaky tests from logs: aggregate pass rates, spot intermittent failures, recommend quarantine.
- `playtest-report` — structured playtest report, or turn raw playtest notes into structured feedback.
- `balance-check` — find balance outliers, broken progressions, degenerate strategies, economy imbalances in formulas and data.
- `perf-profile` — performance profiling: find bottlenecks, measure against budgets, ranked optimisation recommendations.
- `security-audit` — cheat vectors, network exploits, save tampering, input validation. **Run before ANY multiplayer release** — the BUILD 9 self-heal vector (a client setting its own health) is still open.
- `bug-report` — structured bug report: reproduction steps, severity.
- `bug-triage` — re-evaluate open bugs: priority vs severity, assign to sprints, surface systemic trends.
- `architecture-review` — traceability matrix: design-doc requirements to ADRs. Finds gaps, cross-ADR conflicts, engine compatibility. PASS / CONCERNS / NOT ASSESSED / FAIL.
- `consistency-check` — scan design docs against the entity registry for cross-document conflicts.
- `content-audit` — audit design-doc content counts against what is implemented: planned vs built.
- `review-all-gdds` — holistic cross-design-doc review: contradictions, dominant strategies, economic imbalance, pillar drift.

Gate: GUT green, `smoke-check` passes, `gamedev-verification` has LOOKED at the result on the emulator (screenshots/video), and the judge subagent has reviewed. No delivery without the judge.

## Stage 7 — Measure loop: make it look and feel right

From ForgeSkills. Run this loop on every visual or feel task until the result matches the reference. Do not stop after one pass.
1. **Render** — capture the scene on the emulator (Limrun screenshot / record) or headless (`godot --headless`).
2. **Screenshot** — save the frame. Tooling: this skill's `tools/godot/ablation_capture.gd` + `ablation_report.py`.
3. **Compare to reference** — put the frame next to the reference (Warzone clip, mocap video, concept art). Name the discrepancies, ranked.
4. **Fix ONE cause** — the single biggest discrepancy, not five at once.
5. **Re-render** — and compare again. Loop until the discrepancies are gone or the remaining ones are named and accepted.
- `gamedev-visual-iteration` — iterate an existing visual toward a target by measurement: render, compare, rank discrepancies, fix one cause, re-render.
- `gamedev-reference-reconstruction` — when the target is a reference image: rebuild it as a real 3D asset matching silhouette, proportions, palette, with measured acceptance.
- `gamedev-camera` + `camera-systems` — when the discrepancy is framing or camera motion.
- `gamedev-godot-visual-polish` — when the scene looks default: engine settings only, each measured for frame cost.
- `gamedev-locomotion` + `game-feel` — when the discrepancy is movement feel, not looks.
- `gamedev-vfx-impact` — when the discrepancy is combat feedback.

Gate: the frame matches the reference on the discrepancies that matter, and the frame cost is within budget on the low-end target.

## Stage 8 — Polish & cut: finish it

Load when the game works and the question is what to finish, fix or drop.
- `team-polish` — orchestrate the polish team (performance-analyst, technical-artist, sound-designer, qa-tester) to optimise and harden a feature or area.
- `cut` — propose cuts and a polish list to finish the game from its brief and what is built; the person picks each cut. **ADAPTATION:** its Claude Code hooks were not installed; the cut list is produced by hand from the brief + `content-audit`.
- `scope-check` — scope creep versus the original plan; flags additions, quantifies bloat, recommends cuts.
- `code-review` — architectural review of written code: standards, SOLID, testability, performance.
- `tech-debt` — track, categorise, prioritise technical debt; scans for debt indicators, maintains a register.
- `retrospective` — sprint/milestone retrospective from completed work, velocity, blockers. Actionable insights for the next iteration.
- `milestone-review` — milestone go/no-go (see Stage 0).
- `propagate-design-change` — find ADRs made stale by a changed design doc and walk through resolving each. Use when a number or rule changed in a design doc.
- `localize` — localisation pipeline (string tables, cultural review, VO, RTL, string freeze). English-only today; load when a second language is ever planned.
- `hotfix` — emergency fix bypassing the sprint: hotfix branch, approvals tracked, backport verified, full audit trail.

Gate: the cut list is decided by the person (not the agent), the polish list is closed, and tech debt is registered, not hidden.

## Stage 9 — Ship: build the APK and deliver it

Load when a build is ready to go to Patrick's phone.
- `release-checklist` — pre-release checklist: build verification, certification requirements, store metadata, launch readiness.
- `godot-export` — export the Godot 4.7 project: templates, `export_presets.cfg`, Android command-line export. **This is the export mechanic. Run `tools/build_apk.sh`.**
- `gamedev-godot-pipeline` — only if the export fails on project wiring (scene structure, import settings, autoloads).
- `launch-checklist` — launch readiness across every department: code, content, store, marketing, community, infrastructure, legal, go/no-go sign-offs.
- `team-release` — orchestrate the release team (release-manager, qa-lead, devops, producer) from candidate to deployment. **ADAPTATION:** our "deployment" is a Google Drive link to Patrick, not a store — anyone-with-link from the start.
- `soak-test` — soak-test protocol for extended play: slow leaks, fatigue, late-appearing edge cases. Run on the emulator before calling a build stable.
- `day-one-patch` — day-one launch patch: focused fix for known issues found after the gold master. Mini-sprint with QA gate and rollback.
- `patch-notes` — player-facing patch notes from git history and changelogs.
- `write-changelog` — changelog from git commits and sprint data.
- `team-live-ops` — live-ops team for a season or live event. Future use only — the game is not live yet.

**Ship checklist (every build):**
1. GUT green. Judge SHIP.
2. `tools/build_apk.sh` → `tools/verify_apk.sh` PASS → `tools/planted_case.sh` PASS.
3. Emulator-verify: menu opens, gameplay HUD works, the feature under test is visible on screenshots/video.
4. Logcat shows the GL Compatibility renderer (OpenGL ES 3.2), never `Defaulting to Forward+`.
5. Upload to Google Drive as a NEW anyone-with-link file; record file ID, link, size, MD5, commit.
6. Deliver to Patrick immediately with the handover card (below) — link, what is in it, what was tested, what is NOT yet tested.

## Delivery format — the handover card

Every delivery to Patrick ends with this card (from Donchitos). Fill it in honestly; never leave a line blank.
- **What passed:** the tests and checks that passed, with numbers (GUT x/x, emulator checks, judge verdict).
- **What is still broken:** known defects, with severity. If none, say "none found" — never "perfect".
- **What was guessed:** every assumption made without evidence (e.g. "assumed the S9+ fix works — only a real-phone open proves it").
- **What is NOT yet tested:** the honest list (two-phone LAN, real-phone launch, anything the sandbox cannot prove).
- **Link + file facts:** Drive link, file ID, size, MD5, commit.
- Ends with: "Not yet played by a person" until Patrick has played it.

## Overlap resolutions

When two skills cover the same area, the winner is the one to load first. The loser is still listed because it covers a different slice — load it second when the slice matches.

1. **Animation: `godot-animation` vs `gamedev-animation` vs `gamedev-locomotion`.** WINNER: `godot-animation` — the mechanism (AnimationPlayer/AnimationTree API, `travel()`, blend positions, headless state test). `gamedev-animation` is still good for procedural juice on top (springy locomotion, squash & stretch, hit reactions, follow-through). `gamedev-locomotion` is still good for movement FEEL tuning (acceleration curves, coyote time, jump buffering) when the animation is already correct but the movement feels wrong.
2. **Blend trees: `godot-animation` vs `godot-animation-tree` (pre-existing).** WINNER: `godot-animation` for general animation work and verification. `godot-animation-tree` is still good for deep blend-tree / state-machine design — the blending engine itself. They stack.
3. **Multiplayer: `godot-multiplayer` vs `gamedev-gameplay-systems`.** WINNER: `godot-multiplayer` for all netcode (ENet host/join, `@rpc`, spawner/synchronizer — the exact API our LAN PvP uses). `gamedev-gameplay-systems` is still good for the RULES on top of the netcode (combat damage stages, bot behaviour, wave spawning, spec-first balance) — it designs what gets synced, `godot-multiplayer` syncs it.
4. **Export: `godot-export` vs `gamedev-godot-pipeline`.** WINNER: `godot-export` for the export itself (templates, `export_presets.cfg`, Android CLI export — the mechanics of `tools/build_apk.sh`). `gamedev-godot-pipeline` is still good for project setup/wiring (scene structure, import settings, autoloads, input map) when the export fails on wiring.
5. **Testing: `godot-gdscript-headless-testing` vs `gamedev-game-testing` vs `gamedev-verification`.** Three layers, not competitors. `godot-gdscript-headless-testing` wins for RUNNING tests (headless, non-zero exit on failure). `gamedev-game-testing` wins for designing WHAT to test (smoke, state assertions, visual regression, loop tests). `gamedev-verification` wins for the final done-check (inspect the actual result on the emulator/phone before claiming done).
6. **Performance: `godot-performance` (pre-existing) vs `gamedev-performance` vs `performance-optimization` vs `perf-profile`.** `gamedev-performance` wins for BUDGETING before content (draw-call/LOD/texture budgets by screen size). `performance-optimization` wins for DIAGNOSING a slow scene (CPU- vs GPU-bound, then the biggest fix). `godot-performance` wins for Godot-specific measurement (built-in profiler, Perfetto, mobile specifics). `perf-profile` is the process wrapper: run the profiling session and report ranked recommendations. Order: budget → diagnose → measure in-engine → report.
7. **Orchestration: `gamedev-orchestrator` vs Donchitos `create-epics` / `create-stories` / `sprint-plan`.** `gamedev-orchestrator` wins for planning ONE task (stages, which skills apply, acceptance gates). Donchitos's skills win for running the whole project (epics → stories → sprints → done). They stack: orchestrator plans the task, `create-stories` turns it into stories, `sprint-plan` schedules them.
8. **Team skills vs engine skills: `team-*` vs `godot-*` / `gamedev-*`.** Different jobs. `team-*` wins for WHO does the work (orchestrate a subagent team through design to implementation). Engine skills win for HOW it works in Godot. A team skill without its engine skills is an empty team — always pair them.
9. **Feel: `game-feel` vs `gamedev-animation` vs `gamedev-vfx-impact`.** `game-feel` wins for juice mechanics (trauma shake, hit-stop, eased tweens, squash & stretch, knockback). `gamedev-animation` wins for procedural animation (springy locomotion, follow-through). `gamedev-vfx-impact` wins for combat feedback FX (layered impacts, fracture, flipbook VFX). On shake/hitstop overlap: `game-feel` owns the MATH, `gamedev-vfx-impact` owns the FX that triggers it.
10. **Camera: `camera-systems` vs `gamedev-camera`.** `gamedev-camera` wins for DESIGN (focal length, framing, cinematic moves, collision). `camera-systems` wins for IMPLEMENTATION and tuning (Godot mappings, follow deadzone, look-ahead, orbit, first-person look). Design first, implement second.
11. **Audio: `audio-design` vs `gamedev-audio-wire`.** `audio-design` wins for MIXING (bus layout, dB sliders, loudness, ducking, adaptive music, SFX variation). `gamedev-audio-wire` wins for WIRING (hook chosen SFX/music to gameplay events, record licences). Mix first, wire second.
12. **Level: `level-design` vs `gamedev-modular-kit` vs `gamedev-world-from-data` vs `gamedev-procedural-modeling`.** `level-design` wins for LAYOUT (player metrics, gating, pacing, soft-lock check). `gamedev-modular-kit` wins for BUILDING the environment from reusable parts on a grid. `gamedev-procedural-modeling` wins for parameterized geometry and props. `gamedev-world-from-data` wins only for terrain from real height data (a future large map — not the PvP arena). For our arena: `level-design` lays it out, `gamedev-modular-kit` builds it, `gamedev-procedural-modeling` makes the props.
13. **Prototype: `prototype` (Donchitos) vs `prototype-fast`.** `prototype-fast` wins for a one-question throwaway spike (~1 hour, greybox, keep/kill/retune). `prototype` wins for the full first build (questions → one-page brief → playable → verify against the brief). Answer a question with `prototype-fast`; start a game or major feature with `prototype`.
14. **UX: `game-ui-ux` vs `ux-design` vs `ux-review`.** `game-ui-ux` wins for the RULES (anchors, containers, scaling, safe areas, event-driven HUDs, accessibility minimums). `ux-design` wins for AUTHORING the spec. `ux-review` wins for VALIDATING the spec. Rules → spec → review.
15. **Bugs: `gamedev-debugging` vs `bug-report` vs `bug-triage` vs `hotfix`.** `gamedev-debugging` wins for DIAGNOSING (reproduce, isolate, bisect to a single cause). `bug-report` wins for WRITING the report (repro steps, severity). `bug-triage` wins for PRIORITISING the backlog. `hotfix` wins for emergency fixes bypassing the sprint (with audit trail).
16. **QA: `qa-plan` vs `smoke-check` vs `soak-test` vs `regression-suite` vs `test-evidence-review` vs `team-qa`.** `qa-plan` wins for the sprint test PLAN. `smoke-check` wins for the pre-QA gate (critical path must pass). `regression-suite` wins for coverage-to-critical-paths mapping and missing regression tests. `soak-test` wins for extended-play observation (leaks, fatigue). `test-evidence-review` wins for judging test QUALITY (assertion coverage, not existence). `team-qa` wins for orchestrating the QA TEAM through the full cycle — it uses `qa-plan`.
17. **Security: `security-audit` vs `gamedev-debugging`.** Different jobs. `security-audit` wins for cheat/exploit review (save tampering, network exploits, input validation) — run before ANY multiplayer release. `gamedev-debugging` wins for diagnosing broken work.
18. **Architecture: `create-architecture` vs `architecture-decision` vs `architecture-review` vs `create-control-manifest`.** `create-architecture` wins for the BLUEPRINT (before code). `architecture-decision` wins for recording ONE decision (ADR). `architecture-review` wins for checking TRACEABILITY (design-doc → ADR gaps and conflicts). `create-control-manifest` wins for the per-system must-do/never-do cheat sheet.
19. **Coding workflow: `100x` vs `dev-story`.** `100x` WINS — it is this project's default coding workflow. `dev-story` is used only for its story-acceptance shape inside a 100x run, never as a replacement.
20. **Visuals: `gamedev-godot-visual-polish` vs `gamedev-lighting` vs `godot-shaders` vs `shader-programming`.** `gamedev-lighting` wins for the light RIG (key/fill/rim, shadow budget). `gamedev-godot-visual-polish` wins for engine-settings polish (fog, tonemap, SSAO, glow) with per-setting frame cost. `godot-shaders` wins for writing Godot shaders. `shader-programming` wins for shader MATH (dissolve, outline, fresnel). Order: light rig → engine polish → custom shaders only if needed.
21. **Textures: `gamedev-art-direction` vs `gamedev-texture-authoring`.** `gamedev-art-direction` wins for UNIFYING mixed-source assets into one look (grade, palette, texel density). `gamedev-texture-authoring` wins for MAKING or fixing individual textures (roughness/normal/AO, seamless tiles, atlases).
22. **Systems map: `map-systems` vs `level-design`.** `map-systems` wins for decomposing the concept into SYSTEMS and mapping dependencies. `level-design` wins for laying out the actual SPACE. Systems first, space second.
23. **Scenes: `godot-nodes-scenes` vs `gamedev-godot-pipeline`.** `godot-nodes-scenes` wins for `.tscn` correctness (its `check_godot_project.py` catches broken resource paths and bad `parent=` paths — run it after editing `.tscn` files). `gamedev-godot-pipeline` wins for overall project wiring.
24. **Input: `input-systems` vs `godot-gdscript`.** `input-systems` wins for input ARCHITECTURE (named actions, deadzones, buffering, rebinding). `godot-gdscript` wins for GDScript language questions.
25. **Docs: `design-system` vs `review-all-gdds` vs `consistency-check` vs `content-audit`.** `design-system` wins for AUTHORING one design doc. `design-review` wins for reviewing ONE doc. `review-all-gdds` wins for cross-doc contradictions. `consistency-check` wins for doc-vs-registry conflicts. `content-audit` wins for planned-vs-built counts.

## Router — task → skills (load in this order)

- **Fix the slide animation** → `gamedev-locomotion` (feel/tuning) → `godot-animation` (mechanism + state test) → `gamedev-visual-iteration` (measure loop vs the reference video).
- **Add LAN host discovery** → `godot-multiplayer` (ENet + discovery API) → `gamedev-gameplay-systems` (lobby/match rules) → `gamedev-verification` (two-instance headless test + emulator check).
- **Export the APK** → `godot-export` (templates, presets, CLI) → `gamedev-godot-pipeline` (only if wiring fails) → `gamedev-verification` (`verify_apk.sh` + `planted_case.sh` + emulator).
- **Test the build** → `qa-plan` (plan) → `godot-gdscript-headless-testing` (run the GUT suite headless) → `gamedev-verification` (look at it on the emulator).
- **Improve game feel** → `game-feel` (juice) → `gamedev-animation` (procedural animation) → `gamedev-vfx-impact` (combat feedback).
- **Fix a rendering artifact** → `gamedev-visual-artifacts` (diagnose by symptom) → `gamedev-godot-visual-polish` (engine settings) → `gamedev-visual-iteration` (measure loop).
- **Optimise for a 2019 phone** → `gamedev-performance` (budgets) → `performance-optimization` (diagnose CPU vs GPU) → `godot-performance` (Godot profiler / mobile) → `perf-profile` (report).
- **Build the map** → `level-design` (layout) → `gamedev-modular-kit` (build from parts) → `gamedev-lighting` (light rig).
- **Add a gun** → `gamedev-gameplay-systems` (weapon rules / balance) → `godot-animation` (reload / draw states) → `gamedev-vfx-impact` (muzzle / recoil feedback).
- **Fix a bug** → `gamedev-debugging` (reproduce / isolate / bisect) → `bug-report` (record it) → `regression-suite` (add the regression test).
- **Plan a feature** → `gamedev-orchestrator` (plan the task) → `create-stories` (stories) → `sprint-plan` (schedule).
- **Ship a build** → `release-checklist` → `godot-export` → `launch-checklist` → `team-release`.
- **Fix the remote player looking wrong** → `godot-animation-tree` (blend states) → `gamedev-reference-reconstruction` (match the reference) → `gamedev-visual-iteration` (measure loop).
- **Bots acting dumb** → `game-ai` (pick the AI shape) → `ai-behavior-trees-utility-ai` (richer decisions) → `gamedev-gameplay-systems` (bot behaviour rules).
- **HUD / menu work** → `game-ui-ux` (rules) → `ux-design` (spec) → `godot-ui-control` (implementation).

## Adaptations — what was changed from the source repos

- **Donchitos `prototype`, `dev-story`, `create-stories`, `sprint-plan`, `cut`, `team-*`:** their Claude Code hooks and repo scripts (`.claude/scripts/*`, `hooks/yaml-helper.sh`) were NOT installed. Run those steps by hand with our own tools (Godot CLI, GUT, Limrun emulator, subagent spawning). The process shape is kept; the Claude Code mechanics are dropped.
- **Donchitos `prototype` and `setup-engine`:** browser/web is the default in the source. Here the target is always Godot 4.7.2 Android. Never build the HTML one-shot path.
- **Donchitos `team-release`:** "deployment" means a Google Drive anyone-with-link file to Patrick, not a store release.
- **ForgeSkills skills:** complete as installed. 8 cross-references point at 5 deliberately skipped skills (the boss-fight, foliage, concept-lab, concept-judge and Unity-pipeline skills — named in `VERIFICATION.md`). They are "see also" pointers, not dependencies; nothing is blocked.
- **Awesome-gamedev `godot-animation`:** references `godot-nodes-scenes/scripts/check_godot_project.py` — that script IS installed (it ships inside `godot-nodes-scenes/`).
- **Pre-existing skills this pipeline also uses:** `100x` (default coding workflow), `godot-performance`, `godot-animation-tree`, `video_delivery_verification`, `android_apk_delivery_verification`. They were already in `~/workspace/custom-skills/` before this merge and were not touched.

## Sources

- awesome-gamedev-agent-skills (gamedev-skills, Apache 2.0): `skills/godot/` (16 skills), `skills/disciplines/` (11 installed), `skills/workflows/prototype-fast`.
- ForgeSkills (sekaikx, MIT): `skills/gamedev-*` (23 installed). Shared tooling in this skill's `tools/`, technique knowledge base in this skill's `docs/knowledge-base/`.
- Claude Code Game Studios (Donchitos, MIT): `.claude/skills/` (67 installed of 78).
- Verification report: `VERIFICATION.md` in this directory.
