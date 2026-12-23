## MapCatalog — the single source for per-map gameplay data
## (BO6 wave 3, 2026-12-21: second map "Dry Dock", see
## docs/map2-dry-dock-dec21.md).
##
## Map 1 CONTAINER_YARD is the shipped ArenaNeon yard: its layout /
## spawns / hills / dom points / bot spawns are referenced from the
## owning consts (ArenaNeon, MatchController, BotSpawner), never
## copied, so the catalog cannot drift from the played map.
## Map 2 DRY_DOCK is defined here in full: warehouse hall (north
## lane, indoors) / crane apron (centre) / alley (south), mirror
## symmetry across x=0, same 56x36 m footprint and spawn language
## (west rust, east blue) as map 1.
##
## Consumers take plain data, they do not import this file:
## ArenaNeon.build_arena(parent, def), MatchController objective /
## spawn injection, BotSpawner.set_map_spawns(def),
## Minimap.set_map(def), main.gd pickups + player spawn. Menu reads
## display names + ids for the lobby MAP selector.
class_name MapCatalog
extends RefCounted

enum MapId { CONTAINER_YARD, DRY_DOCK }

const MAP_NAMES: Array[String] = ["CONTAINER YARD", "DRY DOCK"]
const MAP_SUBS: Array[String] = [
	"Open yard · 3 lanes · open centre lane",
	"Warehouse · crane apron · alley",
]

static func map_count() -> int:
	return MAP_NAMES.size()

static func display_name(map_id: int) -> String:
	return MAP_NAMES[clampi(map_id, 0, MAP_NAMES.size() - 1)]

static func display_sub(map_id: int) -> String:
	return MAP_SUBS[clampi(map_id, 0, MAP_SUBS.size() - 1)]

static func def(map_id: int) -> Dictionary:
	match clampi(map_id, 0, MAP_NAMES.size() - 1):
		MapId.DRY_DOCK:
			return _dry_dock_def()
	return _container_yard_def()

# --- Map 1: Container Yard (shipped ArenaNeon) ----------------------

static func _container_yard_def() -> Dictionary:
	var bot_ffa: Array[Vector3] = []
	for spec in BotSpawner.BOTS:
		bot_ffa.append(spec[0])
	for pos in BotSpawner.EXTRA_SPAWNS:
		bot_ffa.append(pos)
	return {
		"id": MapId.CONTAINER_YARD,
		"name": MAP_NAMES[MapId.CONTAINER_YARD],
		"layout": ArenaNeon.LAYOUT,
		"bounds": Vector2(ArenaNeon.BOUNDS_HALF_X, ArenaNeon.BOUNDS_HALF_Z),
		"spawns": ArenaNeon.get_spawn_points(),
		"ffa_spawns": ArenaNeon.get_spawn_points(),
		"player_spawn": Vector3(25.5, 1.2, 0.0),
		"player_yaw": 1.571,
		"team1_spawns": BotSpawner.HP_TEAM1_SPAWNS.duplicate(),
		"team2_spawns": BotSpawner.HP_TEAM2_SPAWNS.duplicate(),
		"bot_ffa_spawns": bot_ffa,
		"patrol": ArenaNeon.get_spawn_points(),
		"hills": MatchController.HP_HILLS.duplicate(),
		"dom_points": MatchController.DOM_POINTS.duplicate(),
		"plate_spots": [
			Vector3(-20.0, 0.0, 0.0), Vector3(20.0, 0.0, 0.0),
			Vector3(0.0, 0.0, -14.0), Vector3(0.0, 0.0, 14.0),
			Vector3(-10.0, 0.0, 10.0), Vector3(10.0, 0.0, -10.0)],
		# Equipment spots: flash/smoke as shipped; stun/frag moved
		# in-bounds (they sat at z=+/-20, outside the +/-18 walls,
		# unreachable — bo6-map audit 2026-12-21).
		"equipment_spots": {
			Grenade.Kind.FLASH: Vector3(-16.0, 0.0, 8.0),
			Grenade.Kind.SMOKE: Vector3(16.0, 0.0, -8.0),
			Grenade.Kind.STUN: Vector3(13.0, 0.0, 4.5),
			Grenade.Kind.FRAG: Vector3(-13.0, 0.0, -4.5)},
		"navmesh_path": ArenaNeon.NAVMESH_PATH,
		"perimeter_h": 3.2,
		# markings / wall_signs / ground_decals / ladders /
		# light_poles omitted: ArenaNeon defaults ARE map 1.
	}

# --- Map 2: Dry Dock -------------------------------------------------
## Layout entries share ArenaNeon's format: pos centre, size full
## extents, rot = rotation.y degrees, kind solid|overhead, visual,
## tint index into ArenaNeon.TINTS (0 rust/west, 1 blue/east,
## 2 green, 3 orange, 4 grey, 5 teal). Optional flags: "minimap"
## false hides the footprint (roof furniture, crane beams),
## "gi" false skips the baked shadow/AO quad.
## Cover bands: solid tops 0.85-1.3 m (crouch) or >=2.4 m (tall),
## platform step 0.35 m excepted. Mirror pairs across x=0.

const DOCK_SPAWNS: Array[Vector3] = [
	Vector3(-25.5, 0.0, -13.0), # 0 west warehouse
	Vector3(-25.5, 0.0, -6.0), # 1 west apron-mid
	Vector3(-25.5, 0.0, 0.0), # 2 west centre
	Vector3(-25.5, 0.0, 6.0), # 3 west apron-mid
	Vector3(-25.5, 0.0, 13.0), # 4 west alley
	Vector3(25.5, 0.0, -13.0), # 5 east warehouse
	Vector3(25.5, 0.0, 0.0), # 6 east centre (player start)
	Vector3(25.5, 0.0, 13.0), # 7 east alley
	Vector3(25.5, 0.0, -6.0), # 8 east apron-mid
	Vector3(25.5, 0.0, 6.0), # 9 east apron-mid
]

