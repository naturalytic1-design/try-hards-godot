# Map 2 design brief — "Dry Dock" (2026-12-21)

BO6 wave 3, branch `bo6-map2-dec21`. Patrick's rules: 8/10 bar,
design first, textured real materials only (no blue/untextured
walls), no yellow, low-end 2019 phone perf, clean-room, no
placeholders, judge eye-level renders myself, honest score.

## Reference standard (mechanisms only, clean-room)

BO6/CODM small 3-lane maps (Stakeout / Nuketown / Standoff family
mechanisms): three readable lanes with different fight types,
spawn rooms with 3 exits, lane sightlines capped ~20–25 m, cover
in readable height bands (crouch 0.85–1.3 m / tall ≥2.4 m), one
vertical power position with counterplay, side/lane identity you
can call out, minimap that reads cover height, objective points
that pull rotations across lanes. No CoD geometry, art or names
copied; layout and dressing are original.

## Theme choice — what the repo's CC0 textures support

Repo PBR sets (Poly Haven CC0, 512 px): container steel, asphalt,
concrete, planks, diamond plate + the original signage atlas
(HARBOR LOGISTICS / SECTOR 7 / unit codes / hazard bands). That
fully supports a **warehouse / dry-dock** map at the 8/10 bar with
zero new textures. A desert compound would be tinted concrete
pretending to be plaster/sand — rejected. Dry Dock also reads
instantly different from map 1 (open container yard): one lane is
**indoors**, one is an open crane apron, one is a walled alley.

## Layout plan (56×36 m, bounds X ±28, Z ±18 — same footprint as
## map 1 so HUD/minimap aspect and spawn logic carry over)

Fairness model: **mirror symmetry across x=0**. Every lane is
end-to-end identical, so neither base has an advantage; lanes
differ from each other (north ≠ centre ≠ south), which is the
callout identity. West base = rust, east base = shipping blue
(screens, ground paint, minimap), same language as map 1.

```
z=-18 ┌──────────────── PERIMETER (concrete 4.4 m + cap + fence) ────────────────┐
      │ WAREHOUSE HALL (roofed, skylights, pillars, interior container)          │
z=-13 │ spawn ─ door ─[screen]─ crates/pillars ─[centre cont]─ pillars ─ door ─ spawn
z=-8.5├─ hall wall ──door x-13──door x0──door x13───────────────────────────────┤
      │ APRON: wall containers, shoulder blocks, crane legs+bridge,              │
z=0   │ spawn ═ centre door ═ dom C ─[cont x-12]─ PLATFORM/hill ─[cont x12]─ dom A ═ spawn
      │        barriers/crates staggered, diamond-plate dock platform            │
z=8.5 ├─ shed wall ──door x-13──door x0──door x13───────────────────────────────┤
      │ ALLEY (awnings, posts, pipe bridge): crates/barriers/barrels,            │
z=13  │ spawn ─[screen]─ cover rhythm ─[centre cont caps lane]─ cover ─[screen]─ spawn
z=18  └──────────────────────────────────────────────────────────────────────────┘
        x=-25.5        x=-13        x=0        x=13        x=25.5
```

- **North lane — Warehouse hall** (x −20.8..20.8, z −18..−8.5):
  cladding walls h4.4, roller doors in both end walls (4.4 m),
  three side doors into the apron (x −13/0/13), roof slabs at
  4.4 m with skylight gaps, interior pillars, a centre container,
  crate stacks, cool-white light strips. Interior container
  screens sit inside both roller doors so spawns are never visible
  down the hall and entry is an S-turn. **Roof is the vertical
  power position**: ladders on the apron face at both ends
  (exposed climb = counterplay), skylight gaps drop back into the
  hall, firewall parapets over both end walls stop roof→spawn
  sightlines, partial south parapet.
- **Centre lane — Crane apron** (z −8.5..8.5): gantry crane legs
  (±3.2, ±4.6) + overhead bridge/trolley, diamond-plate dock
  platform (0.35 m step, nav-connected) with barrier/crate cover
  ring = centre control, tall containers at x ±12 cap the lane,
  half-container shoulder blocks at (±16.5, ±4.6) cap the z ±4.5
  corridors (map-1 lesson), wall containers at (±7, ±7.3) cap the
  wall-hug corridors, staggered barriers/crates at junctions.
- **South lane — Alley** (z 8.5..18): shed cladding wall with the
  same three doors, awning slabs + posts, overhead pipe bridge at
  centre, perpendicular centre container caps the lane and closes
  the wall lane, crate/barrier/barrel rhythm, door barriers force
  S-turns at connectors.
- **Bases**: spawn rooms x beyond ±20.8, five spawns each
  (z −13/−6/0/6/13), three exits (warehouse roller door, centre
  door between h3.4 cladding screens, alley gap). No spawn visible
  from lane power points (tested, ≤2 open pairs like map 1).
- **Connectors** x −13/0/13 run hall→apron→alley through aligned
  doors; every connector ray is blocked mid-way (tested).

## Mode compatibility (all four modes, spawn logic per mode)

- **FFA**: 10 base spawns + 4 lane spawns (hall/alley mid) in the
  spread-out farthest-from-enemies pick.
