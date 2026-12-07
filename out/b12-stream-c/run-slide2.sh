#!/bin/bash
# Stream C Phase 2 — recorded slide run 2 (PLAY AGAIN = south spawn,
# deterministic heading: ramp ~15 m ahead centre, open ground right).
# Calibration from run 1: warm lim calls land ~1 s after launch, and
# the +3 s tap delay landed ~3 s after the scroll's touch-down — i.e.
# the two commands have near-equal startup, so the launch delay IS
# the landing delay. The amount-500 swipe holds the stick ~3 s (run 1
# drained the full 3 s tac pool while pinned). Tap at +1.5 s lands
# ~1.5 s into the run: speed is past 5.0 by then, the player is ~10 m
# out (still clear of the ramp), and ~1.5 s of hold remains.
# Scroll UP from (360,600): 72 px right of the stick centre, so the
# run angles ~9 deg right into the open ground, away from the ramp.
# SLIDE true centre (1028,119) per Phase 1 pixel-bbox measurement.
set -x
cd ~/workspace/try-hards-godot
ID=android_usea_01m98ak4h5fvdagj1wqfem2jwp
OUT=out/b12-stream-c
npx -y lim android record start --id $ID --daemon > $OUT/rec2-start.log 2>&1
setsid nohup npx -y lim android scroll --id $ID up --x 360 --y 600 --amount 500 --daemon > $OUT/rec2-scroll.log 2>&1 < /dev/null &
sleep 1.5
setsid nohup npx -y lim android tap --id $ID 1028 119 --daemon > $OUT/rec2-tap.log 2>&1 < /dev/null &
sleep 14
npx -y lim android record stop --id $ID -o ~/workspace/try-hards-godot/out/b12-stream-c/d10-slide-run2.mp4 --daemon > $OUT/rec2-stop.log 2>&1
ls -la out/b12-stream-c/d10-slide-run2.mp4