const DOCK_LAYOUT: Array = [
	# --- Warehouse hall (north lane): cladding walls h4.4, roller
	# doors in both end walls, three side doors to the apron.
	{"name": "HallWallW", "pos": Vector3(-18.0, 2.2, -8.5), "size": Vector3(5.6, 4.4, 0.35), "rot": 0.0, "kind": "solid", "visual": "cladding", "tint": 4},
	{"name": "HallWallWM", "pos": Vector3(-6.5, 2.2, -8.5), "size": Vector3(8.6, 4.4, 0.35), "rot": 0.0, "kind": "solid", "visual": "cladding", "tint": 4},
	{"name": "HallWallEM", "pos": Vector3(6.5, 2.2, -8.5), "size": Vector3(8.6, 4.4, 0.35), "rot": 0.0, "kind": "solid", "visual": "cladding", "tint": 4},
	{"name": "HallWallE", "pos": Vector3(18.0, 2.2, -8.5), "size": Vector3(5.6, 4.4, 0.35), "rot": 0.0, "kind": "solid", "visual": "cladding", "tint": 4},
	{"name": "HallEndWN", "pos": Vector3(-20.8, 2.2, -16.6), "size": Vector3(2.8, 4.4, 0.35), "rot": 90.0, "kind": "solid", "visual": "cladding", "tint": 4},
	{"name": "HallEndWS", "pos": Vector3(-20.8, 2.2, -9.65), "size": Vector3(2.3, 4.4, 0.35), "rot": 90.0, "kind": "solid", "visual": "cladding", "tint": 4},
	{"name": "HallEndEN", "pos": Vector3(20.8, 2.2, -16.6), "size": Vector3(2.8, 4.4, 0.35), "rot": 90.0, "kind": "solid", "visual": "cladding", "tint": 4},
	{"name": "HallEndES", "pos": Vector3(20.8, 2.2, -9.65), "size": Vector3(2.3, 4.4, 0.35), "rot": 90.0, "kind": "solid", "visual": "cladding", "tint": 4},
	{"name": "RollerLintelW", "pos": Vector3(-20.8, 3.9, -13.0), "size": Vector3(4.4, 1.0, 0.4), "rot": 90.0, "kind": "overhead", "visual": "beam", "tint": 0, "minimap": false, "gi": false},
	{"name": "RollerLintelE", "pos": Vector3(20.8, 3.9, -13.0), "size": Vector3(4.4, 1.0, 0.4), "rot": 90.0, "kind": "overhead", "visual": "beam", "tint": 1, "minimap": false, "gi": false},
	{"name": "RollerPostWN", "pos": Vector3(-20.8, 1.7, -15.2), "size": Vector3(0.45, 3.4, 0.45), "rot": 0.0, "kind": "solid", "visual": "pillar", "tint": 4},
	{"name": "RollerPostWS", "pos": Vector3(-20.8, 1.7, -10.8), "size": Vector3(0.45, 3.4, 0.45), "rot": 0.0, "kind": "solid", "visual": "pillar", "tint": 4},
	{"name": "RollerPostEN", "pos": Vector3(20.8, 1.7, -15.2), "size": Vector3(0.45, 3.4, 0.45), "rot": 0.0, "kind": "solid", "visual": "pillar", "tint": 4},
	{"name": "RollerPostES", "pos": Vector3(20.8, 1.7, -10.8), "size": Vector3(0.45, 3.4, 0.45), "rot": 0.0, "kind": "solid", "visual": "pillar", "tint": 4},
	# Roof slabs with skylight gaps (walkable power position) +
	# firewall parapets over the end walls (no roof->spawn sight).
	{"name": "HallRoofW", "pos": Vector3(-13.9, 4.55, -13.25), "size": Vector3(13.8, 0.3, 9.5), "rot": 0.0, "kind": "overhead", "visual": "roof", "tint": 2},
	{"name": "HallRoofC", "pos": Vector3(0.0, 4.55, -13.25), "size": Vector3(8.0, 0.3, 9.5), "rot": 0.0, "kind": "overhead", "visual": "roof", "tint": 2},
	{"name": "HallRoofE", "pos": Vector3(13.9, 4.55, -13.25), "size": Vector3(13.8, 0.3, 9.5), "rot": 0.0, "kind": "overhead", "visual": "roof", "tint": 2},
	{"name": "FirewallW", "pos": Vector3(-20.8, 5.3, -13.25), "size": Vector3(9.5, 1.8, 0.4), "rot": 90.0, "kind": "solid", "visual": "cladding", "tint": 0, "minimap": false, "gi": false},
	{"name": "FirewallE", "pos": Vector3(20.8, 5.3, -13.25), "size": Vector3(9.5, 1.8, 0.4), "rot": 90.0, "kind": "solid", "visual": "cladding", "tint": 1, "minimap": false, "gi": false},
	{"name": "RoofParapetW", "pos": Vector3(-14.0, 5.2, -8.85), "size": Vector3(6.0, 1.0, 0.4), "rot": 0.0, "kind": "solid", "visual": "barrier", "tint": 4, "minimap": false, "gi": false},
	{"name": "RoofParapetC", "pos": Vector3(0.0, 5.2, -8.85), "size": Vector3(6.0, 1.0, 0.4), "rot": 0.0, "kind": "solid", "visual": "barrier", "tint": 4, "minimap": false, "gi": false},
	{"name": "RoofParapetE", "pos": Vector3(14.0, 5.2, -8.85), "size": Vector3(6.0, 1.0, 0.4), "rot": 0.0, "kind": "solid", "visual": "barrier", "tint": 4, "minimap": false, "gi": false},
	# Hall interior: door screens, centre container, pillars, cover.
	{"name": "HallScreenW", "pos": Vector3(-17.5, 1.3, -13.4), "size": Vector3(6.1, 2.6, 2.44), "rot": 90.0, "kind": "solid", "visual": "container", "tint": 0},
	{"name": "HallScreenE", "pos": Vector3(17.5, 1.3, -13.4), "size": Vector3(6.1, 2.6, 2.44), "rot": 90.0, "kind": "solid", "visual": "container", "tint": 1},
	{"name": "HallCentre", "pos": Vector3(0.0, 1.3, -13.0), "size": Vector3(6.1, 2.6, 2.44), "rot": 0.0, "kind": "solid", "visual": "container", "tint": 2},
	{"name": "HallPillarW", "pos": Vector3(-6.5, 2.2, -13.0), "size": Vector3(0.7, 4.4, 0.7), "rot": 0.0, "kind": "solid", "visual": "pillar", "tint": 4},
	{"name": "HallPillarE", "pos": Vector3(6.5, 2.2, -13.0), "size": Vector3(0.7, 4.4, 0.7), "rot": 0.0, "kind": "solid", "visual": "pillar", "tint": 4},
	{"name": "HallPillarNW", "pos": Vector3(-13.0, 2.2, -16.6), "size": Vector3(0.7, 4.4, 0.7), "rot": 0.0, "kind": "solid", "visual": "pillar", "tint": 4},
	{"name": "HallPillarNE", "pos": Vector3(13.0, 2.2, -16.6), "size": Vector3(0.7, 4.4, 0.7), "rot": 0.0, "kind": "solid", "visual": "pillar", "tint": 4},
	{"name": "HallCrateW", "pos": Vector3(-10.0, 0.55, -10.9), "size": Vector3(1.6, 1.1, 1.6), "rot": 0.0, "kind": "solid", "visual": "crate", "tint": 3},
	{"name": "HallCrateE", "pos": Vector3(10.0, 0.55, -10.9), "size": Vector3(1.6, 1.1, 1.6), "rot": 0.0, "kind": "solid", "visual": "crate", "tint": 3},
	{"name": "HallCrateNW", "pos": Vector3(-4.6, 0.55, -16.4), "size": Vector3(1.6, 1.1, 1.6), "rot": 0.0, "kind": "solid", "visual": "crate", "tint": 3},
	{"name": "HallCrateNE", "pos": Vector3(4.6, 0.55, -16.4), "size": Vector3(1.6, 1.1, 1.6), "rot": 0.0, "kind": "solid", "visual": "crate", "tint": 3},
	{"name": "HallDoorBarrierW", "pos": Vector3(-13.0, 0.5, -10.3), "size": Vector3(3.6, 1.0, 0.55), "rot": 90.0, "kind": "solid", "visual": "barrier", "tint": 4},
	{"name": "HallDoorBarrierC", "pos": Vector3(0.0, 0.5, -10.3), "size": Vector3(3.6, 1.0, 0.55), "rot": 90.0, "kind": "solid", "visual": "barrier", "tint": 4},
	{"name": "HallDoorBarrierE", "pos": Vector3(13.0, 0.5, -10.3), "size": Vector3(3.6, 1.0, 0.55), "rot": 90.0, "kind": "solid", "visual": "barrier", "tint": 4},
	{"name": "HallWallContW", "pos": Vector3(-7.0, 1.3, -9.9), "size": Vector3(3.05, 2.6, 2.44), "rot": 0.0, "kind": "solid", "visual": "container", "tint": 2},
	{"name": "HallWallContE", "pos": Vector3(7.0, 1.3, -9.9), "size": Vector3(3.05, 2.6, 2.44), "rot": 0.0, "kind": "solid", "visual": "container", "tint": 2},
	{"name": "HallBarrelsW", "pos": Vector3(-15.6, 0.45, -16.7), "size": Vector3(1.3, 0.9, 1.3), "rot": 0.0, "kind": "solid", "visual": "barrel", "tint": 0},
	{"name": "HallBarrelsE", "pos": Vector3(15.6, 0.45, -16.7), "size": Vector3(1.3, 0.9, 1.3), "rot": 0.0, "kind": "solid", "visual": "barrel", "tint": 1},
	{"name": "HallStripW2", "pos": Vector3(-14.0, 4.32, -13.0), "size": Vector3(3.2, 0.12, 0.5), "rot": 0.0, "kind": "overhead", "visual": "strip", "tint": 4, "minimap": false, "gi": false},
	{"name": "HallStripW1", "pos": Vector3(-7.0, 4.32, -13.0), "size": Vector3(3.2, 0.12, 0.5), "rot": 0.0, "kind": "overhead", "visual": "strip", "tint": 4, "minimap": false, "gi": false},
	{"name": "HallStripC", "pos": Vector3(0.0, 4.32, -13.0), "size": Vector3(3.2, 0.12, 0.5), "rot": 0.0, "kind": "overhead", "visual": "strip", "tint": 4, "minimap": false, "gi": false},
	{"name": "HallStripE1", "pos": Vector3(7.0, 4.32, -13.0), "size": Vector3(3.2, 0.12, 0.5), "rot": 0.0, "kind": "overhead", "visual": "strip", "tint": 4, "minimap": false, "gi": false},
	{"name": "HallStripE2", "pos": Vector3(14.0, 4.32, -13.0), "size": Vector3(3.2, 0.12, 0.5), "rot": 0.0, "kind": "overhead", "visual": "strip", "tint": 4, "minimap": false, "gi": false},
	# --- Base centre screens (h3.8 cladding, centre door 3.6 m).
	{"name": "ScreenWN", "pos": Vector3(-20.8, 1.9, -3.95), "size": Vector3(9.1, 3.8, 0.35), "rot": 90.0, "kind": "solid", "visual": "cladding", "tint": 0},
	{"name": "ScreenWS", "pos": Vector3(-20.8, 1.9, 6.35), "size": Vector3(4.3, 3.8, 0.35), "rot": 90.0, "kind": "solid", "visual": "cladding", "tint": 0},
	{"name": "ScreenEN", "pos": Vector3(20.8, 1.9, -3.95), "size": Vector3(9.1, 3.8, 0.35), "rot": 90.0, "kind": "solid", "visual": "cladding", "tint": 1},
	{"name": "ScreenES", "pos": Vector3(20.8, 1.9, 6.35), "size": Vector3(4.3, 3.8, 0.35), "rot": 90.0, "kind": "solid", "visual": "cladding", "tint": 1},
	# Interior base container south of the offset centre door:
	# door exit S-turns around it; centre spawn sits behind the
	# long north screen, off the door axis.
	{"name": "BaseContWS", "pos": Vector3(-23.4, 1.3, 5.2), "size": Vector3(3.05, 2.6, 2.44), "rot": 90.0, "kind": "solid", "visual": "container", "tint": 0},
	{"name": "BaseContES", "pos": Vector3(23.4, 1.3, 5.2), "size": Vector3(3.05, 2.6, 2.44), "rot": 90.0, "kind": "solid", "visual": "container", "tint": 1},
	# --- Apron (centre lane): crane, platform, stacks, cover.
	{"name": "CraneLegNW", "pos": Vector3(-3.2, 3.2, -4.6), "size": Vector3(0.8, 6.4, 0.8), "rot": 0.0, "kind": "solid", "visual": "pillar", "tint": 4},
	{"name": "CraneLegNE", "pos": Vector3(3.2, 3.2, -4.6), "size": Vector3(0.8, 6.4, 0.8), "rot": 0.0, "kind": "solid", "visual": "pillar", "tint": 4},
	{"name": "CraneLegSW", "pos": Vector3(-3.2, 3.2, 4.6), "size": Vector3(0.8, 6.4, 0.8), "rot": 0.0, "kind": "solid", "visual": "pillar", "tint": 4},
	{"name": "CraneLegSE", "pos": Vector3(3.2, 3.2, 4.6), "size": Vector3(0.8, 6.4, 0.8), "rot": 0.0, "kind": "solid", "visual": "pillar", "tint": 4},
	{"name": "CraneBridge", "pos": Vector3(0.0, 6.75, 0.0), "size": Vector3(0.9, 0.7, 11.4), "rot": 0.0, "kind": "overhead", "visual": "beam", "tint": 3, "minimap": false},
	{"name": "CraneRailN", "pos": Vector3(0.0, 6.75, -4.6), "size": Vector3(7.3, 0.7, 0.7), "rot": 0.0, "kind": "overhead", "visual": "beam", "tint": 3, "minimap": false},
	{"name": "CraneRailS", "pos": Vector3(0.0, 6.75, 4.6), "size": Vector3(7.3, 0.7, 0.7), "rot": 0.0, "kind": "overhead", "visual": "beam", "tint": 3, "minimap": false},
	{"name": "CraneTrolley", "pos": Vector3(0.0, 6.1, 0.0), "size": Vector3(1.4, 0.8, 1.4), "rot": 0.0, "kind": "overhead", "visual": "beam", "tint": 4, "minimap": false, "gi": false},
	{"name": "CraneCable", "pos": Vector3(0.0, 5.25, 0.0), "size": Vector3(0.08, 0.9, 0.08), "rot": 0.0, "kind": "overhead", "visual": "beam", "tint": 4, "minimap": false, "gi": false},
	{"name": "CraneLoad", "pos": Vector3(0.0, 3.5, 0.0), "size": Vector3(6.1, 2.6, 2.44), "rot": 90.0, "kind": "overhead", "visual": "container", "tint": 2},
	{"name": "DockPlatform", "pos": Vector3(0.0, 0.175, 0.0), "size": Vector3(9.0, 0.35, 6.4), "rot": 0.0, "kind": "solid", "visual": "platform", "tint": 4},
	{"name": "PlatformBarrierW", "pos": Vector3(-2.8, 0.8, 0.0), "size": Vector3(3.6, 0.9, 0.55), "rot": 90.0, "kind": "solid", "visual": "barrier", "tint": 4},
	{"name": "PlatformBarrierE", "pos": Vector3(2.8, 0.8, 0.0), "size": Vector3(3.6, 0.9, 0.55), "rot": 90.0, "kind": "solid", "visual": "barrier", "tint": 4},
	{"name": "PlatformCrateN", "pos": Vector3(0.0, 0.8, -2.3), "size": Vector3(1.4, 0.9, 1.4), "rot": 0.0, "kind": "solid", "visual": "crate", "tint": 3},
	{"name": "PlatformCrateS", "pos": Vector3(0.0, 0.8, 2.3), "size": Vector3(1.4, 0.9, 1.4), "rot": 0.0, "kind": "solid", "visual": "crate", "tint": 3},
	{"name": "ApronStackW", "pos": Vector3(-12.0, 1.3, 0.0), "size": Vector3(6.1, 2.6, 2.44), "rot": 90.0, "kind": "solid", "visual": "container", "tint": 3},
	{"name": "ApronStackWTop", "pos": Vector3(-12.0, 3.9, 0.0), "size": Vector3(6.1, 2.6, 2.44), "rot": 0.0, "kind": "overhead", "visual": "container", "tint": 2},
	{"name": "ApronStackE", "pos": Vector3(12.0, 1.3, 0.0), "size": Vector3(6.1, 2.6, 2.44), "rot": 90.0, "kind": "solid", "visual": "container", "tint": 3},
	{"name": "ApronStackETop", "pos": Vector3(12.0, 3.9, 0.0), "size": Vector3(6.1, 2.6, 2.44), "rot": 0.0, "kind": "overhead", "visual": "container", "tint": 2},
	{"name": "ShoulderWN", "pos": Vector3(-16.5, 1.3, -4.6), "size": Vector3(3.05, 2.6, 2.44), "rot": 0.0, "kind": "solid", "visual": "container", "tint": 5},
	{"name": "ShoulderWS", "pos": Vector3(-16.5, 1.3, 4.6), "size": Vector3(3.05, 2.6, 2.44), "rot": 0.0, "kind": "solid", "visual": "container", "tint": 5},
	{"name": "ShoulderEN", "pos": Vector3(16.5, 1.3, -4.6), "size": Vector3(3.05, 2.6, 2.44), "rot": 0.0, "kind": "solid", "visual": "container", "tint": 5},
	{"name": "ShoulderES", "pos": Vector3(16.5, 1.3, 4.6), "size": Vector3(3.05, 2.6, 2.44), "rot": 0.0, "kind": "solid", "visual": "container", "tint": 5},
	{"name": "WallContWN", "pos": Vector3(-7.0, 1.3, -7.3), "size": Vector3(3.05, 2.6, 2.44), "rot": 0.0, "kind": "solid", "visual": "container", "tint": 2},
	{"name": "WallContWS", "pos": Vector3(-7.0, 1.3, 7.3), "size": Vector3(3.05, 2.6, 2.44), "rot": 0.0, "kind": "solid", "visual": "container", "tint": 2},
	{"name": "WallContEN", "pos": Vector3(7.0, 1.3, -7.3), "size": Vector3(3.05, 2.6, 2.44), "rot": 0.0, "kind": "solid", "visual": "container", "tint": 2},
	{"name": "WallContES", "pos": Vector3(7.0, 1.3, 7.3), "size": Vector3(3.05, 2.6, 2.44), "rot": 0.0, "kind": "solid", "visual": "container", "tint": 2},
	{"name": "ApronBarrierWN", "pos": Vector3(-7.0, 0.5, -4.5), "size": Vector3(3.6, 1.0, 0.55), "rot": 90.0, "kind": "solid", "visual": "barrier", "tint": 4},
	{"name": "ApronBarrierWS", "pos": Vector3(-7.0, 0.5, 4.5), "size": Vector3(3.6, 1.0, 0.55), "rot": 90.0, "kind": "solid", "visual": "barrier", "tint": 4},
	{"name": "ApronBarrierEN", "pos": Vector3(7.0, 0.5, -4.5), "size": Vector3(3.6, 1.0, 0.55), "rot": 90.0, "kind": "solid", "visual": "barrier", "tint": 4},
	{"name": "ApronBarrierES", "pos": Vector3(7.0, 0.5, 4.5), "size": Vector3(3.6, 1.0, 0.55), "rot": 90.0, "kind": "solid", "visual": "barrier", "tint": 4},
	{"name": "ApronCrateWN", "pos": Vector3(-10.5, 0.55, -6.8), "size": Vector3(1.6, 1.1, 1.6), "rot": 0.0, "kind": "solid", "visual": "crate", "tint": 3},
	{"name": "ApronCrateWS", "pos": Vector3(-10.5, 0.55, 6.8), "size": Vector3(1.6, 1.1, 1.6), "rot": 0.0, "kind": "solid", "visual": "crate", "tint": 3},
	{"name": "ApronCrateEN", "pos": Vector3(10.5, 0.55, -6.8), "size": Vector3(1.6, 1.1, 1.6), "rot": 0.0, "kind": "solid", "visual": "crate", "tint": 3},
	{"name": "ApronCrateES", "pos": Vector3(10.5, 0.55, 6.8), "size": Vector3(1.6, 1.1, 1.6), "rot": 0.0, "kind": "solid", "visual": "crate", "tint": 3},
	{"name": "ApronBarrelsWN", "pos": Vector3(-4.6, 0.45, -6.9), "size": Vector3(1.3, 0.9, 1.3), "rot": 0.0, "kind": "solid", "visual": "barrel", "tint": 2},
	{"name": "ApronBarrelsWS", "pos": Vector3(-4.6, 0.45, 6.9), "size": Vector3(1.3, 0.9, 1.3), "rot": 0.0, "kind": "solid", "visual": "barrel", "tint": 2},
	{"name": "ApronBarrelsEN", "pos": Vector3(4.6, 0.45, -6.9), "size": Vector3(1.3, 0.9, 1.3), "rot": 0.0, "kind": "solid", "visual": "barrel", "tint": 2},
	{"name": "ApronBarrelsES", "pos": Vector3(4.6, 0.45, 6.9), "size": Vector3(1.3, 0.9, 1.3), "rot": 0.0, "kind": "solid", "visual": "barrel", "tint": 2},
	{"name": "ConnectorBlockN", "pos": Vector3(0.0, 1.3, -6.6), "size": Vector3(3.05, 2.6, 2.44), "rot": 0.0, "kind": "solid", "visual": "container", "tint": 5},
	{"name": "ConnectorBlockS", "pos": Vector3(0.0, 1.3, 6.6), "size": Vector3(3.05, 2.6, 2.44), "rot": 0.0, "kind": "solid", "visual": "container", "tint": 5},
	{"name": "DomBarrierW", "pos": Vector3(-16.0, 0.5, -2.6), "size": Vector3(3.6, 1.0, 0.55), "rot": 0.0, "kind": "solid", "visual": "barrier", "tint": 4},
	{"name": "DomBarrierE", "pos": Vector3(16.0, 0.5, -2.6), "size": Vector3(3.6, 1.0, 0.55), "rot": 0.0, "kind": "solid", "visual": "barrier", "tint": 4},
	# --- Alley (south lane): shed wall, awnings, pipe bridge, cover.
	{"name": "ShedWallW", "pos": Vector3(-18.0, 2.2, 8.5), "size": Vector3(5.6, 4.4, 0.35), "rot": 0.0, "kind": "solid", "visual": "cladding", "tint": 4},
	{"name": "ShedWallWM", "pos": Vector3(-6.5, 2.2, 8.5), "size": Vector3(8.6, 4.4, 0.35), "rot": 0.0, "kind": "solid", "visual": "cladding", "tint": 4},
	{"name": "ShedWallEM", "pos": Vector3(6.5, 2.2, 8.5), "size": Vector3(8.6, 4.4, 0.35), "rot": 0.0, "kind": "solid", "visual": "cladding", "tint": 4},
	{"name": "ShedWallE", "pos": Vector3(18.0, 2.2, 8.5), "size": Vector3(5.6, 4.4, 0.35), "rot": 0.0, "kind": "solid", "visual": "cladding", "tint": 4},
	{"name": "AwningW", "pos": Vector3(-18.0, 3.6, 9.8), "size": Vector3(5.6, 0.18, 2.6), "rot": 0.0, "kind": "overhead", "visual": "awning", "tint": 4, "minimap": false},
	{"name": "AwningWM", "pos": Vector3(-6.5, 3.6, 9.8), "size": Vector3(8.6, 0.18, 2.6), "rot": 0.0, "kind": "overhead", "visual": "awning", "tint": 4, "minimap": false},
	{"name": "AwningEM", "pos": Vector3(6.5, 3.6, 9.8), "size": Vector3(8.6, 0.18, 2.6), "rot": 0.0, "kind": "overhead", "visual": "awning", "tint": 4, "minimap": false},
	{"name": "AwningE", "pos": Vector3(18.0, 3.6, 9.8), "size": Vector3(5.6, 0.18, 2.6), "rot": 0.0, "kind": "overhead", "visual": "awning", "tint": 4, "minimap": false},
	{"name": "AwningPostW", "pos": Vector3(-16.9, 1.8, 11.0), "size": Vector3(0.35, 3.6, 0.35), "rot": 0.0, "kind": "solid", "visual": "pillar", "tint": 4},
	{"name": "AlleyWallContW", "pos": Vector3(-7.0, 1.3, 9.9), "size": Vector3(3.05, 2.6, 2.44), "rot": 0.0, "kind": "solid", "visual": "container", "tint": 2},
	{"name": "AlleyWallContE", "pos": Vector3(7.0, 1.3, 9.9), "size": Vector3(3.05, 2.6, 2.44), "rot": 0.0, "kind": "solid", "visual": "container", "tint": 2},
	{"name": "AwningPostE", "pos": Vector3(16.9, 1.8, 11.0), "size": Vector3(0.35, 3.6, 0.35), "rot": 0.0, "kind": "solid", "visual": "pillar", "tint": 4},
	{"name": "AlleyCentre", "pos": Vector3(0.0, 1.3, 14.9), "size": Vector3(6.1, 2.6, 2.44), "rot": 90.0, "kind": "solid", "visual": "container", "tint": 2},
	{"name": "AlleyCrateMantleW", "pos": Vector3(-1.9, 0.55, 14.9), "size": Vector3(1.6, 1.1, 1.6), "rot": 0.0, "kind": "solid", "visual": "crate", "tint": 3},
	{"name": "AlleyCrateMantleE", "pos": Vector3(1.9, 0.55, 14.9), "size": Vector3(1.6, 1.1, 1.6), "rot": 0.0, "kind": "solid", "visual": "crate", "tint": 3},
	{"name": "AlleyScreenW", "pos": Vector3(-22.5, 1.3, 13.6), "size": Vector3(6.1, 2.6, 2.44), "rot": 90.0, "kind": "solid", "visual": "container", "tint": 0},
	{"name": "AlleyScreenE", "pos": Vector3(22.5, 1.3, 13.6), "size": Vector3(6.1, 2.6, 2.44), "rot": 90.0, "kind": "solid", "visual": "container", "tint": 1},
	{"name": "AlleyDoorBarrierW", "pos": Vector3(-13.0, 0.5, 10.3), "size": Vector3(3.6, 1.0, 0.55), "rot": 90.0, "kind": "solid", "visual": "barrier", "tint": 4},
	{"name": "AlleyDoorBarrierC", "pos": Vector3(0.0, 0.5, 10.3), "size": Vector3(3.6, 1.0, 0.55), "rot": 90.0, "kind": "solid", "visual": "barrier", "tint": 4},
	{"name": "AlleyDoorBarrierE", "pos": Vector3(13.0, 0.5, 10.3), "size": Vector3(3.6, 1.0, 0.55), "rot": 90.0, "kind": "solid", "visual": "barrier", "tint": 4},
	{"name": "AlleyCrateW", "pos": Vector3(-8.0, 0.55, 15.9), "size": Vector3(1.6, 1.1, 1.6), "rot": 0.0, "kind": "solid", "visual": "crate", "tint": 3},
	{"name": "AlleyCrateE", "pos": Vector3(8.0, 0.55, 15.9), "size": Vector3(1.6, 1.1, 1.6), "rot": 0.0, "kind": "solid", "visual": "crate", "tint": 3},
	{"name": "AlleyBarrierW", "pos": Vector3(-8.0, 0.5, 12.6), "size": Vector3(3.6, 1.0, 0.55), "rot": 0.0, "kind": "solid", "visual": "barrier", "tint": 4},
	{"name": "AlleyBarrierE", "pos": Vector3(8.0, 0.5, 12.6), "size": Vector3(3.6, 1.0, 0.55), "rot": 0.0, "kind": "solid", "visual": "barrier", "tint": 4},
	{"name": "AlleyBarrelsW", "pos": Vector3(-16.0, 0.45, 16.4), "size": Vector3(1.3, 0.9, 1.3), "rot": 0.0, "kind": "solid", "visual": "barrel", "tint": 0},
	{"name": "AlleyBarrelsE", "pos": Vector3(16.0, 0.45, 16.4), "size": Vector3(1.3, 0.9, 1.3), "rot": 0.0, "kind": "solid", "visual": "barrel", "tint": 1},
	{"name": "AlleyStackW", "pos": Vector3(-16.0, 0.55, 12.2), "size": Vector3(1.6, 1.1, 1.6), "rot": 0.0, "kind": "solid", "visual": "crate", "tint": 3},
	{"name": "AlleyStackWTop", "pos": Vector3(-16.0, 1.65, 12.2), "size": Vector3(1.6, 1.1, 1.6), "rot": 0.0, "kind": "overhead", "visual": "crate", "tint": 3},
	{"name": "AlleyStackE", "pos": Vector3(16.0, 0.55, 12.2), "size": Vector3(1.6, 1.1, 1.6), "rot": 0.0, "kind": "solid", "visual": "crate", "tint": 3},
	{"name": "AlleyStackETop", "pos": Vector3(16.0, 1.65, 12.2), "size": Vector3(1.6, 1.1, 1.6), "rot": 0.0, "kind": "overhead", "visual": "crate", "tint": 3},
	{"name": "PipeBridge", "pos": Vector3(0.0, 3.5, 13.25), "size": Vector3(0.55, 0.55, 9.5), "rot": 0.0, "kind": "overhead", "visual": "pipe", "tint": 5, "minimap": false},
	{"name": "PipeSupportN", "pos": Vector3(0.0, 3.0, 11.5), "size": Vector3(0.3, 0.9, 0.3), "rot": 0.0, "kind": "overhead", "visual": "beam", "tint": 4, "minimap": false, "gi": false},
	{"name": "PipeSupportS", "pos": Vector3(0.0, 3.0, 16.5), "size": Vector3(0.3, 0.9, 0.3), "rot": 0.0, "kind": "overhead", "visual": "beam", "tint": 4, "minimap": false, "gi": false},
]

