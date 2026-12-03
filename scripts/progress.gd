## TryHardsProgress — Depth 3: score persistence.
## The best kills + matches played, saved to user://progress.cfg so they
## survive restarts. The menu shows BEST KILLS; the match-end screen
## shows this match's kills against the best. A new best is saved the
## moment the match ends.
## CUT HINT: delete this file + the results screen in menu_controller
## (_build_results/_end_match's results branch + the BEST label) and the
## progress wiring in main.gd; the match then ends exactly as before
## (back to the menu, no results).
class_name TryHardsProgress
extends RefCounted

const PATH := "user://progress.cfg"

var best_kills := 0
var matches_played := 0

static func load_progress() -> TryHardsProgress:
	var p := TryHardsProgress.new()
	var cfg := ConfigFile.new()
	if cfg.load(PATH) != OK:
		return p # first run: no history
	p.best_kills = maxi(0, int(cfg.get_value("progress", "best_kills", 0)))
	p.matches_played = maxi(0, int(cfg.get_value("progress", "matches_played", 0)))
	return p

func save() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("progress", "best_kills", best_kills)
	cfg.set_value("progress", "matches_played", matches_played)
	cfg.save(PATH)

## Returns true when this match set a new best.
func record_match(kills: int) -> bool:
	matches_played += 1
	var is_best := false
	if kills > best_kills:
		best_kills = kills
		is_best = true
	save()
	return is_best
