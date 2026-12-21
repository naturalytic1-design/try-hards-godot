# Kill Confirmed + Gun Game — design intent (BO6 wave 3, 2026-12-21)

Reference standard: BO6/CODM multiplayer mechanisms (clean-room: rules
and feel only, no copied code/art/text). Existing Try Hards patterns
govern: MatchController owns rules, main.gd wires bodies/HUD/net,
TouchUI objective bar, HardpointZone colour language (team 1 cyan,
team 2 orange-red, neutral white-cyan), RewardLayer medals/announcer,
host-authoritative LAN snapshots. NO yellow anywhere. Guns stay black.
8/10 bar: a mode is not done until lobby card, in-match HUD, world
visual, bots, scoreboard and match-end all read as one designed mode.

## Kill Confirmed (team mode, 5v5)
- First team to 60 confirms (CODM target); time-up = higher score,
  then team kills, then fewer deaths, exact tie = draw (shared
  team-mode rule).
- Every death drops a tag at the victim's last fed position (suicide/
  world deaths too — the tag is the point). Enemy pickup = CONFIRM
  (+1 team point, collector confirms+1); teammate pickup = DENY
  (no point, denies+1). Tags expire after 30 s so the yard never
  fills with stale diamonds. Pickup radius 1.6 m, height band 2 m.
- Respawn waves (like TDM/Domination): the dead return together.
- Tag visual: floating spinning diamond + floor ring + short beacon,
  cyan for your team's tags (deny), orange-red for enemy tags
  (confirm) — readable across the centre lane, cheap unshaded meshes,
  pooled (max 24), no lights/particles.
- Bots: nearest live tag is the objective (confirm or deny), else
  push mid like TDM. Re-tasked on drop/collect + 1 Hz refresh.
- HUD: `KC 12—9 • FIRST TO 60 • TAGS 3` (live tag count), score
  colour by who leads. Scoreboard/match-end rows carry confirms.
- Medals: CONFIRMED (+50) / DENIED (+25) via RewardLayer popups;
  announcer motif on confirm. XP rides the existing match-result
  path (kills/win/medals) — no new currency.

## Gun Game (FFA ladder)
- 18 rungs: the existing 17 guns in a pistol→SMG→AR→shotgun→LMG→
  marksman→sniper ladder, final rung KNIFE. Kill with your current
  rung gun = level up, instantly re-equipped with the next gun
  (full mag). Knife kill on the final rung wins the match.
- Knife (melee) kill before the final rung = humiliation: victim
  demoted one rung (floor 0), killer does NOT advance. Suicide
  also demotes one rung. Grenade kills do not advance (not a rung).
- Weapon is locked to the ladder: no swap, no ground pickup, respawn
  re-equips the current rung. Loadout/gunsmith ignored in this mode
  (that is the mode's identity in BO6/CODM too).
- Roster like FFA (Training stepper / LAN filler), flat 3 s respawn,
  spread spawns. Time-up: highest rung, then kills, then deaths.
- Bots climb the same ladder (set_gun on level change); they hunt
  like FFA. Bots have no melee, so bot knife-demotions don't happen
  (honest gap; the rule is implemented for any melee killer).
- HUD: `GUN GAME • LV 7/18 MP5 • LEADER BOT-2 LV 9`. Level-up and
  demotion announcer text + motif. Scoreboard sorted by rung.

## Lobby selector
Six modes in the same footprint: 3 columns × 2 rows, rows stay at
y=130/198 height 64, loadout card top y=240 untouched. Columns
190 wide at x=-840/-640/-440 (same outer span -935..-345), smaller
icon + font so HARDPOINT/DOMINATION/KILL CONFIRMED fit on one line.
Order: FFA / TDM / KILL CONFIRMED over HARDPOINT / DOMINATION /
GUN GAME (team modes left+centre, FFA-family at the edges reads
wrong — instead: row 1 = the three kill-score modes FFA/TDM/KC,
row 2 = objective/ladder HP/DOM/GG).

## LAN
Host authoritative exactly like Hardpoint/TDM/Domination: tags,
confirms/denies, ladder levels ride get_snapshot()/apply_snapshot();
clients render tags/HUD from snapshot and never tick collection.
Local ladder weapon on a client follows the snapshot level.
