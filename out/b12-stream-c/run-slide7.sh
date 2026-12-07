#!/bin/bash
# Stream C Phase 2 — recorded slide run 7 (FINAL slide attempt).
# Open question from the void probe: does scroll amount scale the hold?
# Amount 500 held ~0.2 s (runs 4-6); run 1's 3 s hold is unexplained.
# This run uses amount 2000 (if the hold scales, ~0.8 s) with taps at
# +0.4 s and +0.8 s after each scroll launch (tap lands ~0.4/0.8 s
# after the touch-down, inside a >=0.8 s hold). Two scroll+tap pairs.
# PLAY AGAIN first (the probe caught the match-end screen — fresh
# match required). Scroll from (700,600). SLIDE true centre (1028,119).
set -x
ID=android_usea_01m98ak4h5fvdagj1wqfem2jwp
OUT=out/b12-stream-c
npx -y lim android tap --id $ID 808 466 --daemon > $OUT/rec7-again.log 2>&1
sleep 4
npx -y lim android record start --id $ID --daemon > $OUT/rec7-start.log 2>&1
setsid nohup npx -y lim android scroll --id $ID up --x 700 --y 600 --amount 2000 --daemon > $OUT/rec7-scroll1.log 2>&1 < /dev/null &
sleep 0.4
setsid nohup npx -y lim android tap --id $ID 1028 119 --daemon > $OUT/rec7-tap1.log 2>&1 < /dev/null &
sleep 0.4
setsid nohup npx -y lim android tap --id $ID 1028 119 --daemon > $OUT/rec7-tap2.log 2>&1 < /dev/null &
sleep 2
setsid nohup npx -y lim android scroll --id $ID up --x 700 --y 600 --amount 2000 --daemon > $OUT/rec7-scroll2.log 2>&1 < /dev/null &
sleep 0.4
setsid nohup npx -y lim android tap --id $ID 1028 119 --daemon > $OUT/rec7-tap3.log 2>&1 < /dev/null &
sleep 0.4
setsid nohup npx -y lim android tap --id $ID 1028 119 --daemon > $OUT/rec7-tap4.log 2>&1 < /dev/null &
sleep 10
npx -y lim android record stop --id $ID -o ~/workspace/try-hards-godot/out/b12-stream-c/d21-slide-run7.mp4 --daemon > $OUT/rec7-stop.log 2>&1
ls -la out/b12-stream-c/d21-slide-run7.mp4