static func _dry_dock_def() -> Dictionary:
	var ffa: Array[Vector3] = []
	ffa.append_array(DOCK_SPAWNS)
	ffa.append_array([
		Vector3(-10.5, 0.0, -16.2), Vector3(10.5, 0.0, -16.2),
		Vector3(-10.5, 0.0, 16.6), Vector3(10.5, 0.0, 16.6)])
	var bot_ffa: Array[Vector3] = [
		Vector3(-25.5, 0.9, -13.0), Vector3(-25.5, 0.9, 13.0),
		Vector3(-25.5, 0.9, -6.0), Vector3(-25.5, 0.9, 6.0),
		Vector3(-25.5, 0.9, 0.0), Vector3(25.5, 0.9, -13.0),
		Vector3(25.5, 0.9, 13.0), Vector3(25.5, 0.9, -6.0),
		Vector3(25.5, 0.9, 6.0), Vector3(-10.5, 0.9, -16.2),
		Vector3(10.5, 0.9, -16.2), Vector3(-10.5, 0.9, 16.6),
		Vector3(10.5, 0.9, 16.6), Vector3(-19.0, 0.9, -13.0),
		Vector3(19.0, 0.9, -13.0), Vector3(-19.0, 0.9, 13.0),
		Vector3(19.0, 0.9, 13.0), Vector3(-7.0, 0.9, 0.0),
		Vector3(7.0, 0.9, 0.0), Vector3(-13.0, 0.9, 4.5)]
	return {
		"id": MapId.DRY_DOCK,
		"name": MAP_NAMES[MapId.DRY_DOCK],
		"layout": DOCK_LAYOUT,
		"bounds": Vector2(28.0, 18.0),
		"spawns": DOCK_SPAWNS.duplicate(),
		"ffa_spawns": ffa,
		"player_spawn": Vector3(25.5, 1.2, 0.0),
		"player_yaw": 1.571,
		"team1_spawns": [
			Vector3(25.5, 0.9, -13.0), Vector3(25.5, 0.9, 13.0),
			Vector3(25.5, 0.9, -6.0), Vector3(25.5, 0.9, 6.0),
			Vector3(25.5, 0.9, 0.0)],
		"team2_spawns": [
			Vector3(-25.5, 0.9, -13.0), Vector3(-25.5, 0.9, 13.0),
			Vector3(-25.5, 0.9, -6.0), Vector3(-25.5, 0.9, 6.0),
			Vector3(-25.5, 0.9, 0.0)],
		"bot_ffa_spawns": bot_ffa,
		"patrol": DOCK_SPAWNS.duplicate(),
		# Hardpoint rotation: platform, hall west, alley east,
		# hall east, alley west (alternating near-base hills).
		"hills": [
			Vector3(0.0, 0.0, 0.0), Vector3(-10.5, 0.0, -13.0),
			Vector3(10.5, 0.0, 13.5), Vector3(10.5, 0.0, -13.0),
			Vector3(-10.5, 0.0, 13.5)],
		"dom_points": [
			Vector3(19.0, 0.0, 2.8), Vector3(0.0, 0.0, 0.0),
			Vector3(-19.0, 0.0, 2.8)],
		"plate_spots": [
			Vector3(-19.0, 0.0, -4.5), Vector3(19.0, 0.0, 4.5),
			Vector3(0.0, 0.0, -16.2), Vector3(0.0, 0.0, 16.6),
			Vector3(-13.0, 0.0, 4.5), Vector3(13.0, 0.0, -4.5)],
		"equipment_spots": {
			Grenade.Kind.FLASH: Vector3(-13.0, 0.0, -4.5),
			Grenade.Kind.SMOKE: Vector3(13.0, 0.0, 4.5),
			Grenade.Kind.STUN: Vector3(1.2, 0.0, 10.3),
			Grenade.Kind.FRAG: Vector3(-1.2, 0.0, -10.3)},
		"navmesh_path": "res://resources/dry_dock_navmesh.tres",
		"perimeter_h": 4.4,
		# Interior acoustic volume: warehouse hall (walls z -8.5..-18,
		# ends x +/-20.8, roof y 4.4). Listener inside = boxy reverb.
		"reverb_zones": [[Vector3(0.0, 2.2, -13.25),
			Vector3(41.6, 4.4, 9.5)]],
		# Interior reflection probe over the same hall volume
		# (2026-12-22): captures the hall once so interior
		# ambient/reflections stop reading outdoor sky. Intensity
		# above the arena probe's 0.65 — interior surfaces are
		# mostly rough, the probe is their ambient colour source.
		"interior_probe": {"pos": Vector3(0.0, 2.2, -13.25),
			"size": Vector3(41.6, 4.4, 9.5), "intensity": 1.0},
		# Ground paint: [pos, size(Vector2), colour key]. Keys are
		# ArenaNeon's paint family (white/cyan/rust/blue, no yellow).
		"markings": [
			[Vector3(0, 0.015, -5.9), Vector2(38, 0.18), "white"],
			[Vector3(0, 0.015, 5.9), Vector2(38, 0.18), "white"],
			[Vector3(-13.0, 0.015, 0), Vector2(0.18, 15), "cyan"],
			[Vector3(13.0, 0.015, 0), Vector2(0.18, 15), "cyan"],
			[Vector3(0, 0.012, -13.0), Vector2(36, 0.18), "white"],
			[Vector3(0, 0.012, 13.0), Vector2(38, 0.18), "white"],
			[Vector3(-5.2, 0.016, 0), Vector2(0.22, 7.6), "white"],
			[Vector3(5.2, 0.016, 0), Vector2(0.22, 7.6), "white"],
			[Vector3(0, 0.016, -3.9), Vector2(10.4, 0.22), "white"],
			[Vector3(0, 0.016, 3.9), Vector2(10.4, 0.22), "white"],
			[Vector3(-24.6, 0.010, 0), Vector2(6.4, 34), "rust"],
			[Vector3(24.6, 0.010, 0), Vector2(6.4, 34), "blue"]],
		# Wall signs: [region, pos, rot_y, width] on the signage atlas.
		# visual3: signs reseated into pilaster bays (pilasters every
		# 4 m from -26 / -16, seam at h*0.58=2.55) and proud of the
		# pilaster/rib faces - the old spots were sliced by both and
		# the 5.2 m SECTOR read as a billboard (map1 datum is 3.8 m).
		"wall_signs": [
			["sector", Vector3(-8.0, 2.25, -8.22), 0.0, 3.8],
			["keepclear", Vector3(8.0, 2.0, -8.22), 0.0, 1.9],
			["harbor", Vector3(16.0, 2.0, -8.22), 0.0, 1.7],
			["noentry", Vector3(-16.0, 2.0, -8.22), 0.0, 1.7],
			["sector", Vector3(8.0, 2.25, 8.22), 180.0, 3.8],
			["keepclear", Vector3(-8.0, 2.0, 8.22), 180.0, 1.9],
			["harbor", Vector3(-16.0, 2.0, 8.22), 180.0, 1.7],
			["harbor", Vector3(16.0, 2.0, 8.22), 180.0, 1.7],
			["sector", Vector3(0.0, 2.25, -17.88), 0.0, 3.8],
			["keepclear", Vector3(-12.0, 2.0, -17.88), 0.0, 1.9],
			["harbor", Vector3(12.0, 2.0, -17.88), 0.0, 1.7],
			["keepclear", Vector3(0.0, 2.0, 17.88), 180.0, 1.9],
			["noentry", Vector3(-12.0, 2.0, 17.88), 180.0, 1.7],
			["noentry", Vector3(12.0, 2.0, 17.88), 180.0, 1.7],
			["harbor", Vector3(-27.88, 2.0, -2.0), 90.0, 1.7],
			["harbor", Vector3(27.88, 2.0, 2.0), -90.0, 1.7]],
		# Ground decals: [region, pos, rot_y, width] laid flat.
		"ground_decals": [
			["ground07", Vector3(-16.0, 0.03, 0.0), 90.0, 3.0],
			["ground12", Vector3(16.0, 0.03, 0.0), -90.0, 3.0],
			["ground12", Vector3(-10.5, 0.03, -13.0), 90.0, 2.6],
			["ground07", Vector3(10.5, 0.03, 13.5), -90.0, 2.6],
			["chevron", Vector3(-13.0, 0.03, -6.8), 180.0, 2.2],
			["chevron", Vector3(13.0, 0.03, 6.8), 0.0, 2.2],
			["chevron", Vector3(-13.0, 0.03, 6.8), 0.0, 2.2],
			["chevron", Vector3(13.0, 0.03, -6.8), 180.0, 2.2],
			["oil", Vector3(-4.6, 0.025, -6.9), 40.0, 2.5],
			["oil", Vector3(4.6, 0.025, 6.9), 130.0, 2.5],
			["oil", Vector3(-15.6, 0.025, -16.7), 80.0, 2.5],
			["oil", Vector3(15.6, 0.025, 16.4), 10.0, 2.5],
			["oil", Vector3(0.0, 0.025, -6.5), 60.0, 2.5],
			["oil", Vector3(0.0, 0.025, 6.5), 150.0, 2.5]],
		# Ladders: [volume pos, volume size, climb_dir, visual pos,
		# visual height, visual rot_y]. Roof ladders on the hall's
		# apron face (exposed climb); stack ladders on the outer
		# faces of the apron container stacks.
		"ladders": [
			[Vector3(-16.9, 2.45, -7.9), Vector3(1.0, 4.9, 0.9), Vector3(0, 0, -1), Vector3(-16.9, 0.0, -8.18), 4.7, 0.0],
			[Vector3(16.9, 2.45, -7.9), Vector3(1.0, 4.9, 0.9), Vector3(0, 0, -1), Vector3(16.9, 0.0, -8.18), 4.7, 0.0],
			[Vector3(-15.6, 2.7, 0.0), Vector3(0.9, 5.4, 1.0), Vector3(1, 0, 0), Vector3(-15.25, 0.0, 0.0), 5.2, 90.0],
			[Vector3(15.6, 2.7, 0.0), Vector3(0.9, 5.4, 1.0), Vector3(-1, 0, 0), Vector3(15.25, 0.0, 0.0), 5.2, 90.0]],
		"light_poles": [
			Vector3(-24, 0, -16.5), Vector3(24, 0, -16.5),
			Vector3(-24, 0, 16.5), Vector3(24, 0, 16.5)],
	}
