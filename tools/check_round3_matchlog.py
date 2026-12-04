#!/usr/bin/env python3
"""Fill round 3, cases C2 + C3: parse a headless demo log's TICK/BOTS lines.

Usage: check_round3_matchlog.py <log>
C2 (bots on the ground, inside the arena): on every BOTS line with
t >= 4.0 (bots settled — the t=2 line still shows them falling from
the 0.9 m spawn height), exactly 4 bots, each with y in [0, 0.5] and
|x| <= 36.5 and |z| <= 36.5 (72 m courtyard, half-width 36).
C3 (live match invariants): every TICK has health in [0, 100], ammo
in [0, 30] (AK mag), kills monotonically non-decreasing; the log has
no SCRIPT ERROR; the last TICK is at t >= 30 (the match ran full).
Prints one PASS/FAIL line per case and exits 0 only when both pass.
"""
import re
import sys

TICK_RE = re.compile(
    r"^TICK t=([\d.]+) player=\(([^)]+)\) speed=([\d.]+) tree=(\S+) "
    r"blend=([\d.\-]+) fps=(\d+) health=([\d.\-]+) kills=(\d+) ammo=(-?\d+)"
)
BOT_RE = re.compile(r"Bot\d+\(([-\d.]+),([-\d.]+),([-\d.]+)\)")


def main() -> int:
    if len(sys.argv) < 2:
        print("usage: check_round3_matchlog.py <log>")
        return 2
    lines = open(sys.argv[1], errors="replace").read().splitlines()

    c2_ok = True
    c2_msgs: list[str] = []
    c3_ok = True
    c3_msgs: list[str] = []
    tick_count = 0
    bots_after_settle = 0
    last_kills = -1
    last_t = 0.0
    last_ammo = None
    script_errors = [ln for ln in lines if "SCRIPT ERROR" in ln]
    if script_errors:
        c3_ok = False
        c3_msgs.append("SCRIPT ERROR present (%d lines, first: %s)" % (len(script_errors), script_errors[0][:160]))

    current_t = None
    for ln in lines:
        m = TICK_RE.match(ln)
        if m:
            current_t = float(m.group(1))
            tick_count += 1
            last_t = current_t
            health = float(m.group(7))
            kills = int(m.group(8))
            ammo = int(m.group(9))
            last_ammo = ammo
            if not 0.0 <= health <= 100.0:
                c3_ok = False
                c3_msgs.append("t=%.1f health=%.0f out of [0,100]" % (current_t, health))
            if not 0 <= ammo <= 30:
                c3_ok = False
                c3_msgs.append("t=%.1f ammo=%d out of [0,30]" % (current_t, ammo))
            if last_kills >= 0 and kills < last_kills:
                c3_ok = False
                c3_msgs.append("t=%.1f kills decreased %d -> %d" % (current_t, last_kills, kills))
            last_kills = kills
            continue
        if ln.strip().startswith("BOTS:") and current_t is not None and current_t >= 4.0:
            bots = BOT_RE.findall(ln)
            bots_after_settle += 1
            if len(bots) != 4:
                c2_ok = False
                c2_msgs.append("t=%.1f only %d bots listed" % (current_t, len(bots)))
                continue
            for x, y, z in bots:
                x, y, z = float(x), float(y), float(z)
                if not 0.0 <= y <= 0.5:
                    c2_ok = False
                    c2_msgs.append("t=%.1f bot at y=%.2f (floating)" % (current_t, y))
                if abs(x) > 36.5 or abs(z) > 36.5:
                    c2_ok = False
                    c2_msgs.append("t=%.1f bot at (%.1f,%.1f,%.1f) outside the arena" % (current_t, x, y, z))

    if tick_count == 0:
        c3_ok = False
        c3_msgs.append("no TICK lines in the log")
    elif last_t < 30.0:
        c3_ok = False
        c3_msgs.append("last TICK at t=%.1f — the match did not run the full 30 s" % last_t)
    if bots_after_settle == 0:
        c2_ok = False
        c2_msgs.append("no BOTS lines with t >= 4.0 (bots never settled)")

    print("C2 bots-on-ground: %s (%d settled BOTS lines; %s)" % (
        "PASS" if c2_ok else "FAIL", bots_after_settle,
        "no violations" if c2_ok else "; ".join(c2_msgs[:3])))
    print("C3 live-invariants: %s (%d TICKs, last t=%.1f, final kills=%d, final ammo=%s; %s)" % (
        "PASS" if c3_ok else "FAIL", tick_count, last_t, last_kills, last_ammo,
        "no violations" if c3_ok else "; ".join(c3_msgs[:3])))
    return 0 if (c2_ok and c3_ok) else 1


if __name__ == "__main__":
    raise SystemExit(main())
