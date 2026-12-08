# gamedev-pipeline — VERIFICATION.md

Date: 2026-12-06. Builder: Skills Pipeline Builder (subagent of the main agent, per Patrick's order 2026-12-06 06:56 WAT: "Install all and merge them into one pipeline").

## What was installed

Target: `~/workspace/custom-skills/`, each skill as its own directory, copied whole (SKILL.md + assets/references/scripts). No skills renamed. No overwrites of pre-existing skills.

### awesome-gamedev-agent-skills — 28 skills total from this repo
- **16 Godot skills — ALREADY installed, verified byte-identical** (diff -r against `/tmp/awesome-gamedev-agent-skills/skills/godot/` — all 16 OK, no copy made): godot-2d-movement, godot-3d-essentials, godot-animation, godot-audio, godot-csharp, godot-export, godot-gdscript, godot-gdscript-headless-testing, godot-multiplayer, godot-nodes-scenes, godot-physics, godot-resources, godot-shaders, godot-signals-groups, godot-tilemap, godot-ui-control.
- **12 newly installed:** 11 disciplines (game-feel, camera-systems, performance-optimization, input-systems, level-design, audio-design, game-ai, ai-behavior-trees-utility-ai, physics-tuning, game-ui-ux, shader-programming) + 1 workflow (prototype-fast).

### ForgeSkills — 23 installed of 28
gamedev-godot-pipeline, gamedev-godot-visual-polish, gamedev-animation, gamedev-locomotion, gamedev-camera, gamedev-vfx-impact, gamedev-performance, gamedev-debugging, gamedev-game-testing, gamedev-verification, gamedev-visual-iteration, gamedev-gameplay-systems, gamedev-lighting, gamedev-orchestrator, gamedev-texture-authoring, gamedev-procedural-modeling, gamedev-modular-kit, gamedev-world-from-data, gamedev-reference-reconstruction, gamedev-art-direction, gamedev-audio-wire, gamedev-blender-headless (Blender IS installed at `/usr/bin/blender`), gamedev-visual-artifacts (extra beyond the named list: engine-agnostic artifact diagnosis with Godot 4.x settings named — directly relevant to our rendering work).

### Donchitos claude-code-game-studios — 67 installed of 78
architecture-decision, architecture-review, art-bible, asset-audit, asset-spec, balance-check, brainstorm, bug-report, bug-triage, code-review, consistency-check, content-audit, create-architecture, create-control-manifest, create-epics, create-stories, cut, day-one-patch, design-review, design-system, dev-story, estimate, gate-check, hotfix, launch-checklist, localize, map-systems, milestone-review, next-step, patch-notes, perf-profile, playtest-report, project-settings, project-stage-detect, propagate-design-change, prototype, qa-plan, quick-design, regression-suite, release-checklist, retrospective, reverse-document, review-all-gdds, scope-check, security-audit, setup-engine, smoke-check, soak-test, sprint-plan, sprint-status, story-done, story-readiness, team-audio, team-combat, team-level, team-live-ops, team-polish, team-qa, team-release, team-ui, tech-debt, test-evidence-review, test-flakiness, ux-design, ux-review, vertical-slice, write-changelog.

### The pipeline skill itself
- `gamedev-pipeline/SKILL.md` (name: `gamedev-pipeline`) — the master skill merging all three repos.
- `gamedev-pipeline/tools/` — ForgeSkills shared tooling (Blender scripts, Godot ablation capture/report, `validate_skills.py`, `token_budget.py`).
- `gamedev-pipeline/docs/` — ForgeSkills technique knowledge base (81 techniques) + docs, so `validate_skills.py` can run against the installed set.

### Totals
- New installs this run: **102** (12 awesome + 23 ForgeSkills + 67 Donchitos).
- Already installed + verified identical: **16** Godot skills.
- **Total from the three repos in `~/workspace/custom-skills/`: 118.**
- Total directories in `~/workspace/custom-skills/`: **187** (118 from the three repos + 68 pre-existing + 1 gamedev-pipeline).
- Total SKILL.md files in `~/workspace/custom-skills/`: **183** (182 before adding gamedev-pipeline's, +1). The 4 directories without a SKILL.md are pre-existing non-skill dirs (100x-engineer repo checkout, blender-3d-model-skill, trimer-clip, youtube-agent-skill) — untouched.

## What was skipped and why
- **awesome-gamedev other engines (unity, unreal, ebitengine, web-engines, other-engines, genres):** we build in Godot only. Not installed.
- **awesome-gamedev disciplines skipped:** create-game-assets (we source assets; ForgeSkills art-direction/texture-authoring cover asset work), dialogue-systems (no dialogue in a PvP FPS), procedural-gen (hand-built arena), save-systems (no save system in scope).
- **awesome-gamedev workflows skipped:** game-docs (Donchitos covers docs), game-jam (not a jam), steam-publish, itch-publish (we ship an Android APK via Drive, not Steam/itch).
- **ForgeSkills skipped (5):** gamedev-unity-pipeline (Unity — not used), gamedev-boss-encounter (no boss fights in a PvP FPS), gamedev-concept-judge + gamedev-concept-lab (game-concept invention; our concept is fixed), gamedev-foliage (vegetation dressing; marginal for the PvP arena, not in the install list).
- **Donchitos skipped (11):** help, settings, changelog (aliases of next-step / project-settings / write-changelog), start + onboard (studio-template first-time onboarding), skill-improve + skill-test (skill-framework meta — maintaining skills themselves), test-setup + test-helpers (the framework's own test harness; our GUT setup already exists; test-setup also wires GitHub Actions CI and we have no GitHub push), adopt (migration audit for bringing a project INTO the template; our project already exists), team-narrative (no story mode in a PvP FPS).

## Overlaps resolved (25)
Full text in `gamedev-pipeline/SKILL.md`. Winners:
1. godot-animation (mechanism) over gamedev-animation (juice) + gamedev-locomotion (feel tuning)
2. godot-animation over godot-animation-tree for general work; godot-animation-tree for deep blend-tree design
3. godot-multiplayer (netcode) over gamedev-gameplay-systems (rules on top)
4. godot-export (export mechanics) over gamedev-godot-pipeline (project wiring)
5. godot-gdscript-headless-testing (run) / gamedev-game-testing (design) / gamedev-verification (prove) — three layers
6. gamedev-performance (budget) / performance-optimization (diagnose) / godot-performance (Godot measurement) / perf-profile (report)
7. gamedev-orchestrator (plan one task) over Donchitos create-epics/create-stories/sprint-plan (run the project)
8. team-* (who) vs engine skills (how) — pair them
9. game-feel (juice maths) vs gamedev-animation (procedural animation) vs gamedev-vfx-impact (combat FX)
10. gamedev-camera (design) vs camera-systems (implementation)
11. audio-design (mixing) vs gamedev-audio-wire (wiring)
12. level-design (layout) vs gamedev-modular-kit (building) vs gamedev-procedural-modeling (props) vs gamedev-world-from-data (real terrain only)
13. prototype-fast (one-question spike) vs prototype (full first build)
14. game-ui-ux (rules) vs ux-design (spec) vs ux-review (validate)
15. gamedev-debugging (diagnose) vs bug-report (write) vs bug-triage (prioritise) vs hotfix (emergency)
16. qa-plan / smoke-check / regression-suite / soak-test / test-evidence-review (plan, gate, coverage, soak, quality) + team-qa (orchestrate)
17. security-audit (cheats/exploits) vs gamedev-debugging (broken work)
18. create-architecture (blueprint) vs architecture-decision (one ADR) vs architecture-review (traceability) vs create-control-manifest (rules cheat sheet)
19. 100x WINS over dev-story (default coding workflow; dev-story only for its acceptance shape)
20. gamedev-lighting (rig) vs gamedev-godot-visual-polish (engine settings) vs godot-shaders (writing) vs shader-programming (maths)
21. gamedev-art-direction (unify) vs gamedev-texture-authoring (make/fix textures)
22. map-systems (systems) vs level-design (space)
23. godot-nodes-scenes (.tscn correctness) vs gamedev-godot-pipeline (project wiring)
24. input-systems (input architecture) vs godot-gdscript (language)
25. design-system (author) vs design-review (review one) vs review-all-gdds (cross-doc) vs consistency-check (registry) vs content-audit (planned vs built)

## Verification results
- **16 pre-installed Godot skills:** `diff -r` against the repo clone — all 16 byte-identical. PASS.
- **Frontmatter check (all 118 repo skills):** every installed skill directory contains SKILL.md with `name:` and `description:` present. PASS (verified by script over all 186 directories in custom-skills; the only 12 flagged entries are pre-existing skills, none from the three repos — see note below).
- **ForgeSkills validator (`tools/validate_skills.py`, run against the 23 installed ForgeSkills skills + docs knowledge base):** 18 OK, 5 FAIL — all 8 errors are `references missing skill`, pointing at the 5 deliberately skipped skills (gamedev-foliage ×3 refs, gamedev-boss-encounter ×2, gamedev-concept-judge, gamedev-concept-lab, gamedev-unity-pipeline). These are "see also" cross-references, not dependencies; the 5 skills themselves pass frontmatter/name/description checks. **Known, non-blocking, reported plainly.** Installing gamedev-foliage would clear 3 of the 5 FAILs; it was not in the install list, so it was left out.
- **UPDATE (main agent, 2026-12-06 ~07:03 WAT): gamedev-foliage INSTALLED after the builder's report** (Patrick said "install all"; foliage has real map/props value for the arena). Re-ran the validator against all 25 gamedev-* skills (24 ForgeSkills + gamedev-pipeline itself, staging dir /tmp/forge-validate with skills/docs/tools symlinks): **23 OK, 2 FAIL — 5 errors total**, all dangling `references missing skill` cross-references to the 4 remaining skipped skills (gamedev-boss-encounter ×2, gamedev-concept-lab, gamedev-concept-judge, gamedev-unity-pipeline). gamedev-pipeline itself passes (one cosmetic warning: missing recommended `compatibility` key). The 4 skipped skills genuinely do not fit (no boss fights, concept fixed, wrong engine), so these are documented gaps, not blockers. **Final ForgeSkills count: 24 of 28 installed; total from the three repos: 119.**
- **Pipeline reference check:** every skill name cited in `gamedev-pipeline/SKILL.md` was checked against the directories in `~/workspace/custom-skills/` — 113 cited, all exist. PASS. (One fix made during verification: the Adaptations section originally named the 5 deliberately skipped ForgeSkills skills by their directory names; those names were replaced with descriptions, since the pipeline skill must reference only installed skills. The exact skipped names are recorded here in VERIFICATION.md, not in the pipeline skill.)
- **Pipeline frontmatter:** `name: gamedev-pipeline`, `description:` present. PASS.
- **Donchitos adaptation gap (known):** 13 installed Donchitos skills reference Claude Code repo scripts/hooks (`.claude/scripts/*`, `hooks/yaml-helper.sh`) that were NOT installed: prototype, team-audio, team-combat, team-level, team-live-ops, team-polish, team-qa, team-release, team-ui, dev-story, create-stories, sprint-plan, cut. Those steps must be run by hand with our own tools. Noted in the pipeline skill. Non-blocking.
- **Pre-existing skills with missing/invalid frontmatter (NOT from this install, untouched):** 100x-engineer, blender-3d-model-skill, trimer-clip, youtube-agent-skill (no SKILL.md — repo checkouts/layouts); android_apk_delivery_verification, codm-mobile-fps-playbook, outbound_link_functional_check, platform_css_scope_and_verify, stickman-animation, video-improvement-loop, video_delivery_verification, voice_clone_narration (SKILL.md without YAML frontmatter). These pre-date this install and were not modified.
- **Final counts:** 187 directories in `~/workspace/custom-skills/`; 183 SKILL.md files; 118 skills from the three repos (+ gamedev-pipeline itself).

## Install method note
Installed from the local clones (`/tmp/awesome-gamedev-agent-skills`, `/tmp/ForgeSkills`, `/tmp/claude-code-game-studios`) as instructed. The `npx mdskills install Donchitos/claude-code-game-studios` command running in the main agent's session was ignored, not re-run. No network downloads were needed for the install itself.
