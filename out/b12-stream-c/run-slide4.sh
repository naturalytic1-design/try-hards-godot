#!/bin/bash
# Stream C Phase 2 — recorded slide run 4 (current match, 0:44 left at d15).
# FINDING from the scroll probes (d13/d14): a scroll's touch-down lands
# near the requested (x,y) when the player is alive — (700,600) put the
# base at ~(660,570), while (360,600) left it at the top-left clamped
# extreme (death mid-gesture in that probe). The (700,600) touch-down is
# in the left half, and the straight-up drag gives a near-pure-forward
# stick (minimal strafe) instead of the up-left stick that pinned runs
# 1-3 against the west wall. Spawn here is open: wooden crate ~12 m
# dead ahead, open ground beyond; at 7.0 m/s tac the player covers
# ~5.6 m by +0.8 s (tap 1, speed already 7.0) and ~11 m by +1.6 s
# (tap 2 hedge, still before the crate). SLIDE true centre (1028,119).
set -x
cd ~/workspace/try-hards-godot
ID=android_usea_01m98ak4h5fvdagj1wqfem2jwp
OUT=out/b12-stream-c
npx -y lim android record start --id $ID --daemon > $OUT/rec4-start.log 2>&1
setsid nohup npx -y lim android scroll --id $ID up --x 700 --y 600 --amount 500 --daemon > $OUT/rec4-scroll.log 2>&1 < /dev/null &
sleep 0.8
setsid nohup npx -y lim android tap --id $ID 1028 119 --daemon > $OUT/rec4-tap1.log 2>&1 < /dev/null &
sleep 0.8
setsid nohup npx -y lim android tap --id $ID 1028 119 --daemon > $OUT/rec4-tap2.log 2>&1 < /dev/null &
sleep 13
npx -y lim android record stop --id $ID -o ~/workspace/try-hards-godot/out/b12-stream-c/d16-slide-run4.mp4 --daemon > $OUT/rec4-stop.log 2>&1
ls -la out/b12-stream-c/d16-slide-run4.mp4
