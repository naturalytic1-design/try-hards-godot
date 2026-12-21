# UI integration

Lead wiring in `main.gd` (UI does not touch `main.gd` itself):

```gdscript
_menu.set_net(_net_adapter) # TryHardsNetAdapter over the Net node
```

## What UI exposes

| Screen | Class / file | Public API |
|---|---|---|
| Home/lobby | `MenuController` (`scripts/menu_controller.gd`) | `on_play_pressed()` (solo, bots), `set_net(n)`, `local_player_name` ("YOU"), `_lobby_ui`, `_join_ui`, `match_end_ui`, `show_pvp_match_end(winner, rows)` |
| Join | `JoinUI` (`scripts/join_ui.gd`) | `show_join()`, `set_hosts(hosts)`, `hide_join()`, `is_searching()`, signals `host_selected(host)`, `back_requested`, `refresh_requested`, `join_ip_requested(address)` |
| Lobby | `LobbyUI` (`scripts/lobby_ui.gd`) | `show_lobby(players, is_host, title)`, `set_players(players)`, `hide_lobby()`, signals `start_requested`, `leave_requested` |
| Settings | `SettingsPanel` (`scripts/settings_panel.gd`) | `setup(settings, on_changed)`; VOLUME slider; GFX page states SUN SHADOWS: BAKED |
| HUD | `TouchUI` (`scripts/touch_ui.gd`) | `kill_feed_add(killer, victim, headshot := false)`, score label `KILLS n • DEATHS n` |
| Match end | `MatchEndUI` (`scripts/match_end_ui.gd`) | `show_match_end(winner_name, rows, is_best := false, local_stats := "")`, `hide_match_end()`, signals `play_again_requested`, `home_requested` |
| Kill feed | `KillFeed` (`scripts/kill_feed.gd`) | `add_kill(killer, victim, headshot := false)`, `entry_count()`, `entry_texts()`, `clear_feed()` |

## Net contract (`scripts/net_adapter.gd`)

`TryHardsNetAdapter` adapts the Net node to the UI contract;
MenuController checks `has_method` and degrades gracefully:

- `start_host()` — create a LAN match.
- `start_discovery()` / `stop_discovery()` — browse LAN hosts.
- `join_host(host: Dictionary)` / `join_ip(address: String)` — join.
- `start_match()` — the host starts the match.
- `leave_match()` — leave the lobby.

Signals: `hosts_updated(hosts)` (host =
`{"id", "name", "player_count", "max_players"}`),
`players_updated(players)` (player = `{"name", "is_host"}`),
`host_started(match_info)`, `joined_match(match_info)`,
`match_started()` (UI hides the lobby and flips to PLAYING),
`join_failed(reason)`. Solo flow: HOST opens a solo lobby (START
MATCH runs the solo match); JOIN searches, then reports no matches.

## Play contract

- Kill feed: `main.gd` calls
  `TouchUI.kill_feed_add(killer, victim, headshot)` for every kill;
  combat also feeds confirmed kills/deaths (`YOU > BOT` /
  `BOT > YOU`).
- Match end: solo table from `MenuController._end_match()`; PvP
  rows (`{"name", "kills", "deaths"}`, sorted by kills) go to
  `MatchEndUI.show_match_end(winner_name, rows, is_best)` via
  `show_pvp_match_end`.
- Score: the HUD reads `combat.kills` / `combat.deaths` directly.

## Settings persistence

`TryHardsSettings` (`scripts/settings.gd`) stores `volume`
(0.0–1.0, `audio/volume` in `user://settings.cfg`) and applies it
to the Master bus on load (`apply_volume()`) and on every slider
edit; per-gun audio runs through `scripts/audio_manager.gd`.

## Layout rule (all UI screens)

Every screen lays out from the live viewport size
(`scale = viewport height / 1080`, centre-relative reference space)
and rebuilds on `size_changed`. Buttons are ≥ 100 ref px tall
(thumb-friendly on a 720p phone).
