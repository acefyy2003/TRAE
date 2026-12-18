#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""《拾山海》2.0 B1 世界校验器（validate_world.py）。

校验项：
  - 索引头/段表/条目边界，块体 CRC 全量
  - 块几何（x=cx*1024，末行 1024 高）、坐标范围、RLE 恰好 1024 格
  - 调色板、道具 kind/坐标、遇敌点、事件索引、flags 一致
  - 碰撞层与高物件脚印逐格一致（防止烘焙/读取错位）
  - 区域边界 ±64 px 禁止高物件、地标每 2×2 块组至少 1 个
  - 密度 8.6 件/屏（±5%）、单块数量上限
  - 每区碰撞网格 4 连通性（最大连通域覆盖 ≥99% 且包含入口）
  - bin 与 authoring JSON（可选 --json-dir）抽样一致
  - gen_version / 世界尺度与 data/version.json 一致

用法：
  python3 tools/validate_world.py
  python3 tools/validate_world.py --json build/validate.json
  python3 tools/validate_world.py --json-dir data/world/json --json-sample 50
"""
from __future__ import annotations

import argparse
import json
import struct
import sys
import time
from pathlib import Path

import numpy as np

WORLD_W = 81920
WORLD_H = 64512
CHUNK_PX = 1024
TILE_PX = 32
COLS = 80
ROWS = 63
CHUNK_COUNT = COLS * ROWS
REGION_COLS = 16
REGION_COUNT = 5
TILES_SIDE = 32
CELLS = 1024
WATER_IDS = {11, 12, 13}
PROP_COLL_BASE = 32
MAX_TALL = 25
MAX_LOW = 22
TARGET_PER_SCREEN = 8.6

PROP_KINDS = [
    {"tier": "tall", "solid": [(0, 0)]},
    {"tier": "tall", "solid": [(0, 0), (1, 0), (0, 1), (1, 1)]},
    {"tier": "tall", "solid": [(-1, 0), (0, 0), (1, 0)]},
    {"tier": "tall", "solid": [(-1, 0), (1, 0)]},
    {"tier": "tall", "solid": [(0, 0), (1, 0)]},
    {"tier": "tall", "solid": [(0, 0)]},
    {"tier": "tall", "solid": [(0, 0)]},
    {"tier": "tall", "solid": []},
    {"tier": "tall", "solid": [(0, 0), (1, 0), (0, 1), (1, 1)]},
    {"tier": "low", "solid": []},
    {"tier": "low", "solid": []},
    {"tier": "low", "solid": []},
    {"tier": "low", "solid": []},
]


class Report:
    def __init__(self) -> None:
        self.errors: list[str] = []
        self.warnings: list[str] = []
        self.metrics: dict = {}

    def err(self, msg: str) -> None:
        if len(self.errors) < 200:
            self.errors.append(msg)

    def warn(self, msg: str) -> None:
        if len(self.warnings) < 200:
            self.warnings.append(msg)


def crc16(data: bytes) -> int:
    crc = 0xFFFF
    for b in data:
        crc ^= b << 8
        for _ in range(8):
            crc = ((crc << 1) ^ 0x1021) & 0xFFFF if crc & 0x8000 else (crc << 1) & 0xFFFF
    return crc


def read_rle(data: bytes, off: int, runs: int, rep: Report, label: str) -> tuple[np.ndarray, int]:
    out = np.zeros(CELLS, dtype=np.int16)
    idx = 0
    for _ in range(runs):
        if off + 2 > len(data):
            rep.err(f"{label}: RLE 越界")
            return out, off
        v = struct.unpack_from("<H", data, off)[0]
        off += 2
        tid = v & 0x3FF
        run = (v >> 10) + 1
        end = min(idx + run, CELLS)
        out[idx:end] = tid
        idx += run
    if idx != CELLS:
        rep.err(f"{label}: RLE 总数 {idx} != {CELLS}")
    return out, off


def decode_chunk(body: bytes, key: str, events: list[str], rep: Report) -> dict | None:
    if len(body) < 18:
        rep.err(f"{key}: 块体过短 {len(body)}")
        return None
    magic, ver, flags, g_run, d_run, c_run, tall_n, low_n, spawn_n, event_n = struct.unpack_from(
        "<HBBHHHHHHH", body, 0)
    if magic != 0x4853 or ver != 1:
        rep.err(f"{key}: magic/ver 不符 {magic:#x}/{ver}")
        return None
    off = 18
    ground, off = read_rle(body, off, g_run, rep, key + ":ground")
    decal, off = read_rle(body, off, d_run, rep, key + ":decal")
    collision, off = read_rle(body, off, c_run, rep, key + ":collision")

    tall, low, spawns, ev = [], [], [], []
    for i in range(tall_n):
        if off + 6 > len(body):
            rep.err(f"{key}: tall 越界")
            return None
        attr, x, y = struct.unpack_from("<HHH", body, off)
        off += 6
        tall.append({"k": attr & 0x1F, "v": (attr >> 5) & 7, "f": (attr >> 8) & 1, "x": x, "y": y, "u": i})
    for i in range(low_n):
        if off + 6 > len(body):
            rep.err(f"{key}: low 越界")
            return None
        attr, x, y = struct.unpack_from("<HHH", body, off)
        off += 6
        low.append({"k": attr & 0x1F, "v": (attr >> 5) & 7, "f": (attr >> 8) & 1, "x": x, "y": y, "u": 1000 + i})
    for _ in range(spawn_n):
        if off + 6 > len(body):
            rep.err(f"{key}: spawn 越界")
            return None
        table, x, y, tags = struct.unpack_from("<BHHB", body, off)
        off += 6
        spawns.append({"table": table, "x": x, "y": y, "tags": tags})
    for _ in range(event_n):
        if off + 2 > len(body):
            rep.err(f"{key}: event 越界")
            return None
        ei = struct.unpack_from("<H", body, off)[0]
        off += 2
        if ei >= len(events):
            rep.err(f"{key}: 事件索引 {ei} 越界")
        else:
            ev.append(events[ei])
    if off != len(body):
        rep.warn(f"{key}: 块尾多出 {len(body) - off} B")
    return {
        "flags": flags, "ground": ground, "decal": decal, "collision": collision,
        "tall": tall, "low": low, "spawns": spawns, "events": ev,
    }


def main() -> int:
    ap = argparse.ArgumentParser(description="拾山海 2.0 B1 世界校验器")
    ap.add_argument("--dir", default=str(Path(__file__).resolve().parent.parent / "data" / "world"))
    ap.add_argument("--version", default=None)
    ap.add_argument("--json", default=None, help="输出校验报告 JSON")
    ap.add_argument("--json-dir", default=None, help="authoring JSON 目录（可选一致性比对）")
    ap.add_argument("--json-sample", type=int, default=50)
    ap.add_argument("--no-connectivity", action="store_true")
    args = ap.parse_args()

    t0 = time.time()
    rep = Report()
    d = Path(args.dir)
    version_path = Path(args.version) if args.version else d.parent / "version.json"

    try:
        idx = (d / "world.idx").read_bytes()
        manifest = json.loads((d / "manifest.json").read_text(encoding="utf-8"))
        regions_doc = json.loads((d / "regions.json").read_text(encoding="utf-8"))
        version = json.loads(version_path.read_text(encoding="utf-8"))
    except OSError as e:
        print(f"[validate] 读取失败：{e}", file=sys.stderr)
        return 2

    if idx[:4] != b"SHW2":
        rep.err("索引 magic 不是 SHW2")
    ver, gen, cols, rows, chunk_px, tile_px, world_w, world_h, chunk_count, seg_count, sflags, str_count, _ = \
        struct.unpack_from("<HHHHHHIIHBBHH", idx, 4)
    if ver != 1:
        rep.err(f"索引版本 {ver} != 1")
    if (cols, rows, chunk_px, tile_px) != (COLS, ROWS, CHUNK_PX, TILE_PX):
        rep.err(f"网格参数不符：{cols}×{rows}/{chunk_px}/{tile_px}")
    if (world_w, world_h) != (WORLD_W, WORLD_H):
        rep.err(f"世界尺度不符：{world_w}×{world_h}")
    if chunk_count != CHUNK_COUNT:
        rep.err(f"块数 {chunk_count} != {CHUNK_COUNT}")
    if seg_count != REGION_COUNT or sflags != 0:
        rep.err(f"段数/flags 不符：{seg_count}/{sflags}")
    if gen != version.get("gen_version"):
        rep.err(f"gen_version 不一致：idx {gen} vs version {version.get('gen_version')}")
    if version.get("world", {}).get("w") != WORLD_W or version.get("world", {}).get("h") != WORLD_H:
        rep.err("version.json 世界尺度不符")

    # 段表
    seg_base = 32 + CHUNK_COUNT * 16
    segs = []
    for i in range(seg_count):
        p = seg_base + i * 12
        region, zone, _r, off, size = struct.unpack_from("<BBHII", idx, p)
        if region != i or zone != i:
            rep.err(f"段 {i} region/zone 不符：{region}/{zone}")
        name = regions_doc["regions"][region]["id"].split(".", 1)[1]
        path = d / f"seg_{name}.bin"
        if not path.exists():
            rep.err(f"缺段文件 {path.name}")
            segs.append(b"")
            continue
        blob = path.read_bytes()
        if len(blob) != size:
            rep.err(f"段 {name} 长度 {len(blob)} != 表 {size}")
        segs.append(blob)
        if off != 0:
            rep.warn(f"段 {name} 起始偏移 {off} != 0")

    if len(idx) != seg_base + seg_count * 12:
        rep.err(f"索引长度 {len(idx)} != {seg_base + seg_count * 12}")

    events: list[str] = []
    sb = (d / "world.str").read_bytes()
    if len(sb) >= 2:
        n, off = struct.unpack_from("<H", sb, 0)[0], 2
        for _ in range(n):
            ln = sb[off]
            off += 1
            events.append(sb[off:off + ln].decode("utf-8"))
            off += ln
    if len(events) != str_count:
        rep.err(f"事件池 {len(events)} != 头 {str_count}")

    # 条目遍历
    entries = []
    intervals: list[list[tuple[int, int]]] = [[] for _ in range(REGION_COUNT)]
    total = crc_bad = 0
    props_total = tall_total = low_total = 0
    tall_max = low_max = 0
    spawn_total = event_total = 0
    landmark_groups = set()
    npc_chunks = 0
    water_chunks = 0
    sizes: list[int] = []
    grids: list[np.ndarray] = [np.zeros((ROWS * TILES_SIDE, REGION_COLS * TILES_SIDE), dtype=np.uint8)
                               for _ in range(REGION_COUNT)]
    chunks: dict[str, dict] = {}

    for i in range(CHUNK_COUNT):
        p = 32 + i * 16
        off, size, crc, eflags, region, zone, _r = struct.unpack_from("<IHHHBBI", idx, p)
        cx, cy = i % COLS, i // COLS
        key = f"{regions_doc['regions'][region]['zone']}:{cx}:{cy}"
        if region != cx // REGION_COLS or zone != region:
            rep.err(f"{key}: region/zone 表项错误 {region}/{zone}")
        if off + size > len(segs[region]):
            rep.err(f"{key}: 块体越界")
            continue
        body = segs[region][off:off + size]
        total += size
        intervals[region].append((off, off + size))
        if crc16(body) != crc:
            crc_bad += 1
        ch = decode_chunk(body, key, events, rep)
        if ch is None:
            continue
        chunks[key] = ch
        sizes.append(size)
        if ch["flags"] != eflags:
            rep.err(f"{key}: flags 不一致 {ch['flags']} vs idx {eflags}")

        g = ch["ground"]
        if np.any(g < 0) or np.any(g > 16):
            rep.err(f"{key}: ground tile 越界")
        if np.any((ch["decal"] != 0) & ((ch["decal"] < 17) | (ch["decal"] > 24))):
            rep.err(f"{key}: decal tile 越界")
        if np.any((ch["collision"] != 0) & ((ch["collision"] < 32) | (ch["collision"] > 40))):
            rep.err(f"{key}: collision tile 越界")
        if not np.all(g > 0):
            rep.err(f"{key}: ground 有空格")
        has_water = bool(np.isin(g, list(WATER_IDS)).any())
        if bool(eflags & 2) != has_water:
            rep.err(f"{key}: 水 flags 不一致")
        if bool(eflags & 4) != bool(ch["events"]):
            rep.err(f"{key}: 事件 flags 不一致")
        if bool(eflags & 16):
            landmark_groups.add((cx // 2, cy // 2))
        if bool(eflags & 8):
            npc_chunks += 1
        water_chunks += 1 if has_water else 0
        spawn_total += len(ch["spawns"])
        event_total += len(ch["events"])
        tall_total += len(ch["tall"])
        low_total += len(ch["low"])
        props_total += len(ch["tall"]) + len(ch["low"])
        tall_max = max(tall_max, len(ch["tall"]))
        low_max = max(low_max, len(ch["low"]))
        if len(ch["tall"]) > MAX_TALL or len(ch["low"]) > MAX_LOW:
            rep.err(f"{key}: 单块物件过多 tall={len(ch['tall'])} low={len(ch['low'])}")

        expected = np.zeros((TILES_SIDE, TILES_SIDE), dtype=np.int16)
        rx0 = (cx - region * REGION_COLS) * TILES_SIDE
        ry0 = cy * TILES_SIDE
        for prop in ch["tall"]:
            k = prop["k"]
            if k >= len(PROP_KINDS) or PROP_KINDS[k]["tier"] != "tall":
                rep.err(f"{key}: 高物件 kind {k} 非法")
                continue
            if not (0 <= prop["x"] < CHUNK_PX and 0 <= prop["y"] < CHUNK_PX):
                rep.err(f"{key}: 高物件坐标越界")
            gx = cx * CHUNK_PX + prop["x"]
            left = (cx // REGION_COLS) * 16384
            if gx < left + 64 or left + 16384 - gx < 64:
                rep.err(f"{key}: 高物件距区域边界 <64px @x={gx}")
            tx, ty = prop["x"] // TILE_PX, prop["y"] // TILE_PX
            for ox, oy in PROP_KINDS[k]["solid"]:
                fx, fy = tx + ox, ty + oy
                if 0 <= fx < TILES_SIDE and 0 <= fy < TILES_SIDE:
                    expected[fy, fx] = PROP_COLL_BASE + k
        if not np.array_equal(expected.reshape(-1), ch["collision"]):
            diff = np.count_nonzero(expected.reshape(-1) != ch["collision"])
            rep.err(f"{key}: collision 与高物件脚印不一致（{diff} 格）")
        for prop in ch["low"]:
            k = prop["k"]
            if k >= len(PROP_KINDS) or PROP_KINDS[k]["tier"] != "low":
                rep.err(f"{key}: 矮物件 kind {k} 非法")
        for sp in ch["spawns"]:
            if not (0 <= sp["x"] < CHUNK_PX and 0 <= sp["y"] < CHUNK_PX) or sp["table"] != region:
                rep.err(f"{key}: 遇敌点非法")
            if ch["collision"][(sp["y"] // TILE_PX) * TILES_SIDE + sp["x"] // TILE_PX] != 0:
                rep.err(f"{key}: 遇敌点在碰撞格上")

        grids[region][ry0:ry0 + TILES_SIDE, rx0:rx0 + TILES_SIDE] = (
            ch["collision"] != 0).reshape(TILES_SIDE, TILES_SIDE).astype(np.uint8)

    # 段连续覆盖
    for r in range(REGION_COUNT):
        iv = sorted(intervals[r])
        pos = 0
        for a, b in iv:
            if a != pos:
                rep.err(f"段 {r} 偏移不连续：{a} != {pos}")
                break
            pos = b
        if pos != len(segs[r]):
            rep.err(f"段 {r} 覆盖 {pos} != 文件 {len(segs[r])}")

    # 密度与地标
    per_screen = props_total * (640 * 360) / (WORLD_W * WORLD_H)
    if abs(per_screen - TARGET_PER_SCREEN) / TARGET_PER_SCREEN > 0.05:
        rep.err(f"道具密度 {per_screen:.2f}/屏 偏离 {TARGET_PER_SCREEN}±5%")
    groups = ((COLS + 1) // 2) * ((ROWS + 1) // 2)
    if len(landmark_groups) < groups:
        rep.err(f"地标组覆盖 {len(landmark_groups)}/{groups}")

    # 连通性
    connectivity = {}
    if not args.no_connectivity:
        try:
            from scipy import ndimage
            structure = np.array([[0, 1, 0], [1, 1, 1], [0, 1, 0]], dtype=np.uint8)
            for r in range(REGION_COUNT):
                walk = grids[r] == 0
                labels, n = ndimage.label(walk, structure=structure)
                if n == 0:
                    rep.err(f"区域 {r} 无可行走格")
                    continue
                counts = np.bincount(labels.ravel())
                counts[0] = 0
                big = int(counts.argmax())
                total_walk = int(walk.sum())
                cover = counts[big] / max(total_walk, 1)
                entry = regions_doc["regions"][r]["entry_spawn"]
                tx = (entry[0] - r * 16384) // TILE_PX
                ty = entry[1] // TILE_PX
                ok_entry = 0 <= ty < labels.shape[0] and 0 <= tx < labels.shape[1] and labels[ty, tx] == big
                connectivity[r] = {"components": int(n), "coverage": round(float(cover), 4),
                                   "entry_ok": bool(ok_entry)}
                if cover < 0.99 or not ok_entry:
                    rep.err(f"区域 {r} 连通性失败：覆盖 {cover:.3f}, 入口 {ok_entry}")
        except ImportError:
            rep.warn("未安装 scipy，跳过连通性校验")

    # 可选 JSON 抽样比对
    json_checked = 0
    if args.json_dir:
        jd = Path(args.json_dir)
        files = sorted(jd.glob("region_*.json"))
        if not files:
            rep.warn("--json-dir 无 region_*.json，跳过")
        else:
            all_chunks: list[tuple[str, dict]] = []
            for f in files:
                doc = json.loads(f.read_text(encoding="utf-8"))
                name = f.stem.replace("region_", "")
                region_idx = next((i for i, r in enumerate(regions_doc["regions"])
                                   if r["id"].endswith("." + name)), None)
                if region_idx is None:
                    rep.warn(f"JSON {f.name}: 找不到对应 region，跳过")
                    continue
                zone = regions_doc["regions"][region_idx]["zone"]
                for jc in doc.get("chunks", []):
                    all_chunks.append((f"{zone}:{jc['cx']}:{jc['cy']}", jc))
            import random
            random.Random(20261219).shuffle(all_chunks)
            for key, jc in all_chunks[:args.json_sample]:
                ch = chunks.get(key)
                if ch is None:
                    rep.err(f"JSON {key}: bin 无此块")
                    continue
                ok = (np.array_equal(np.array(jc["ground"], dtype=np.int16), ch["ground"]) and
                      np.array_equal(np.array(jc["decal"], dtype=np.int16), ch["decal"]) and
                      np.array_equal(np.array(jc["collision"], dtype=np.int16), ch["collision"]) and
                      jc["events"] == ch["events"] and int(jc["flags"]) == ch["flags"])
                if ok and "tall" in jc:
                    ok = len(jc["tall"]) == len(ch["tall"]) and all(
                        int(a["k"]) == b["k"] and int(a["x"]) == b["x"] and int(a["y"]) == b["y"]
                        for a, b in zip(jc["tall"], ch["tall"]))
                if not ok:
                    rep.err(f"JSON {key}: 与 bin 不一致")
                json_checked += 1

    sizes.sort()
    rep.metrics = {
        "chunks": len(chunks),
        "bytes": total,
        "crc_bad": crc_bad,
        "props_total": props_total,
        "props_per_screen": round(per_screen, 3),
        "tall_avg": round(tall_total / CHUNK_COUNT, 2),
        "low_avg": round(low_total / CHUNK_COUNT, 2),
        "tall_max": tall_max,
        "low_max": low_max,
        "spawns": spawn_total,
        "events": event_total,
        "npc_chunks": npc_chunks,
        "water_chunks": water_chunks,
        "landmarks": len(landmark_groups),
        "landmark_groups": groups,
        "chunk_size_p50": sizes[len(sizes) // 2] if sizes else 0,
        "chunk_size_p95": sizes[int(len(sizes) * 0.95)] if sizes else 0,
        "chunk_size_max": sizes[-1] if sizes else 0,
        "connectivity": connectivity,
        "json_checked": json_checked,
        "elapsed_s": round(time.time() - t0, 2),
    }
    ok = not rep.errors
    print(f"[validate] {'PASS' if ok else 'FAIL'}：块 {len(chunks)}，CRC 错 {crc_bad}，"
          f"{total / 1024 / 1024:.2f} MB，密度 {per_screen:.2f}/屏，地标 {len(landmark_groups)}/{groups}，"
          f"耗时 {rep.metrics['elapsed_s']}s")
    if connectivity:
        for r, c in connectivity.items():
            print(f"  区域 {r}: 连通域 {c['components']}，最大覆盖 {c['coverage']*100:.2f}%，入口 {c['entry_ok']}")
    for w in rep.warnings:
        print(f"  WARN {w}")
    for e in rep.errors:
        print(f"  ERR  {e}")
    if args.json:
        out = {"ok": ok, "errors": rep.errors, "warnings": rep.warnings, "metrics": rep.metrics}
        Path(args.json).parent.mkdir(parents=True, exist_ok=True)
        Path(args.json).write_text(json.dumps(out, ensure_ascii=False, indent=2), encoding="utf-8")
    return 0 if ok else 1


if __name__ == "__main__":
    raise SystemExit(main())
