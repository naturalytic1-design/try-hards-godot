#!/bin/bash
# Stream C Phase 2 — recorded slide run 3 (PLAY AGAIN = south spawn).
# Calibration from runs 1-2: record-start costs ~7 s wall, warm lim
# calls land ~1 s after launch, the amount-500 swipe holds the stick
# only ~2-3 s, and the tap launched +1.5/+3 s landed at/after the
# finger lifted (run 2: player moved t~7-9, tap landed ~t=9.5).
# Fix: TWO SLIDE taps — at +0.5 s (lands ~0.5 s into the run, speed
# already past 5.0: tac accel is near-instant, run 1 covered ~5 m in
# 0.7 s) and at +2.0 s as a hedge (if tap 1 was early, tap 2 catches
# the player still running; if tap 1 slid, tap 2 lands inside the
# 0.4 s cooldown / just after the 1.2 s slide and is a no-op or a
# second slide — harmless either way).
# Scroll UP from (360,600): the follow-thumb stick recentres on the
# touch, so this is a pure-forward run from the south spawn (NW
# facing, ramp ~15 m ahead — the slide starts well before it).
# SLIDE true centre (1028,119) per Phase 1 pixel-bbox measurement.
set -x
cd ~/workspace/try-hards-godot
ID=android_usea_01m98ak4h5fvdagj1wqfem2jwp
OUT=out/b12-stream-c
npx -y lim android record start --id $ID --daemon > $OUT/rec3-start.log 2>&1
setsid nohup npx -y lim android scroll --id $ID up --x 360 --y 600 --amount 500 --daemon > $OUT/rec3-scroll.log 2>&1 < /dev/null &
sleep 0.5
setsid nohup npx -y lim android tap --id $ID 1028 119 --daemon > $OUT/rec3-tap1.log 2>&1 < /dev/null &
sleep 1.5
setsid nohup npx -y lim android tap --id $ID 1028 119 --daemon > $OUT/rec3-tap2.log 2>&1 < /dev/null &
sleep 13
npx -y lim android record stop --id $ID -o ~/workspace/try-hards-godot/out/b12-stream-c/d11-slide-run3.mp4 --daemon > $OUT/rec3-stop.log 2>&1
ls -la out/b12-stream-c/d11-slide-run3.mp4
