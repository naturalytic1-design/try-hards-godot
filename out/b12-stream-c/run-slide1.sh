#!/bin/bash
# Stream C Phase 2 — recorded slide run 1 (fresh match, south spawn).
# Scroll UP from (360,600): inside the stick base (spans ~195..381),
# 72 px right of centre, so the stick holds forward + ~9 deg right —
# away from the grey wall tight on the left at spawn and away from the
# centre-left ramp, into the open ground on the right. Amount 500
# (finger ends y=100, still on screen) to stretch the swipe so the
# SLIDE tap (launched +3 s, lim latency 2-4 s) lands mid-swipe.
# SLIDE true centre (1028,119) per Phase 1 pixel-bbox measurement.
set -x
cd ~/workspace/try-hards-godot
ID=android_usea_01m98ak4h5fvdagj1wqfem2jwp
OUT=out/b12-stream-c
npx -y lim android record start --id $ID --daemon > $OUT/rec1-start.log 2>&1
setsid nohup npx -y lim android scroll --id $ID up --x 360 --y 600 --amount 500 --daemon > $OUT/rec1-scroll.log 2>&1 < /dev/null &
sleep 3
setsid nohup npx -y lim android tap --id $ID 1028 119 --daemon > $OUT/rec1-tap.log 2>&1 < /dev/null &
sleep 16
npx -y lim android record stop --id $ID -o ~/workspace/try-hards-godot/out/b12-stream-c/d08-slide-run1.mp4 --daemon > $OUT/rec1-stop.log 2>&1
ls -la out/b12-stream-c/d08-slide-run1.mp4
