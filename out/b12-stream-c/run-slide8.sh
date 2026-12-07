#!/bin/bash
# Stream C Phase 2 — recorded slide run 8 (FINAL attempt).
# Run 7 proved amount 2000 lengthens the hold to ~0.5 s and tac engages
# (two gun raises), but taps launched +0.4/+0.8 s AFTER the scroll land
# just after the hold ends. The one timing not yet tried: launch the
# SLIDE tap BEFORE the scroll, so the tap is already in flight and lands
# 0-0.3 s after the touch-down, inside the hold. Four iterations cover
# the relative-latency variance: tap 0.3 s before scroll, tap 0.1 s
# before, simultaneous, scroll 0.2 s before tap. Amount 2000 holds.
# PLAY AGAIN first. SLIDE true centre (1028,119).
set -x
ID=android_usea_01m98ak4h5fvdagj1wqfem2jwp
OUT=out/b12-stream-c
npx -y lim android tap --id $ID 808 466 --daemon > $OUT/rec8-again.log 2>&1
sleep 4
npx -y lim android record start --id $ID --daemon > $OUT/rec8-start.log 2>&1
setsid nohup npx -y lim android tap --id $ID 1028 119 --daemon > $OUT/rec8-tap1.log 2>&1 < /dev/null &
sleep 0.3
setsid nohup npx -y lim android scroll --id $ID up --x 700 --y 600 --amount 2000 --daemon > $OUT/rec8-scroll1.log 2>&1 < /dev/null &
sleep 2
setsid nohup npx -y lim android tap --id $ID 1028 119 --daemon > $OUT/rec8-tap2.log 2>&1 < /dev/null &
sleep 0.1
setsid nohup npx -y lim android scroll --id $ID up --x 700 --y 600 --amount 2000 --daemon > $OUT/rec8-scroll2.log 2>&1 < /dev/null &
sleep 2
setsid nohup npx -y lim android tap --id $ID 1028 119 --daemon > $OUT/rec8-tap3.log 2>&1 < /dev/null &
setsid nohup npx -y lim android scroll --id $ID up --x 700 --y 600 --amount 2000 --daemon > $OUT/rec8-scroll3.log 2>&1 < /dev/null &
sleep 2
setsid nohup npx -y lim android scroll --id $ID up --x 700 --y 600 --amount 2000 --daemon > $OUT/rec8-scroll4.log 2>&1 < /dev/null &
sleep 0.2
setsid nohup npx -y lim android tap --id $ID 1028 119 --daemon > $OUT/rec8-tap4.log 2>&1 < /dev/null &
sleep 6
npx -y lim android record stop --id $ID -o ~/workspace/try-hards-godot/out/b12-stream-c/d22-slide-run8.mp4 --daemon > $OUT/rec8-stop.log 2>&1
ls -la out/b12-stream-c/d22-slide-run8.mp4
