#!/usr/bin/env bash
# 《拾山海》2.0 B1 一键自检：烘焙 → 世界校验 → headless 自检
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
GODOT_BIN="${GODOT_BIN:-$HOME/tools/godot/Godot_v4.7.2-stable_linux.x86_64}"
if [[ ! -x "$GODOT_BIN" ]]; then
  GODOT_BIN="$(command -v godot4 || command -v godot || true)"
fi
if [[ -z "${GODOT_BIN:-}" || ! -x "$GODOT_BIN" ]]; then
  echo "[b1] 找不到 Godot 4.7.2；请设置 GODOT_BIN=/path/to/godot" >&2
  exit 2
fi

echo "[b1] 1/3 烘焙"
python3 "$ROOT/tools/bake_world.py" --all

echo "[b1] 2/3 世界校验"
python3 "$ROOT/tools/validate_world.py" --json "$ROOT/build/validate.json"

echo "[b1] 3/3 headless 自检"
"$GODOT_BIN" --headless --path "$ROOT" --script res://tests/run_b1_tests.gd

echo "[b1] 完成：$ROOT/build/b1_tests.json / $ROOT/build/validate.json"
