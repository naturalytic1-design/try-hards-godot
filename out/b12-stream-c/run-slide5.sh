#!/bin/bash
# Stream C Phase 2 — recorded slide run 5.
# LESSON from run 4 (d16): the lim scroll's stick hold is SHORT — the
# knob was deflected up-left at max for only ~0.2 s (video t=4.0-4.1,
# back at rest by t=4.2), so taps at +0.8/+1.6 s landed after the
# finger lifted (speed 0, no slide). The scroll touch-down is ~1 s
# after its launch and a tap lands ~1 s after its launch (warm daemon),
# so a tap launched ~0.15 s after the scroll lands ~0.15 s after the
# touch-down — INSIDE the hold, when speed is already >5.0 (tac accel
# is near-instant) and wish_mag is 1.0. Four iterations with staggered
# offsets (0.10/0.20/0.30/0.15 s) cover launch-delay variance; any one
# tap landing inside a hold at speed >5.0 gives the slide. Scroll from
# (700,600) (straight-up drag, minimal strafe, per the d14 probe).
# PLAY AGAIN first: fresh match, south spawn, health 100.
# SLIDE true centre (1028,119).
set -x
cd ~/workspace/try-hards-godot
ID=android_usea_01m98ak4h5fvdagj1wqfem2jwp
OUT=out/b12-stream-c
npx -y lim android tap --id $ID 808 466 --daemon > $OUT/rec5-again.log 2>&1
sleep 4
npx -y lim android record start --id $ID --daemon > $OUT/rec5-start.log 2>&1
setsid nohup npx -y lim android scroll --id $ID up --x 700 --y 600 --amount 500 --daemon > $OUT/rec5-scroll1.log 2>&1 < /dev/null &
sleep 0.10
setsid nohup npx -y lim android tap --id $ID 1028 119 --daemon > $OUT/rec5-tap1.log 2>&1 < /dev/null &
sleep 1.5
setsid nohup npx -y lim android scroll --id $ID up --x 700 --y 600 --amount 500 --daemon > $OUT/rec5-scroll2.log 2>&1 < /dev/null &
sleep 0.20
setsid nohup npx -y lim android tap --id $ID 1028 119 --daemon > $OUT/rec5-tap2.log 2>&1 < /dev/null &
sleep 1.5
setsid nohup npx -y lim android scroll --id $ID up --x 700 --y 600 --amount 500 --daemon > $OUT/rec5-scroll3.log 2>&1 < /dev/null &
sleep 0.30
setsid nohup npx -y lim android tap --id $ID 1028 119 --daemon > $OUT/rec5-tap3.log 2>&1 < /dev/null &
sleep 1.5
setsid nohup npx -y lim android scroll --id $ID up --x 700 --y 600 --amount 500 --daemon > $OUT/rec5-scroll4.log 2>&1 < /dev/null &
sleep 0.15
setsid nohup npx -y lim android tap --id $ID 1028 119 --daemon > $OUT/rec5-tap4.log 2>&1 < /dev/null &
sleep 10
npx -y lim android record stop --id $ID -o ~/workspace/try-hards-godot/out/b12-stream-c/d17-slide-run5.mp4 --daemon > $OUT/rec5-stop.log 2>&1
ls -la out/b12-stream-c/d17-slide-run5.mp4
