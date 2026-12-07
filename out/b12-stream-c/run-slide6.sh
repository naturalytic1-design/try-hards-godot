#!/bin/bash
# Stream C Phase 2 — recorded slide run 6 (LAST slide attempt).
# LESSON from run 5 (d17): tac sprint CONFIRMED on-device (f150: gun
# raised toward crosshair, stamina bar draining, knob deflected), but
# no slide — the scroll hold is only ~0.2 s and a tap launched 0.1-0.3 s
# AFTER the scroll lands just after the hold ends (finger lifted,
# speed decayed). FIX: launch the scroll and the SLIDE tap
# SIMULTANEOUSLY — both lim calls take ~1-3 s to execute, so the tap
# lands within ~0-0.5 s of the touch-down, i.e. inside the hold, when
# speed is already >5.0 (tac accel near-instant) and wish_mag is 1.0.
# Six iterations, 2.0 s apart (a 1.2 s slide fits between iterations);
# a tap landing before the touch-down is a harmless no-op, a tap
# landing inside the hold slides. Scroll from (700,600) (straight-up
# drag, minimal strafe). PLAY AGAIN first: fresh match, south spawn.
# SLIDE true centre (1028,119).
set -x
cd ~/workspace/try-hards-godot
ID=android_usea_01m98ak4h5fvdagj1wqfem2jwp
OUT=out/b12-stream-c
npx -y lim android tap --id $ID 808 466 --daemon > $OUT/rec6-again.log 2>&1
sleep 4
npx -y lim android record start --id $ID --daemon > $OUT/rec6-start.log 2>&1
for i in 1 2 3 4 5 6; do
  setsid nohup npx -y lim android scroll --id $ID up --x 700 --y 600 --amount 500 --daemon > $OUT/rec6-scroll$i.log 2>&1 < /dev/null &
  setsid nohup npx -y lim android tap --id $ID 1028 119 --daemon > $OUT/rec6-tap$i.log 2>&1 < /dev/null &
  sleep 2
done
sleep 4
npx -y lim android record stop --id $ID -o ~/workspace/try-hards-godot/out/b12-stream-c/d18-slide-run6.mp4 --daemon > $OUT/rec6-stop.log 2>&1
ls -la out/b12-stream-c/d18-slide-run6.mp4
