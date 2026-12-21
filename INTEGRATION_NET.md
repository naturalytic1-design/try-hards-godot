# Networking — LAN PvP integration

LAN PvP for Try Hards (`scripts/net_manager.gd` +
`scripts/player_sync.gd`), Godot 4 built-in multiplayer (ENet).
Server-authoritative: the host (peer 1) owns every player's
health/kills; clients send state + damage requests to the host, the
host validates, relays state and broadcasts health/score. Max 8
players (host + 7).

## Fixed ports

- Game traffic: **ENet UDP 7777** (`TryHardsNetManager.GAME_PORT`)
- LAN discovery: **UDP broadcast 7778** (`DISCOVERY_PORT`). The host
  answers `TRYHARDS` discovery requests; clients broadcast and collect
  replies.

## Wiring in main.gd

```gdscript
_net = TryHardsNetManager.new()
_net.name = "NetManager"
add_child(_net)
_net.register_local_player(_movement, _combat)
```

On match end / quit to menu: `_net.stop_match()`.

## API (TryHardsNetManager)

- `host_match(player_name) -> Error` — ENet server on 7777 + discovery
  responder.
- `join_match(address, player_name, port=7777) -> Error` — async
  connect; `match_started` fires on connect, `connection_failed` on
  failure.
- `discover_hosts(timeout_secs=2.0) -> Array` — async scan; entries are
  `{name, address, port, player_count}`. (`start_discovery()` /
  `get_discovered_hosts()` give a live-updating list;
  `host_discovered` signal per reply.)
- `stop_match()` — leave cleanly (host or client). Safe when offline.
- `report_hit(target_peer_id, damage, headshot)` — a local shot hit a
  remote player; routes to the server for validation.
- `report_shot(origin, end, weapon, hit_peer_id)` — every local shot,
  hit or miss, for suppression/tracer replication.
- Signals: `peer_joined(peer_id, name)`, `peer_left(peer_id)`,
  `match_started`, `match_ended(reason)`, `connection_failed(reason)`,
  `remote_hit_confirmed(damage, headshot, killed, victim_peer_id)`
  (wire to the hitmarker), `pvp_kill(shooter, victim)`,
  `score_updated(peer_id, kills)`,
  `player_health_updated(peer_id, health)`,
  `remote_shot(...)`, `player_death_event(...)`,
  `remote_player_sample(...)`, `grenade_replica_spawned(...)`,
  `prediction_corrected(seq, error_m)`.
- `get_player_info(peer_id) -> Dictionary` / `get_all_players()` —
  registry entries `{peer_id, name, position, yaw, pitch, health,
  kills}`.

## State replication

- Player state (position, yaw, pitch, movement state, stance, weapon,
  alive, move direction/speed) replicates at **20 Hz**
  (`STATE_SEND_HZ`) over unreliable RPC with sequence numbers; stale
  packets are dropped. Health and kills are never carried in state
  packets — they are server-authoritative and broadcast separately.
- Clients render remote players from a 100 ms snapshot buffer
  (`scripts/player_snapshot.gd`) and interpolate between samples.
- **PlayerSync** (`scripts/player_sync.gd`): one node per player under
  `NetManager/Players/<peer_id>`. The local node is logic-only (no
  body) so it never catches the local player's own hitscan; remote
  nodes are visible, hittable puppets driven by replicated state.
  `apply_damage()` on a remote node routes to the server in a match.
- Replication carries parameters only — no bone transforms. Remote
  animation is derived locally from replicated state.

## Replication events

- **Suppression shot relay:** the server validates each reported shot
  (origin vs validated position, equipped-gun fire rate), recomputes
  near-miss distance per peer from validated positions (occluded
  segments and the hit peer excluded), and relays `_rpc_remote_shot`
  to everyone else for suppression, tracers, muzzle and world gunshot.
- **Death/ragdoll event:** on a kill the server broadcasts
  `_rpc_death_event(killer, from_pos, headshot, weapon, impulse)`
  before the health mirror; peers play the procedural death / local
  ragdoll with that impulse until respawn.
- **Killcam samples:** the 20 Hz relay also emits
  `remote_player_sample(peer, pos, yaw, pitch, weapon, alive)`, feeding
  `Killcam` so a LAN killer's run-up replays from their replicated aim
  path.
- **Grenade replica:** a throw relays
  `_rpc_grenade_replica(id, thrower, kind, origin, velocity, fuse)`;
  other peers spawn a visual-only replica (bounces off world, never
  registers damage). The thrower keeps the real body.
- **Equipment / smoke:** `equipment_effect` and `smoke_cloud` signals
  carry replicated equipment effects to peers.

## Lag compensation

`scripts/lag_compensation.gd` — bounded hitbox-history rewind for
server-validated gun rays:

- The server keeps a 1 s ring buffer per player of validated position,
  facing, stance and hitbox capsules.
- A shot is validated against where the target was when the shooter
  saw it; rewind is clamped to **200 ms** maximum.
- The ping feeding the rewind is the server-measured ENet RTT; claimed
  ping/age/timestamp values are sanity-checked and can only lower the
  compensation, never raise it past measured + slack.
- Respawns, teleports and position discontinuities break the history,
  so a shot is never validated against a previous life.
- Geometry is checked by `ShotPipeline.validate_rewound_ray` against
  the rewound sample's hitbox capsules.

## Prediction Phase B (2026-12-21)

Phase A applied each ack's drift delta in one frame (rubber-band)
and multi-applied one clamp across an ack burst. Phase B
(`NetSeams.CorrectionSmoother` + Predictor accounting):

- Correction error spreads over ~180 ms (tau 60 ms), capped at
  3.5 m/s so correction motion stays inside the server speed
  credit; accumulated error past 1.25 m (teleport reject) snaps.
- Each prediction record stamps cumulative correction applied at
  send; the Predictor tracks cumulative correction issued and
  issues only the not-yet-issued part of an ack's drift
  (`desired_total - issued_cum`), so bursts/reorders/continuing
  clamps cannot double-apply or overshoot.
- Only clamp/reject acks carry correction information; accepted
  acks (auth echoes the claim, baseline follows claims) advance
  the watermark without cancelling a pending correction.
- Respawn/match-start/match-end clear pending predictions and
  queued correction together (`_reset_prediction`).

Still not input-replay reconciliation: inputs are not on the wire
and the server validates claimed positions (speed credit), it
does not simulate movement. That remains the top netcode gap.

## Disconnect behaviour

- Client leaves/drops: host removes the registry entry and frees the
  node; the match continues (`peer_left`).
- Host leaves: clients get `server_disconnected`, clean up and return
  to menu via `match_ended`.

## Tests

- `test/test_net.gd` — discovery codec, host/join state machine,
  registry + disconnect cleanup, server damage/kills, PlayerSync
  damage/state paths.
- `test/test_net_replication_events.gd` — shot relay validation,
  near-miss recompute, death-event corpse + impulse clamp, killcam
  remote replay, grenade replica.
- `test/test_lagcomp_slide.gd`, `test/test_phase9_netcode.gd`,
  `test/test_net_prediction_phase_a.gd`,
  `test/test_net_prediction_phase_b.gd` — lag-compensation rewind,
  prediction and correction (Phase B: simulated-latency harness).
- `tools/net_smoke_test.sh` — two-process ENet smoke test (host +
  client: connect, state sync both ways, client shot drops host
  health, client leaves, host keeps running).
