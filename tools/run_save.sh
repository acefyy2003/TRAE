#!/usr/bin/env bash
# 《拾山海》2.0 存档 v5 一键自检：12 个夹具 + 跨切面断言 + 规范 md5
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
GODOT_BIN="${GODOT_BIN:-$HOME/tools/godot/Godot_v4.7.2-stable_linux.x86_64}"
if [[ ! -x "$GODOT_BIN" ]]; then
  GODOT_BIN="$(command -v godot4 || command -v godot || true)"
fi
if [[ -z "${GODOT_BIN:-}" || ! -x "$GODOT_BIN" ]]; then
  echo "[save-v5] 找不到 Godot 4.7.2；请设置 GODOT_BIN=/path/to/godot" >&2
  exit 2
fi

echo "[save-v5] 规范 md5 常量表 + F01–F12 + 跨切面断言"
"$GODOT_BIN" --headless --path "$ROOT" --script res://tests/run_save_tests.gd

echo "[save-v5] 完成：$ROOT/reports/save_v5/save_tests.json"