- **TDM / Hardpoint / Domination**: team-side base spawns only
  (team 1 east/blue, team 2 west/rust), wave respawns unchanged.
- **Hardpoint hills** (rotation): centre platform → warehouse west
  (−10.5,−13) → alley east (10.5,13.5) → warehouse east (10.5,−13)
  → alley west (−10.5,13.5). Alternating near-base hills, CODM
  pattern; every hill clear of solids and nav-reachable (tested).
- **Domination**: A east apron (19,2.8, team-1 home), B centre
  platform (0,0 neutral), C west apron (−19,2.8, team-2 home).
- **Bots**: pre-baked navmesh (`resources/dry_dock_navmesh.tres`),
  team/FFA spawn sets + patrol points from the map definition.
- **Pickups**: plate/equipment spots from the map definition
  (also fixes map 1's stun/frag spots that sat outside its walls).
- **Lobby**: MAP selector (CONTAINER YARD / DRY DOCK) next to the
  game-mode grid; selection persists in settings, rebuilds the
  arena immediately, and rides the LAN snapshot so clients build
  the host's map. Minimap bounds/layout/base tints follow the map.

## Architecture (reuse, don't fork)

`ArenaNeon` becomes data-driven: a map definition Dictionary
(layout, spawns, bounds, markings, signs, ladders, skyline,
navmesh path) with map 1 as the default — existing callers and
tests see identical behaviour. `scripts/map_catalog.gd` is the
single source for both maps' gameplay data (spawns, hills, dom
points, bot spawns, pickups). MatchController / BotSpawner /
Minimap take injected per-map data with current values as
defaults. New visual kinds on existing materials only: `wall`
(concrete), `cladding` (ribbed steel), `roof`, `pillar`,
`platform` (diamond plate), `beam`, `pipe`, `awning`, `strip`
(emissive light). Static merge + baked GI/AO quads + signage atlas
exactly as map 1.

## Perf budget (2019 phone)

Merged static geometry, target ≤16 draws / <80k tris for the whole
map (map 1: 13 draws), existing 512 PBR + 1024 signage atlas
(ETC2 caps already set), pre-baked navmesh, no dynamic lights
added (sun + sky fill, baked shadows), no per-frame cost.

## Verification plan

GUT `test/test_map2_dry_dock.gd`: spawn validity/clearance,
sightline caps on every lane/connector axis, spawns hidden from
power points, cover height bands, BFS connectivity (spawns,
doors, hills, dom points), navmesh polys + spawn→objective paths,
mode spawn logic (team sides, FFA extras), catalog completeness
for both maps, minimap bounds, draw/tri budget, no yellow.
Existing suites re-run: bo6 map, arena neon, minimap, match
controller, menu/lobby, bot spawner. Eye-level renders via
`tools/map2_capture.tscn` (spawn, hall interior, apron/crane,
alley, roof, overview), judged by eye, iterated. Map-1 render
regression compared before/after the data-driven refactor.

## Measured results (2026-12-21, built + iterated)

- Tests: `test_map2_dry_dock.gd` 12/12 pass. Lane/connector axis
  sightlines all blocked before centre; spawn/power open pairs
  2 (the south diagonal through each offset centre door — same
  allowance map 1 carries); BFS connectivity spawns/doors/
  hills/dom; navmesh 466 polys, spawn→every hill/dom point
  pathed (centre platform ends at platform edge ~2.9 m, bots
  steer the last metres); team/FFA spawn logic + snapshot
  map_id round-trip; lobby select_map signal/clamp.
- Perf: 16 merged draws / 54,784 tris in a full-import tree
  (budget ≤16 / <80k; wave-3 merge re-measure — this worktree
  had not imported the Iron Rift GLB dressing, so it read
  16 / 49,372 with sandbags+jersey absent; the concrete
  tint-bake family added at merge holds 16 with them loaded).
  Map 1 in the same tree: 14 draws / 40,752 tris.
- Regression: bo6-map + arena-neon + minimap suites 32/32 with
  the dock suite; match-controller 30/32 and lobby failures are
  the same pre-existing fresh-worktree import-cache failures as
  baseline (missing .godot/imported audio/glb/icons — the editor
  import never completed in this worktree), not new.
- Iteration from eye-level renders (out/map2/final-*.jpg):
  iter1 spawn faced a container slit, crane legs read as timber,
  alley camera inside a crate; iter2 spawn face-planted a base
  container; final = south-offset centre doors + single interior
  container per base, grey crane legs / orange bridge, muted
  cladding palette, perimeter pilasters, roof tint settled.
- Honest score: 7.5/10. Lanes read distinct (roofed hall /
  crane apron / awning alley), cover/signage density matches
  map 1, no yellow, no untextured walls. Gaps: east blue
  cladding goes very dark navy in shade; roof deck streaks
  bright; sky is the shared flat env; hall interior light is
  baked AO + emissive strips only (no dynamic lights, by perf
  design); roof/stack ladders are player-only (bots nav ground
  routes, same as map 1); LAN map sync rides the match snapshot
  (host map_id applied before snapshot) but two-phone proof is
  outstanding, same as existing LAN; lobby MAP cards verified
  by unit test + code path, not visually (import cache missing
  in this worktree blocked the lobby render).
