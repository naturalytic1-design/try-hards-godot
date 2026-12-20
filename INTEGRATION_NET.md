# Net stream — integration note for the rebuild lead

## What it is
LAN PvP networking (`scripts/net_manager.gd` + `scripts/player_sync.gd`),
Godot 4 built-in multiplayer (ENet). Server-authoritative: the host
(peer 1) owns every player's health/kills; clients send state + damage
requests to the host, the host relays state and broadcasts health/score.

## Fixed ports (documented, do not change without updating this file)
- Game traffic: **ENet UDP 7777** (`TryHardsNetManager.GAME_PORT`)
- LAN discovery: **UDP broadcast 7778** (`DISCOVERY_PORT`). Host answers
  `TRYHARDS` discovery requests; clients broadcast and collect replies.

## The 5 lines for main.gd (in `_ready()`, after the player is built)
```gdscript
_net = TryHardsNetManager.new()
_net.name = "NetManager"
add_child(_net)
_net.register_local_player(_movement, _combat)
```
On match end / quit to menu: `_net.stop_match()`.

## API (TryHardsNetManager)
- `host_match(player_name) -> Error` — ENet server on 7777 + discovery responder.
- `join_match(address, player_name, port=7777) -> Error` — async connect;
  `match_started` fires on connect, `connection_failed` on failure.
- `discover_hosts(timeout_secs=2.0) -> Array` — async scan; entries are
  `{name, address, port, player_count}`. (Also `start_discovery()` /
  `get_discovered_hosts()` for a live-updating list, `host_discovered` signal.)
- `stop_match()` — leave cleanly (host or client). Safe when offline.
- `report_hit(target_peer_id, damage, headshot)` — a local shot hit a
  remote player; routes to the server (directly if we are the server).
- Signals: `peer_joined(peer_id, name)`, `peer_left(peer_id)`,
  `match_ended(reason)`, `connection_failed(reason)`, `match_started`,
  `remote_hit_confirmed(damage, headshot, killed)` (our shot landed —
  wire to the hitmarker, e.g. `_combat.hit_confirmed.emit(dmg, head, killed)`),
  `score_updated(peer_id, kills)`, `player_health_updated(peer_id, health)`.
- `get_player_info(peer_id) -> Dictionary` / `get_all_players()` — registry
  entries `{peer_id, name, position, yaw, pitch, health, kills}`.

## PlayerSync (one node per player, under NetManager/Players/<peer_id>)
- The **local** node is logic-only (no body, layer 0) — it must never catch
  the local player's own hitscan. **Remote** nodes are visible hittable
  puppets: capsule body on layer 2 (same as bots, so `player_combat.gd`'s
  hitscan hits them), capsule mesh + name label, position/yaw interpolated
  toward relayed state (20 Hz, unreliable RPC). `apply_damage()` on a
  remote node routes to the server in a match, applies locally standalone.
- Headshots on remote players count as body shots in this slice (no head
  collider yet — Anim/Gun can add one later).

## Lead must do (not Net's files)
- **Do not spawn bots in PvP** — remote players are the opponents.
- UI stream calls `host_match` / `discover_hosts` / `join_match` and renders
  the host list; wire `remote_hit_confirmed` to the hitmarker.
- `_build_visual()` in `player_sync.gd` is a placeholder capsule — swap it
  for the Cinevva rig when the Anim stream is ready.

## Replication events (2026-12-20, params only — no bone transforms)
- **Suppression shot relay:** every local shot (hit or miss) sends
  `report_shot(origin, end, weapon, hit_peer_id)`; the server validates
  origin vs validated position + equipped-gun fire rate, recomputes
  near-miss distance per peer from validated positions (wall-occluded
  segments excluded, hit peer excluded), and relays `_rpc_remote_shot`
  to everyone else. Receivers apply suppression locally and emit
  `remote_shot` (main: tracer/muzzle/world gunshot). Host bots are
  suppressed server-side by client shots.
- **Death/ragdoll event:** on a kill (damage, bleed-out, own-grenade)
  the server broadcasts `_rpc_death_event(killer, from_pos, headshot,
  weapon, impulse)` BEFORE the health mirror. Impulse is the
  chest-velocity vector from `RagdollDeath.impulse_for`. The victim
  stashes it for their own ragdoll; remote puppets stay visible as
  non-hittable corpses (procedural death + local ragdoll with the
  event impulse, cap fallback = clip) until respawn clears them.
- **Killcam remote samples:** the 20 Hz state relay also emits
  `remote_player_sample(peer, pos, yaw, pitch, weapon, alive)` on host
  and clients; main feeds `Killcam.register_remote/ingest_remote_sample`
  and the death event notes the killer, so a LAN killer's run-up
  replays from their replicated aim path (buttons honestly unknown).
- **Grenade visual replica:** a registered throw relays
  `_rpc_grenade_replica(id, thrower, kind, origin, velocity, fuse)` to
  every other peer, which spawns a visual-only `Grenade` replica
  (layer 0, bounces off world, never registers/damages; frag expiry
  puffs + local shake/suppression only). Thrower keeps the real body.

## Disconnect behaviour
- Client leaves/drops: host removes the registry entry + frees the node,
  match continues (`peer_left`).
- Host leaves: clients get `server_disconnected`, clean up, `match_ended`
  ("Server left the match") — back to menu, no crash.

## Tests / verification
- GUT: `test/test_net.gd` (27 tests: discovery codec, host/join state
  machine, registry + disconnect cleanup, server damage/kills, PlayerSync
  damage/state paths). Full suite green after the D-03 fix: **150/150**.
- GUT: `test/test_net_replication_events.gd` — shot relay validation/
  near-miss recompute/rate cap, death-event corpse + impulse clamp,
  killcam remote replay, grenade replica spawn/no-damage.
- Two-process headless ENet smoke test: `tools/net_smoke_test.sh`
  (host + client on loopback: connect, state sync both ways, client shot
  drops host health 100 -> 66, client leaves, host keeps running).
  Discovery on loopback is logged, not gated (broadcast delivery varies
  by OS) — the live two-device LAN test is QA's job.
- Known limits: state packets never carry health (server-authoritative);
  grenade self-damage in PvP is reported to the server via
  `_rpc_report_health`; max 8 players (host + 7).
- **Sandbox note (2026-12-05): this VM blocks all UDP sends**
  (Python `sendto` -> `PermissionError`, Godot ENet `enet_socket_send`
  -> "Sending failed!"), so `tools/net_smoke_test.sh` FAILS here at the
  connect step even though host setup, peer creation and the GUT suite
  all pass. Do not re-run it in this sandbox expecting a pass — it needs
  a real machine / device LAN. The two-instance test is QA's job.
