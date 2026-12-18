#!/usr/bin/env bash
# 《拾山海》2.0 B1 压测一键脚本
#   bash tools/run_stress.sh smoke   # 10 分钟冒烟（4× 速度 + 每 2 min 传送）
#   bash tools/run_stress.sh full    # 8 小时与世界时间（含每小时 10 min 4× 压力段）
#   bash tools/run_stress.sh quick   # 1 分钟自检
# 任意额外参数透传给 stress_driver.gd，例如 --speed 2 --minutes 30 --no-bake
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
GODOT_BIN="${GODOT_BIN:-$HOME/tools/godot/Godot_v4.7.2-stable_linux.x86_64}"
if [[ ! -x "$GODOT_BIN" ]]; then
  GODOT_BIN="$(command -v godot4 || command -v godot || true)"
fi
if [[ -z "${GODOT_BIN:-}" || ! -x "$GODOT_BIN" ]]; then
  echo "[stress] 找不到 Godot 4.7.2；请设置 GODOT_BIN=/path/to/godot" >&2
  exit 2
fi

MODE="${1:-smoke}"
shift || true

MINUTES=10
SPEED=4
TELEPORT=120
EXTRA=()
case "$MODE" in
  smoke) MINUTES=10; SPEED=4; TELEPORT=120 ;;
  full)  MINUTES=480; SPEED=1; TELEPORT=0
         EXTRA+=(--pressure-every 3600 --pressure-dur 600 --pressure-speed 4) ;;
  quick) MINUTES=1; SPEED=8; TELEPORT=30 ;;
  *) echo "用法: $0 [smoke|full|quick] [额外参数]" >&2; exit 2 ;;
esac

if [[ ! -f "$ROOT/data/world/world.idx" ]]; then
  echo "[stress] 未找到 world.idx，先烘焙……"
  python3 "$ROOT/tools/bake_world.py" --all
fi

STAMP="$(date +%Y%m%d_%H%M%S)"
OUT="$ROOT/build/perf/${MODE}_${STAMP}"
mkdir -p "$OUT"

echo "[stress] mode=$MODE minutes=$MINUTES speed=$SPEED out=$OUT"
"$GODOT_BIN" --headless --path "$ROOT" --script res://tests/stress_driver.gd -- \
  --minutes "$MINUTES" --speed "$SPEED" --teleport-every "$TELEPORT" \
  --out "$OUT" --name "$MODE" \
  "${EXTRA[@]}" "$@"

echo "[stress] 输出：$OUT"
ls -lh "$OUT"
