# Layout twin (2026-12-23) — Map 1 matched to Patrick's reference

Reference: top half of `hud-small.jpg` (container yard, eye height).
Goal: same composition from the `centre_lane` camera
(`tools/map_visual_capture.gd`, (-9,1.7,0) looking east), lanes /
spawns / collision / navmesh valid, rotational symmetry kept.
No new assets: Meshy containers + yard-dec22 CC0 structures reused.
Container texture de-branded: "tex" -> generic "THCU", yellow
warning marks greyed (`assets/textures/meshy_container_diff_1k.jpg`).

## Mapping (reference -> map)

| Reference element | Map 1 element |
|---|---|
| Left stacked blue containers, close | DivN_W navy + DivN_WTop steel blue (-7,-7) |
| Red container mid-left | DivN_E rust, pushed to flank edge (7,-9.5) |
| Centre wet concrete lane, open | Tunnel walls/roof/top removed; open lane, hill/dom B at (0,0,0) |
| Right grey/white container | DivS_E cream (7,7) |
| Orange stacked behind/above it | DivS_ETop orange (7,3.9,7) |
| Jersey barriers right foreground of white box | BarrierJerseyS1/S2 (3.2/7.2, z 4.0) + rotational twins N1/N2 |
| Dark containers centre-mid | ShoulderCentreN/S navy/slate halves (diagonal), CentreBlockE/W navy, slate tint 5 desaturated (was mint teal) |
| Watchtower centre background | Procedural watchtower east axis (bx+10.5,-2), 1.6x height, east backdrop bays opened in front of it; twin west |
| Cranes / warehouse skyline | Procedural crane SE->NE (centre-left), gantry NW, far crane east; east warehouse shifted south (right skyline) |
| Floodlight left background | Floodlight masts NE/SW (was NW/SE), closer to corners |
| Scaffold tower right-centre background | Staging towers SE/NW, 13 m, closer to corners |

## Gameplay invariants kept

- 10 spawns, 3 lanes, 3 connectors, spawn screens unchanged.
- Every LAYOUT entry keeps a 180-degree rotational twin
  (pos + kind) — recolours/relocations are paired.
- Centre lane axis still capped by CentreBlockW/E; connector and
  shoulder sightlines still blocked (BO6 caps, tested).
- Ladders retargeted from tunnel roof to the two divider stacks
  (5.2 m high ground, lane faces).
- Map 1 reverb zone removed with the tunnel (open yard);
  Dry Dock def untouched. Backdrop moves are map-1-gated
  (`map_def.id == 0`) except the slate tint 5, which Dry Dock
  shares.
- Navmesh regenerated (`tools/regen_neon_navmesh.gd -- 0`).
