# BO6/CODM small-map audit — 56×36 container yard (2026-12-21)

Worker 4/6 MAPS, branch `bo6-map-dec21`. Reference standard: BO6
small maps (Strike/Skyline family) + CODM Shipment/Standoff —
3 lanes, spawn rooms with 2–3 exits, lane sightlines capped
~20–25 m, cover in readable height bands, one vertical power
position with counterplay, side/lane identity you can call out,
minimap that reads cover height. Clean-room: mechanisms only.

## Measured before (eye height 1.7 m, layout raycast + renders)

| Check | Before | BO6 bar |
|---|---|---|
| Shoulder corridors z=±4.5 | 54 m unbroken sightline | ≤25 m |
| Wall lanes z=±16.8 | 54 m unbroken (1.8 m wall-hug lane) | no dead lane |
| Flank lanes z=±12 | open end-to-end (blocker only at z=±14) | capped at centre |
| Spawn visible from lane power points | 28/140 pairs open | ~0 |
| Centre spawn screen | 15.9 m open mouth, no screen at z=0 | spawn room, 3 exits |
| Crate visual vs collision | lid rendered 1.71 m, collision 1.1 m | flush |
| Light poles (±24,±16) | visual only, walk-through | collision |
| Ground markings / minimap ping | yellow | no yellow (Patrick) |
| Minimap cover | one orange for 1.0 m barrier and 2.6 m container; high ground invisible | height read |
| Container tints | near-black shadow sides | readable silhouettes |
| Verticality | tunnel roof 2.9 m but top container leaves 0.25 m ledge — roof effectively unusable; divider stacks 5.2 m unreachable | power roof + 2 accesses (NOT fixed here, see below) |
| Draws / tris | 9 merged draws, ~28k tris | keep |

Already good and kept: 180° rotational symmetry, 3 lanes ×
3 connectors, divider bands, centre tunnel, cover rhythm,
baked sun + static GI, merged static geometry, pre-baked navmesh.

## Implemented batch (all rotational pairs, navmesh regenerated)

- **Spawn rooms**: 4 centre half-container screens (x=±20.8,
  z=±3.2) → 3.4 m centre door + 3.2 m side doors per base.
  West = rust, east = blue (screens + ground paint + minimap).
- **Shoulder breaks**: tall halves at both connectors
  (x=±16.5, z=±3.5) and both tunnel mouths (x=0, z=±4.6).
- **Flank contest blocks** rotated perpendicular (x=0, z=±14.9,
  full container): wall lane closed, flank lane capped at centre.
- **Connector barriers** raised to tall half-containers
  (x=±13, z=±11.5): connector chokes with S-turn gaps.
- **Readability**: tints lifted (shadow sides read), sky fill
  0.42→0.68, ground cooler/lighter, perimeter cooler than ground,
  yellow markings → white lane edges + cyan connector guides +
  base paint. Crate lid flush with collision. Pole collision.
- **Minimap**: tall solid / low dim / overhead outlined high
  ground, base tints, cyan ping, rotation sign fixed for map axes.

## Measured after

- Lane-axis rays from either base hit tall cover before centre
  on all 9 lane axes + 3 connectors (cap ~25 m). Tested.
- Spawn/power visibility: 0–2/140 (test allows ≤2). Tested.
- BFS connectivity all spawns + tunnel, open ratio ~0.73. Tested
  (existing suite) + spawn-door clearance (new suite).
- 10 merged meshes / 28,422 tris (was 9 / ~28k): +8 layout
  entries cost one draw. Navmesh 444 polys regenerated.
- Corner-to-corner diagonal (~45 m, both endpoints in spawn
  pockets) remains — accepted, low-traffic; closing it would
  choke the centre connector.

## Not fixed — needs Patrick / another worker

1. **Verticality is fake**: tunnel roof ledge 0.25 m, ladder
   leads nowhere usable; divider top stacks unreachable. Real
   fix = remove/shrink centre-top container or widen roof +
   second access (crate mantle route), then re-test mantle.
   Layout change with gameplay feel — Patrick's call.
2. **Pickup spots in `scripts/main.gd`** (not touched, merge
   safety): plate pickups at (0,±14) sit inside the flank
   containers; equipment stun/frag at (0,±20) are outside the
   walls (bounds ±18) and unreachable.
3. Skyline/perimeter dressing still plain at eye level; next
   visual pass should add wall signage/trim and container door
   decals rather than more geometry.

## Proof

Renders: `~/workspace/bo6-swarm-dec21/map/{before,after}/`
(overview, top, spawn eyes, flank, centre, shoulder, wall lane,
minimap) via `tools/map_bo6_capture.tscn`.
Tests: `test/test_bo6_map_dec21.gd` (6) + `test_arena_neon.gd`
(10) + `test_minimap_ping.gd` (4) = 20/20.
