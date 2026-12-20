## TelemetryLog — Phase 9 (Patrick 2026-12-20): local-only
## telemetry + crash log. A rotating file in user:// recording
## session start/end, periodic FPS, match/net events and errors,
## so a bad session on Patrick's phone can be read afterwards in
## Settings -> LOG (view tail / clear). NO network upload, ever:
## the file never leaves the device unless Patrick sends it.
##
## Crash detection: session start writes a "running" flag file and
## clean shutdown removes it. If the flag is still there at the
## next start, the previous session ended without a clean shutdown
## (crash / kill / battery) and that is logged as the first event
## of the new session. Godot cannot catch a native crash itself —
## this is the honest version: the log up to the crash survives
## (every line is flushed on write) and the next launch says so.
##
## Rotation: at MAX_BYTES the current log becomes telemetry.log.1
## (replacing the older backup) and a fresh log starts, so the
## pair is bounded at ~2x MAX_BYTES on a low-storage phone.
class_name TelemetryLog
extends RefCounted

const LOG_PATH := "user://telemetry.log"
const BACKUP_PATH := "user://telemetry.log.1"
const FLAG_PATH := "user://telemetry_running.flag"
const MAX_BYTES := 256 * 1024
const FPS_SAMPLE_SECS := 5.0

static var _session_id := ""
static var _session_started_msec := 0
static var _fps_accum := 0.0
static var _fps_frames := 0
static var _fps_worst_ms := 0.0
static var _fps_timer := 0.0
## Test seam: redirect the log to a scratch path (tests must never
## touch the real user log). Empty = LOG_PATH.
static var path_override := ""

static func log_path() -> String:
	return path_override if not path_override.is_empty() else LOG_PATH

static func backup_path() -> String:
	return log_path() + ".1" if not path_override.is_empty() \
		else BACKUP_PATH

static func flag_path() -> String:
	return log_path() + ".running" if not path_override.is_empty() \
		else FLAG_PATH

## Start a session: flag the run, note a previous unclean exit,
## log device/session facts. Safe to call once from main _ready.
static func start_session() -> void:
	if not _session_id.is_empty():
		return
	_session_started_msec = Time.get_ticks_msec()
	_session_id = "%d-%d" % [_session_started_msec,
		randi() % 100000]
	var previous_crash := FileAccess.file_exists(flag_path())
	var flag := FileAccess.open(flag_path(), FileAccess.WRITE)
	if flag != null:
		flag.store_string(_session_id)
		flag.close()
	if previous_crash:
		log_event("CRASH", "previous session ended without clean " \
			+ "shutdown (crash/kill/battery) - log before this " \
			+ "line is its tail")
	log_event("SESSION", "start id=%s godot=%s os=%s model=%s" % [
		_session_id, Engine.get_version_info()["string"],
		OS.get_name(), OS.get_model_name()])

## Clean shutdown: log session length, remove the running flag so
## the next start does not report a phantom crash.
static func end_session(reason: String = "quit") -> void:
	if _session_id.is_empty():
		return
	var secs := float(Time.get_ticks_msec() \
		- _session_started_msec) / 1000.0
	log_event("SESSION", "end reason=%s length=%.1fs" % [reason, secs])
	_session_id = ""
	if FileAccess.file_exists(flag_path()):
		DirAccess.remove_absolute(flag_path())

static func session_active() -> bool:
	return not _session_id.is_empty()

## One log line: [datetime] [session] KIND message. Flushed on
## write so a crash loses at most the line being written.
static func log_event(kind: String, message: String) -> void:
	# Session-scoped: events outside a session (unit tests hosting
	# matches, tools) must not pollute the player's log.
	if _session_id.is_empty() and kind != "CRASH" and kind != "SESSION":
		return
	_rotate_if_needed()
	var file := FileAccess.open(log_path(), FileAccess.READ_WRITE)
	if file == null:
		file = FileAccess.open(log_path(), FileAccess.WRITE)
	if file == null:
		return # storage unavailable: telemetry must never crash the game
	file.seek_end()
	file.store_line("[%s] [%s] %s %s" % [
		Time.get_datetime_string_from_system(),
		_session_id if not _session_id.is_empty() else "no-session",
		kind, message.replace("\n", " ")])
	file.flush()
	file.close()

static func log_error(message: String) -> void:
	log_event("ERROR", message)

## Feed every frame's delta (main _process): logs one FPS line per
## FPS_SAMPLE_SECS with average fps + worst frame in the window.
static func feed_frame(delta: float) -> void:
	if _session_id.is_empty() or delta <= 0.0:
		return
	_fps_accum += delta
	_fps_frames += 1
	_fps_worst_ms = maxf(_fps_worst_ms, delta * 1000.0)
	_fps_timer += delta
	if _fps_timer >= FPS_SAMPLE_SECS:
		var avg_fps := float(_fps_frames) / maxf(_fps_accum, 0.001)
		log_event("FPS", "avg=%.1f worst_frame=%.1fms frames=%d" % [
			avg_fps, _fps_worst_ms, _fps_frames])
		_fps_accum = 0.0
		_fps_frames = 0
		_fps_worst_ms = 0.0
		_fps_timer = 0.0

## Last <max_lines> lines of the log (Settings -> LOG view).
static func read_tail(max_lines: int = 40) -> String:
	if not FileAccess.file_exists(log_path()):
		return "(no log yet)"
	var text := FileAccess.get_file_as_string(log_path())
	var lines := text.split("\n")
	var kept: Array[String] = []
	for line in lines:
		if not line.is_empty():
			kept.append(line)
	if kept.size() > max_lines:
		kept = kept.slice(kept.size() - max_lines)
	return "\n".join(kept)

static func size_bytes() -> int:
	var total := 0
	for path in [log_path(), backup_path()]:
		if FileAccess.file_exists(path):
			var file := FileAccess.open(path, FileAccess.READ)
			if file != null:
				total += file.get_length()
				file.close()
	return total

## Clear current + backup log (Settings -> LOG). The running flag
## and session stay: clearing the log is not ending the session.
static func clear() -> void:
	for path in [log_path(), backup_path()]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)
	log_event("SESSION", "log cleared by player")

static func _rotate_if_needed() -> void:
	if not FileAccess.file_exists(log_path()):
		return
	var file := FileAccess.open(log_path(), FileAccess.READ)
	if file == null:
		return
	var length := file.get_length()
	file.close()
	if length < MAX_BYTES:
		return
	if FileAccess.file_exists(backup_path()):
		DirAccess.remove_absolute(backup_path())
	DirAccess.rename_absolute(log_path(), backup_path())
