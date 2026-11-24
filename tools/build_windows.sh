#!/usr/bin/env bash
set -euo pipefail

ROOT="/home/antigravity/MirkoVanzetto/family-war"
GODOT_BIN="${GODOT_BIN:-/home/antigravity/.local/bin/godot4}"
OUT_DIR="$ROOT/build/windows"
STAGE_DIR="$ROOT/build/package_stage"

rm -rf "$OUT_DIR" "$STAGE_DIR"
mkdir -p "$OUT_DIR" "$STAGE_DIR"

# Sync custom_audio structure into godot/assets/custom_audio as well so any MP3s in Git are also bundled inside the PCK
rm -rf "$ROOT/godot/assets/custom_audio"
mkdir -p "$ROOT/godot/assets"
cp -r "$ROOT/custom_audio" "$ROOT/godot/assets/custom_audio"

echo "[1/3] Importing Godot assets headless..."
"$GODOT_BIN" --headless --path "$ROOT/godot" --import --quit

echo "[2/3] Exporting Windows Desktop x86_64 (.exe)..."
"$GODOT_BIN" --headless --path "$ROOT/godot" --export-release "Windows Desktop" "$OUT_DIR/FamilyWar.exe"

echo "[3/3] Packaging dist/FamilyWar_Windows.zip (with custom_audio/ folders alongside FamilyWar.exe)..."
mkdir -p "$ROOT/dist"
rm -f "$ROOT/dist/FamilyWar_Windows.zip"

cp "$OUT_DIR/FamilyWar.exe" "$STAGE_DIR/FamilyWar.exe"
cp "$ROOT/README.md" "$STAGE_DIR/README.md"
cp -r "$ROOT/custom_audio" "$STAGE_DIR/custom_audio"

(
  cd "$STAGE_DIR"
  zip -9 -r "$ROOT/dist/FamilyWar_Windows.zip" FamilyWar.exe README.md custom_audio
)

rm -rf "$STAGE_DIR"
ls -lh "$OUT_DIR" "$ROOT/dist"
echo "Done! Windows ZIP ready at $ROOT/dist/FamilyWar_Windows.zip"
