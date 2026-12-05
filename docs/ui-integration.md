# UI stream — integration note (rebuild, `100x/pvp-rebuild`)

Lead wiring needed in `main.gd` (UI does not touch `main.gd` itself):

```gdscript
_menu.set_net(net_node) # once the Net stream's node exists; null is fine
```

## What UI exposes

| Screen | Class / file | Public API |
|---|---|---|
| Home | `MenuController` (`scripts/menu_controller.gd`) | `on_play_pressed()` (solo, bots), `set_net(n)`, `local_player_name` ("YOU"), `_lobby_ui`, `_join_ui`, `match_end_ui` |
| Join | `JoinUI` (`scripts/join_ui.gd`) | `show_join()`, `set_hosts(hosts)`, `hide_join()`, `is_searching()`, signals `host_selected(host)`, `back_requested`, `refresh_requested` |
| Lobby | `LobbyUI` (`scripts/lobby_ui.gd`) | `show_lobby(players, is_host, title)`, `set_players(players)`, `hide_lobby()`, signals `start_requested`, `leave_requested` |
| Settings | `SettingsPanel` (`scripts/settings_panel.gd`) | `setup(settings, on_changed)` — unchanged; now also has a VOLUME slider |
| HUD | `TouchUI` (`scripts/touch_ui.gd`) | `kill_feed_add(killer, victim, headshot := false)`, score label now reads `KILLS n • DEATHS n` |
| Match end | `MatchEndUI` (`scripts/match_end_ui.gd`) | `show_match_end(winner_name, rows, is_best := false, local_stats := "")`, `hide_match_end()`, signals `play_again_requested`, `home_requested` |
| Kill feed | `KillFeed` (`scripts/kill_feed.gd`) | `add_kill(killer, victim, headshot := false)`, `entry_count()`, `entry_texts()`, `clear_feed()` |

## What UI needs from Net

Node with these methods (all optional — MenuController checks
`has_method` and degrades gracefully when Net has not landed):

- `start_host()` — create a LAN match.
- `start_discovery()` / `stop_discovery()` — browse LAN hosts.
- `join_host(host: Dictionary)` — join the tapped host.
- `start_match()` — the host starts the match.
- `leave_match()` — leave the lobby.

And these signals:

- `hosts_updated(hosts: Array)` — each host:
  `{"id": String, "name": String, "player_count": int, "max_players": int}`.
- `players_updated(players: Array)` — each player:
  `{"name": String, "is_host": bool}`.
- `host_started(match_info: Dictionary)` — our HOST MATCH is live.
- `joined_match(match_info: Dictionary)` — we joined a host's match.
- `match_started()` — the host started the match; UI hides the lobby
  and flips to PLAYING (solo bot spawn, as today).

Without Net: HOST opens a solo lobby (START MATCH runs the solo
match); JOIN shows SEARCHING for 3 s, then NO MATCHES FOUND.

## What UI needs from Play

- Kill feed: call `TouchUI.kill_feed_add(killer, victim, headshot)`
  for every kill (gun, knife, grenade). Until then, combat feeds it:
  a confirmed kill is `YOU > BOT`, a death is `BOT > YOU`. Dummy hits
  never reach the feed (`killed` is false for them).
- Match end: `MenuController._end_match()` builds the solo table
  (`[{"name": "YOU", "kills": n, "deaths": n}]`, winner `YOU` if any
  kill else `NOBODY`). In PvP, Play should supply the real rows to
  `MatchEndUI.show_match_end(winner_name, rows, is_best)` — rows are
  `{"name": String, "kills": int, "deaths": int}`, sorted by kills.
- Score: the HUD reads `combat.kills` / `combat.deaths` directly;
  no new Play API is needed for the score display.

## Settings persistence

`TryHardsSettings` (`scripts/settings.gd`) now also stores `volume`
(0.0–1.0, `audio/volume` in `user://settings.cfg`) and applies it to
the Master bus on load (`apply_volume()`) and on every slider edit.
No `main.gd` change is needed for volume. No sound is played anywhere
yet — the slider is live for when the Gun/Play streams add audio.

## Layout rule (all UI screens)

Every screen lays out from the live viewport size
(`scale = viewport height / 1080`, centre-relative reference space)
and rebuilds on `size_changed` — the BUILD 4/5 lesson. Buttons are
≥ 100 ref px tall (thumb-friendly on a 720p phone).
