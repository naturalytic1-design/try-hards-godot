#!/bin/bash
# Fill round 3, lens 3 — run the five new must-not-break cases (C1-C5).
# Writes .100x/must-not-break/round-3.txt; exits 0 only when all five pass.
# Case definitions: .100x/must-not-break/round-3-cases.md
# Evidence (logs + screenshots): .100x/loops/round-3/
# C4's menu BEST line is verified by eye after the run (the runner
# prints the expected text); the human appends the verdict to round-3.txt.
cd /home/hatch/workspace/try-hards-godot || exit 1
GODOT=~/workspace/tools/godot/Godot_v4.7.2-stable_linux.x86_64
R=.100x/loops/round-3
OUT=.100x/must-not-break/round-3.txt
PROGRESS="$HOME/.local/share/godot/app_userdata/Try Hards/progress.cfg"
: > "$OUT"
note() { echo "$@" | tee -a "$OUT"; }
fail=0

note "# Fill round 3 — must-not-break cases C1-C5 (run $(date -u +%Y-%m-%dT%H:%M:%SZ))"
note "# HEAD: $(git rev-parse --short HEAD)"

# --- snapshot progress.cfg (C4 restores it at the end) ---
if [ -f "$PROGRESS" ]; then
  cp "$PROGRESS" "$R/progress-before.cfg"
  note "progress baseline: $(grep -E 'best_kills|matches_played' "$PROGRESS" | tr '\n' ' ')"
else
  note "progress baseline: no file (fresh)"
fi

# --- C5: GUT suite (the PLAY/PAUSE/QUIT/PLAY cycle test lives here) ---
note "=== C5: GUT suite ==="
"$GODOT" --headless -d -s addons/gut/gut_cmdln.gd -gdir=res://test \
  -gjunit_xml_file=res://test/junit.xml -gexit > "$R/gut.log" 2>&1
gut_rc=$?
python3 - "$R/gut.log" test/junit.xml <<'EOF' | tee -a "$OUT"
import re, sys, xml.etree.ElementTree as ET
log = open(sys.argv[1], errors="replace").read()
fails = len(re.findall(r"\[Failed\]", log))
ran_c5 = "test_play_pause_quit_play_cycles_cleanly" in log
try:
    root = ET.parse(sys.argv[2]).getroot()
    tests = int(root.get("tests", "0")); failures = int(root.get("failures", "0")) + int(root.get("errors", "0"))
    print("GUT junit: tests=%d failures=%d" % (tests, failures))
except Exception as e:
    print("GUT junit: unparsable (%s)" % e)
print("C5 cycle test ran: %s; [Failed] lines in log: %d" % (ran_c5, fails))
EOF
if [ "$gut_rc" -eq 0 ] && grep -q "test_play_pause_quit_play_cycles_cleanly" "$R/gut.log" \
   && ! grep -q "\[Failed\]" "$R/gut.log"; then
  note "C5: PASS (GUT exit 0, cycle test ran, no [Failed] lines)"
else
  note "C5: FAIL (GUT exit $gut_rc)"; fail=1
fi

# --- C1: cold-start menu reliability, 5 launches ---
note "=== C1: cold-start menu (5 launches) ==="
for i in 1 2 3 4 5; do
  timeout 300 xvfb-run -a --server-args="-screen 0 1920x1080x24" \
    "$GODOT" --path . --resolution 1920x1080 -- --shot --shot-at 6 --quit-secs 8 \
    > "$R/c1-$i.log" 2>&1
  if [ -f out/screenshot.png ]; then cp out/screenshot.png "$R/c1-menu-$i.png"; else note "C1 launch $i: FAIL (no screenshot)"; fail=1; continue; fi
  python3 tools/check_round3_brightness.py "$R/c1-menu-$i.png" 40 | tee -a "$OUT"
  [ "${PIPESTATUS[0]}" -eq 0 ] || { note "C1 launch $i: FAIL (brightness)"; fail=1; }
  if grep -q "SCRIPT ERROR" "$R/c1-$i.log"; then note "C1 launch $i: FAIL (SCRIPT ERROR)"; fail=1; fi
done
note "C1: menu shots are $R/c1-menu-{1..5}.png (title visible by eye)"

# --- C2/C3/C4: one 30 s match (demo aims + fires, results shot at 31 s) ---
note "=== C2/C3/C4: 30 s match ==="
timeout 300 xvfb-run -a --server-args="-screen 0 1920x1080x24" \
  "$GODOT" --path . --resolution 1920x1080 -- --demo --match-secs 30 --tick \
  --shot --shot-at 34 --quit-secs 36 > "$R/c234-match.log" 2>&1
if [ -f out/screenshot.png ]; then cp out/screenshot.png "$R/c4-results.png"; else note "C4: FAIL (no results screenshot)"; fail=1; fi
python3 tools/check_round3_matchlog.py "$R/c234-match.log" | tee -a "$OUT"
[ "${PIPESTATUS[0]}" -eq 0 ] || { note "C2/C3: FAIL (see parser output)"; fail=1; }

# --- C4: progress file vs the results shot, then a menu relaunch ---
note "=== C4: progress across a restart ==="
final_kills=$(grep -h "^TICK" "$R/c234-match.log" | tail -1 | sed -E 's/.*kills=([0-9]+).*/\1/')
best=$(grep '^best_kills=' "$PROGRESS" 2>/dev/null | cut -d= -f2)
matches=$(grep '^matches_played=' "$PROGRESS" 2>/dev/null | cut -d= -f2)
note "final kills (last TICK): $final_kills; progress.cfg now: best_kills=$best matches_played=$matches"
if [ "$matches" = "1" ] && [ "$best" = "$final_kills" ] && [ -n "$final_kills" ] && [ "$final_kills" -gt 0 ]; then
  note "C4 file: PASS (best == results kills, 1 match recorded)"
else
  note "C4 file: FAIL"; fail=1
fi
timeout 300 xvfb-run -a --server-args="-screen 0 1920x1080x24" \
  "$GODOT" --path . --resolution 1920x1080 -- --shot --shot-at 6 --quit-secs 8 \
  > "$R/c4-menu.log" 2>&1
if [ -f out/screenshot.png ]; then cp out/screenshot.png "$R/c4-menu.png"; else note "C4 menu: FAIL (no screenshot)"; fail=1; fi
note "C4 menu shot: $R/c4-menu.png — must show 'BEST KILLS $best • 1 MATCH' (verify by eye)"
if grep -q "SCRIPT ERROR" "$R/c4-menu.log"; then note "C4 menu: FAIL (SCRIPT ERROR)"; fail=1; fi

# --- restore progress.cfg to the pre-round baseline ---
if [ -f "$R/progress-before.cfg" ]; then
  cp "$R/progress-before.cfg" "$PROGRESS"
  note "progress.cfg restored to baseline: $(grep -E 'best_kills|matches_played' "$PROGRESS" | tr '\n' ' ')"
fi

note "=== SUMMARY ==="
if [ "$fail" -eq 0 ]; then
  note "ROUND-3: ALL FIVE CASES PASS (C4 menu BEST line still to verify by eye in c4-menu.png)"
else
  note "ROUND-3: FAIL — see the case lines above"
fi
exit "$fail"
