#!/usr/bin/env bash
set -euo pipefail

GODOT="/home/antigravity/.local/bin/godot4"
PROJ="/home/antigravity/MirkoVanzetto/family-war/godot"
PORT=17779

echo "[E2E] Starting dedicated ENet UDP host on port $PORT..."
"$GODOT" --headless --path "$PROJ" -- --server --port="$PORT" > /tmp/fw_server.log 2>&1 &
SRV_PID=$!
trap 'kill "$SRV_PID" 2>/dev/null || true' EXIT

sleep 2

echo "[E2E] Launching client connecting to 127.0.0.1:$PORT..."
"$GODOT" --headless --path "$PROJ" -- --verify-mp-client="127.0.0.1:$PORT" 2>&1 | tee /tmp/fw_client.log

echo "[E2E] Server log:"
cat /tmp/fw_server.log
