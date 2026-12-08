#!/bin/bash
# Net smoke test — real ENet host + client in two headless processes.
# Usage: tools/net_smoke_test.sh
# Exits 0 only when every required SMOKE marker appears in the logs.
# Logs: .100x/loops/net-smoke/host.log + client.log
set -u
cd "$(dirname "$0")/.." || exit 1
GODOT=~/workspace/tools/godot/Godot_v4.7.2-stable_linux.x86_64
R=.100x/loops/net-smoke
mkdir -p "$R"
HOST_LOG="$R/host.log"
CLIENT_LOG="$R/client.log"
: > "$HOST_LOG"
: > "$CLIENT_LOG"

fail=0
check() { # check <log> <marker> <label> [required=1]
	local log="$1" marker="$2" label="$3" required="${4:-1}"
	if grep -qF "$marker" "$log"; then
		echo "PASS: $label"
	else
		if [ "$required" = "1" ]; then
			echo "FAIL: $label (missing '$marker' in $log)"
			fail=1
		else
			echo "INFO: $label (missing '$marker' — informational only)"
		fi
	fi
}

echo "=== Net smoke test (HEAD $(git rev-parse --short HEAD)) ==="
"$GODOT" --headless --path . -s tools/net_smoke_test.gd -- \
	--net-role host --net-log "$HOST_LOG" --net-quit-secs 16 \
	> "$R/host.stdout.log" 2>&1 &
HOST_PID=$!
# Wait for the host to be ready (max 15 s).
ready=0
for _ in $(seq 1 30); do
	if grep -q "host_ready" "$HOST_LOG" 2>/dev/null; then ready=1; break; fi
	sleep 0.5
done
if [ "$ready" != "1" ]; then
	echo "FAIL: host never became ready"
	kill "$HOST_PID" 2>/dev/null
	exit 1
fi
echo "host ready, starting client"
"$GODOT" --headless --path . -s tools/net_smoke_test.gd -- \
	--net-role client --net-log "$CLIENT_LOG" --net-quit-secs 10 \
	> "$R/client.stdout.log" 2>&1 &
CLIENT_PID=$!
# Wait for both to exit (max 45 s).
for _ in $(seq 1 90); do
	if ! kill -0 "$HOST_PID" 2>/dev/null && ! kill -0 "$CLIENT_PID" 2>/dev/null; then break; fi
	sleep 0.5
done
kill "$HOST_PID" "$CLIENT_PID" 2>/dev/null
wait "$HOST_PID" 2>/dev/null
wait "$CLIENT_PID" 2>/dev/null

echo "=== Host log ==="
check "$HOST_LOG" "host_ready" "host started on port 7777"
check "$HOST_LOG" "peer_connected" "host saw the client connect"
check "$HOST_LOG" "saw_client_state" "host received the client's moving position"
check "$HOST_LOG" "damage_applied health=66" "host health dropped 100 -> 66 from the client's shot"
check "$HOST_LOG" "peer_left" "host saw the client leave"
check "$HOST_LOG" "host_still_running" "host kept running after the client left"
echo "=== Client log ==="
check "$CLIENT_LOG" "client_connected" "client connected to the host"
check "$CLIENT_LOG" "saw_host_state" "client received the host's moving position"
check "$CLIENT_LOG" "hit_applied host_health=66" "client saw the host's health drop to 66"
check "$CLIENT_LOG" "client_left" "client left cleanly"
check "$CLIENT_LOG" "discovered 1 hosts" "LAN discovery found the host on loopback" 0

if [ "$fail" = "0" ]; then
	echo "=== NET SMOKE TEST: PASS ==="
else
	echo "=== NET SMOKE TEST: FAIL ==="
	echo "--- host.log ---"; cat "$HOST_LOG"
	echo "--- client.log ---"; cat "$CLIENT_LOG"
fi
exit "$fail"
