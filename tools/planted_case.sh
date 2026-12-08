#!/bin/bash
# Planted-case check (Ask: verification bar).
# A build with a deliberately broken rig import (a missing animation file)
# must FAIL the import check with a NAMED error, and the same build with
# the file present must PASS.
# The import check is tools/check_rig_import.gd (loads every source GLB +
# the extra library and resolves every driver clip). The headless editor
# import is NOT used: it is silent when a source GLB is missing (reuses
# the cached .scn, logs nothing naming the file — proven 2026-12-03).
# Usage: bash tools/planted_case.sh
set -u
cd "$(dirname "$0")/.."
GODOT=~/workspace/tools/godot/Godot_v4.7.2-stable_linux.x86_64
FILE="assets/characters/character-transitions.glb"
BACKUP="/tmp/planted-case-transitions.glb"
LOG="/tmp/planted-check.log"
FAIL=0

run_check() {
  "$GODOT" --headless --path . -s tools/check_rig_import.gd > "$LOG" 2>&1
  return $?
}

echo "== BROKEN: $FILE missing =="
[ -f "$FILE" ] || { echo "FAIL: $FILE is not present to begin with"; exit 1; }
mv "$FILE" "$BACKUP"
run_check
RC=$?
if [ "$RC" != "0" ] && grep -qi "character-transitions" "$LOG"; then
  grep -i "character-transitions" "$LOG" | head -3
  echo "BROKEN CASE: check failed (exit $RC) with a named error (expected)"
else
  echo "BROKEN CASE: FAIL — check exit=$RC, named error present: $(grep -qi 'character-transitions' "$LOG" && echo yes || echo no)"
  cat "$LOG" | head -10
  FAIL=1
fi

echo "== FIXED: $FILE restored =="
mv "$BACKUP" "$FILE"
run_check
RC=$?
if [ "$RC" = "0" ]; then
  grep -E "ImportCheck. PASS" "$LOG" | head -2
  echo "FIXED CASE: check passed (expected)"
else
  echo "FIXED CASE: FAIL — check exit=$RC with the file restored"
  cat "$LOG" | head -10
  FAIL=1
fi

echo "== git status (assets only) =="
git status --short -- assets/ || true

if [ "$FAIL" = "0" ]; then echo "PLANTED CASE: PASS"; else echo "PLANTED CASE: FAIL"; exit 1; fi
