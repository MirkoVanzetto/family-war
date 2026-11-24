#!/usr/bin/env bash
set -euo pipefail

GODOT="/home/antigravity/.local/bin/godot4"
PROJ="/home/antigravity/MirkoVanzetto/family-war/godot"
PORT=17781

rm -f /tmp/fw_server.log /tmp/fw_client.log

echo "[E2E] Starting Listen-Server Host on port $PORT..."
"$GODOT" --headless --path "$PROJ" -- --verify-mp-host --port="$PORT" > /tmp/fw_server.log 2>&1 &
SRV_PID=$!
trap 'kill "$SRV_PID" 2>/dev/null || true' EXIT

sleep 1.5

echo "[E2E] Launching Client connecting to 127.0.0.1:$PORT..."
"$GODOT" --headless --path "$PROJ" -- --verify-mp-client="127.0.0.1:$PORT" > /tmp/fw_client.log 2>&1 &
CLI_PID=$!

wait "$CLI_PID"
CLI_CODE=$?
wait "$SRV_PID"
SRV_CODE=$?

echo "================ HOST LOG ================"
cat /tmp/fw_server.log
echo "================ CLIENT LOG ================"
cat /tmp/fw_client.log

if [ "$SRV_CODE" -ne 0 ] || [ "$CLI_CODE" -ne 0 ]; then
  echo "[E2E] FAILED: host=$SRV_CODE client=$CLI_CODE"
  exit 1
fi

if grep -E "ERROR:|SCRIPT ERROR:|CrashHandlerException" /tmp/fw_server.log /tmp/fw_client.log; then
  echo "[E2E] FAILED: Godot runtime errors detected in logs!"
  exit 1
fi

echo "[E2E] ALL MULTIPLAYER HOST + CLIENT CHECKS PASSED WITH ZERO ERRORS!"
