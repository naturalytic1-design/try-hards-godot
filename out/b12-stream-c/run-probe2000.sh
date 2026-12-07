#!/bin/bash
# Stream C Phase 2 — probe: does a larger scroll amount give a LONGER
# stick hold? Runs 4-6 (amount 500) held ~0.2 s; run 1 (amount 500,
# cold daemon) held ~3 s. If amount 2000 holds >=0.8 s, a tap at +0.4 s
# lands inside the hold and run 7 can finally slide.
set -x
ID=android_usea_01m98ak4h5fvdagj1wqfem2jwp
OUT=out/b12-stream-c
npx -y lim android screenshot --id $ID $OUT/d19-pre-probe.png --daemon > $OUT/probe-shot.log 2>&1
npx -y lim android record start --id $ID --daemon > $OUT/probe-start.log 2>&1
setsid nohup npx -y lim android scroll --id $ID up --x 700 --y 600 --amount 2000 --daemon > $OUT/probe-scroll.log 2>&1 < /dev/null &
sleep 6
npx -y lim android record stop --id $ID -o ~/workspace/try-hards-godot/out/b12-stream-c/d20-probe2000.mp4 --daemon > $OUT/probe-stop.log 2>&1
ls -la out/b12-stream-c/d20-probe2000.mp4
