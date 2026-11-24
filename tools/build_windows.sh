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

echo "[3/3] Packaging dist/FamilyWar_Windows.zip..."
mkdir -p "$ROOT/dist"
rm -f "$ROOT/dist/FamilyWar_Windows.zip"
zip -9j "$ROOT/dist/FamilyWar_Windows.zip" "$OUT_DIR/FamilyWar.exe" "$ROOT/README.md"

ls -lh "$OUT_DIR" "$ROOT/dist"
echo "Done! Windows ZIP ready at $ROOT/dist/FamilyWar_Windows.zip"
