#!/usr/bin/env bash
set -euo pipefail

ROOT="/home/antigravity/MirkoVanzetto/family-war"
GODOT_BIN="${GODOT_BIN:-/home/antigravity/.local/bin/godot4}"
OUT_DIR="$ROOT/build/windows"

mkdir -p "$OUT_DIR"

echo "[1/3] Importing Godot assets headless..."
"$GODOT_BIN" --headless --path "$ROOT/godot" --import --quit

echo "[2/3] Exporting Windows Desktop x86_64 (.exe)..."
"$GODOT_BIN" --headless --path "$ROOT/godot" --export-release "Windows Desktop" "$OUT_DIR/FamilyWar.exe"

ls -lh "$OUT_DIR"
echo "Done! Windows build ready at $OUT_DIR/FamilyWar.exe"
