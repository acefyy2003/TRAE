#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""《拾山海》2.0 B1 世界烘焙器。

把程序化 authoring 数据烘焙为运行时只读的结构化二进制：
  data/world/world.idx      定长索引（32B 头 + 5040×16B + 5×12B 段表）
  data/world/seg_*.bin      5 段块体（按 region 切分）
  data/world/world.str      事件字符串池（块内只存 u16 索引）
  data/world/regions.json   区域/入口/NPC 锚点等小数据
  data/world/manifest.json  构建清单与预算统计
  data/version.json         三元组版本

约束（与 2.0 技术方案 v0.2 + 产品口径一致）：
  - 世界 81920×64512 px，80×63=5040 块，chunk 1024 px / 32 m；末行补齐，不做半块。
  - 全局坐标 u32，块内局部像素坐标 0..1023（10 bit）。
  - 道具碰撞烘进 collision tile 层，不单独存储；矮物件不参与碰撞。
  - 密度 8.6 件/屏，每 2×2 块至少 1 个地标。

用法：
  python3 tools/bake_world.py --all
  python3 tools/bake_world.py --check
  python3 tools/bake_world.py --all --emit-json      # 额外导出 authoring JSON（约 20MB，供校验比对）
"""
from __future__ import annotations

import argparse
import json
import math
import random
import struct
import sys
import time
from pathlib import Path

import numpy as np

# ---------------------------------------------------------------- 常量
WORLD_W = 81920
WORLD_H = 64512          # 63 × 1024，末行补齐（产品口径，覆盖方案里的 64000/半块）
CHUNK_PX = 1024
TILE_PX = 32
COLS = 80
ROWS = 63
CHUNK_COUNT = COLS * ROWS          # 5040
TILES_PER_CHUNK_SIDE = CHUNK_PX // TILE_PX   # 32
CELLS_PER_CHUNK = TILES_PER_CHUNK_SIDE * TILES_PER_CHUNK_SIDE  # 1024
REGION_COLS = 16
REGION_COUNT = 5
REGION_W = REGION_COLS * CHUNK_PX  # 16384

IDX_MAGIC = b"SHW2"
IDX_VER = 1
GEN_VERSION = 3
CHUNK_MAGIC = 0x4853  # "SH" little-endian
CHUNK_VER = 1
IDX_HEADER_SIZE = 32
IDX_ENTRY_SIZE = 16
IDX_SEG_SIZE = 12

REGIONS = [
    {"id": "region.nan_shan", "zone": "qingqiu", "name_key": "region.nan_shan.name"},
    {"id": "region.xi_shan", "zone": "youdu", "name_key": "region.xi_shan.name"},
    {"id": "region.bei_shan", "zone": "guixu", "name_key": "region.bei_shan.name"},
    {"id": "region.dong_shan", "zone": "kunlun", "name_key": "region.dong_shan.name"},
    {"id": "region.zhong_shan", "zone": "danxue", "name_key": "region.zhong_shan.name"},
]
ENTRY_Y = 2048
ENTRY_CX = 4
ENTRY_CY = ENTRY_Y // CHUNK_PX  # 2

# tile 调色板：0 空；1..10 地面；11..13 水；16 路；17..24 贴花；32..41 碰撞层（透明）
GROUND_BASE_IDS = [1, 2, 3, 4, 5]
GROUND_VAR_IDS = [6, 7, 8, 9, 10]
WATER_IDS = [11, 12, 13]
PATH_ID = 16
DECAL_IDS = [17, 18, 19, 20, 21, 22, 23, 24]
COLL_PROP_BASE = 32     # + kind (0..8)
COLL_WATER = 41         # 保留：B1 水面不做碰撞，避免桥位与连通性耦合

# 道具类型：前 9 个为高物件（进 y-sort），其余为矮物件（不进 y-sort）
PROP_KINDS = [
    {"name": "tree",     "tier": "tall", "solid": [(0, 0)], "weight": 6},
    {"name": "house",    "tier": "tall", "solid": [(0, 0), (1, 0), (0, 1), (1, 1)], "weight": 2},
    {"name": "wall",     "tier": "tall", "solid": [(-1, 0), (0, 0), (1, 0)], "weight": 2},
    {"name": "gate",     "tier": "tall", "solid": [(-1, 0), (1, 0)], "weight": 1},
    {"name": "stall",    "tier": "tall", "solid": [(0, 0), (1, 0)], "weight": 2},
    {"name": "boulder",  "tier": "tall", "solid": [(0, 0)], "weight": 3},
    {"name": "shrine",   "tier": "tall", "solid": [(0, 0)], "weight": 2},
    {"name": "lantern",  "tier": "tall", "solid": [], "weight": 3},
    {"name": "big_tree", "tier": "tall", "solid": [(0, 0), (1, 0), (0, 1), (1, 1)], "weight": 0},
    {"name": "bush",     "tier": "low",  "solid": [], "weight": 6},
    {"name": "pebble",   "tier": "low",  "solid": [], "weight": 6},
    {"name": "flower",   "tier": "low",  "solid": [], "weight": 5},
    {"name": "reed",     "tier": "low",  "solid": [], "weight": 4},
]
TALL_KINDS = [i for i, k in enumerate(PROP_KINDS) if k["tier"] == "tall" and k["weight"] > 0]
LOW_KINDS = [i for i, k in enumerate(PROP_KINDS) if k["tier"] == "low"]
TALL_WEIGHTS = [PROP_KINDS[i]["weight"] for i in TALL_KINDS]
LOW_WEIGHTS = [PROP_KINDS[i]["weight"] for i in LOW_KINDS]
LANDMARK_KIND = 8  # big_tree

EVENT_IDS = [
    "event.qingqiu_first_bind",
    "event.nan_shan_wayside",
    "event.xi_shan_forge",
    "event.bei_shan_gate",
    "event.dong_shan_peak",
    "event.zhong_shan_market",
    "event.world_landmark",
]

# 密度：8.6 件/屏 → 38.6 件/块；取 21 高 + 18 矮 = 39
TALL_PER_CHUNK = 21
LOW_PER_CHUNK = 18
DECAL_CLUSTERS = 14
SPAWN_MIN, SPAWN_MAX = 1, 3

# ---------------------------------------------------------------- CRC16
def _make_crc_table() -> list[int]:
    table = []
    for i in range(256):
        crc = i << 8
        for _ in range(8):
            crc = ((crc << 1) ^ 0x1021) & 0xFFFF if crc & 0x8000 else (crc << 1) & 0xFFFF
        table.append(crc)
    return table


CRC_TABLE = _make_crc_table()


def crc16(data: bytes | bytearray) -> int:
    crc = 0xFFFF
    for b in data:
        crc = ((crc << 8) & 0xFFFF) ^ CRC_TABLE[((crc >> 8) ^ b) & 0xFF]
    return crc


# ---------------------------------------------------------------- 地形
def build_ground(region: int, seed: int) -> np.ndarray:
    """生成一个 region 的地面 tile 网格 (ROWS*32, REGION_COLS*32)。"""
    h = ROWS * TILES_PER_CHUNK_SIDE
    w = REGION_COLS * TILES_PER_CHUNK_SIDE
    yy, xx = np.mgrid[0:h, 0:w]
    n = (
        np.sin(xx * 0.045 + yy * 0.021 + seed * 0.001)
        + 0.7 * np.sin(xx * 0.011 - yy * 0.033 + region * 1.7)
        + 0.5 * np.sin(yy * 0.008 + region * 0.9)
    )
    base = GROUND_BASE_IDS[region]
    var = GROUND_VAR_IDS[region]
    ground = np.where(n > 0.55, var, base).astype(np.int16)

    # 竖向河道（每区一条，宽 10~14 tile），桥面每 256 tile 一次
    center = 256.0 + 90.0 * np.sin(yy * 0.006 + region * 1.3)
    width = 5.0 + 2.0 * np.sin(yy * 0.02)
    water = np.abs(xx - center) < width
    ground[water] = (11 + (xx[water] % 3)).astype(np.int16)
    bridge = water & ((yy % 256) < 10)
    ground[bridge] = PATH_ID

    # 主路网：全局每 8192 px（256 tile）一条 3 tile 宽的路
    gx = region * (REGION_W // TILE_PX) + xx
    road = ((gx % 256) < 3) | ((yy % 256) < 3)
    ground[road & ~water] = PATH_ID
    return ground


# ---------------------------------------------------------------- 单块生成
def _tile_at(ground: np.ndarray, region: int, cx: int, cy: int, lx: int, ly: int) -> int:
    rx = cx * TILES_PER_CHUNK_SIDE - region * REGION_COLS * TILES_PER_CHUNK_SIDE + lx // TILE_PX
    ry = cy * TILES_PER_CHUNK_SIDE + ly // TILE_PX
    return int(ground[ry, rx])


def _in_clear_band(lx: int, ly: int) -> bool:
    """块内十字净空带（480..543 px），保证每块可通行。"""
    return (480 <= lx < 544) or (480 <= ly < 544)


def _footprint_clear(foot: list[tuple[int, int]], lx: int, ly: int) -> bool:
    tx, ty = lx // TILE_PX, ly // TILE_PX
    for ox, oy in foot:
        fx, fy = tx + ox, ty + oy
        if fx < 0 or fx >= TILES_PER_CHUNK_SIDE or fy < 0 or fy >= TILES_PER_CHUNK_SIDE:
            return False
        if fx in (15, 16) or fy in (15, 16):  # 十字净空带
            return False
    return True


def _global_road(lx: int, ly: int, cx: int, cy: int) -> bool:
    gx = cx * CHUNK_PX + lx
    gy = cy * CHUNK_PX + ly
    return (gx % 8192 < 96) or (gy % 8192 < 96)


def _near_region_edge(cx: int, lx: int) -> bool:
    gx = cx * CHUNK_PX + lx
    left = (gx // REGION_W) * REGION_W
    right = left + REGION_W
    return (gx - left) < 64 or (right - gx) < 64 or gx < 64 or gx > WORLD_W - 64


def generate_chunk(region: int, cx: int, cy: int, ground: np.ndarray, seed: int) -> dict:
    rng = random.Random((seed * 1000003) ^ (region << 40) ^ (cx << 20) ^ cy)
    tall: list[dict] = []
    low: list[dict] = []
    occupied: set[tuple[int, int]] = set()

    # ---- 高物件：5×5 抖动格，取 21 个
    cells = [(gx, gy) for gy in range(5) for gx in range(5)]
    rng.shuffle(cells)
    for gx, gy in cells:
        if len(tall) >= TALL_PER_CHUNK:
            break
        placed = False
        for _attempt in range(6):
            lx = gx * 204 + 102 + rng.randint(-84, 84)
            ly = gy * 204 + 102 + rng.randint(-84, 84)
            lx = max(8, min(CHUNK_PX - 8, lx))
            ly = max(8, min(CHUNK_PX - 8, ly))
            kind = rng.choices(TALL_KINDS, weights=TALL_WEIGHTS, k=1)[0]
            foot = PROP_KINDS[kind]["solid"]
            if _near_region_edge(cx, lx) or _in_clear_band(lx, ly) or _global_road(lx, ly, cx, cy):
                continue
            if _tile_at(ground, region, cx, cy, lx, ly) in WATER_IDS:
                continue
            if not _footprint_clear(foot, lx, ly):
                continue
            tx, ty = lx // TILE_PX, ly // TILE_PX
            if any((tx + ox, ty + oy) in occupied for ox, oy in foot):
                continue
            for ox, oy in foot:
                occupied.add((tx + ox, ty + oy))
            tall.append({"k": kind, "v": rng.randrange(8), "f": rng.randrange(2), "x": lx, "y": ly})
            placed = True
            break
        if not placed:
            continue

    # ---- 地标：每个 2×2 块组固定一块，加一棵大神树/神龛
    landmark = False
    if cx % 2 == 0 and cy % 2 == 0:
        for lx, ly in ((768, 768), (256, 256), (768, 256), (256, 768)):
            foot = PROP_KINDS[LANDMARK_KIND]["solid"]
            if _in_clear_band(lx, ly) or _global_road(lx, ly, cx, cy):
                continue
            if _tile_at(ground, region, cx, cy, lx, ly) in WATER_IDS:
                continue
            if not _footprint_clear(foot, lx, ly):
                continue
            tx, ty = lx // TILE_PX, ly // TILE_PX
            if any((tx + ox, ty + oy) in occupied for ox, oy in foot):
                continue
            for ox, oy in foot:
                occupied.add((tx + ox, ty + oy))
            tall.append({"k": LANDMARK_KIND, "v": rng.randrange(4), "f": rng.randrange(2), "x": lx, "y": ly})
            landmark = True
            break

    # ---- 矮物件：6×6 抖动格，取 18 个（无碰撞、不进 y-sort）
    cells = [(gx, gy) for gy in range(6) for gx in range(6)]
    rng.shuffle(cells)
    for gx, gy in cells:
        if len(low) >= LOW_PER_CHUNK:
            break
        lx = int(gx * 170 + 85 + rng.randint(-70, 70))
        ly = int(gy * 170 + 85 + rng.randint(-70, 70))
        lx = max(8, min(CHUNK_PX - 8, lx))
        ly = max(8, min(CHUNK_PX - 8, ly))
        if _tile_at(ground, region, cx, cy, lx, ly) in WATER_IDS:
            continue
        if _in_clear_band(lx, ly):
            continue
        kind = rng.choices(LOW_KINDS, weights=LOW_WEIGHTS, k=1)[0]
        low.append({"k": kind, "v": rng.randrange(8), "f": rng.randrange(2), "x": lx, "y": ly})

    # ---- 贴花：若干横向簇，便于 RLE
    decal = np.zeros((TILES_PER_CHUNK_SIDE, TILES_PER_CHUNK_SIDE), dtype=np.int16)
    for _ in range(DECAL_CLUSTERS):
        row = rng.randrange(TILES_PER_CHUNK_SIDE)
        start = rng.randrange(TILES_PER_CHUNK_SIDE)
        length = rng.randint(4, 14)
        did = rng.choice(DECAL_IDS)
        for i in range(length):
            col = (start + i) % TILES_PER_CHUNK_SIDE
            if _tile_at(ground, region, cx, cy, col * TILE_PX + 16, row * TILE_PX + 16) in WATER_IDS:
                continue
            decal[row, col] = did

    tall.sort(key=lambda p: (p["y"], p["x"]))
    low.sort(key=lambda p: (p["y"], p["x"]))

    # ---- 碰撞层：高物件脚印（水面不烘碰撞）
    collision = np.zeros((TILES_PER_CHUNK_SIDE, TILES_PER_CHUNK_SIDE), dtype=np.int16)
    for p in tall:
        foot = PROP_KINDS[p["k"]]["solid"]
        if not foot:
            continue
        cid = COLL_PROP_BASE + p["k"]
        tx, ty = p["x"] // TILE_PX, p["y"] // TILE_PX
        for ox, oy in foot:
            fx, fy = tx + ox, ty + oy
            if 0 <= fx < TILES_PER_CHUNK_SIDE and 0 <= fy < TILES_PER_CHUNK_SIDE:
                collision[fy, fx] = cid

    # ---- 遇敌点
    spawns: list[dict] = []
    for _ in range(rng.randint(SPAWN_MIN, SPAWN_MAX)):
        for _attempt in range(12):
            lx = rng.randrange(32, CHUNK_PX - 32)
            ly = rng.randrange(32, CHUNK_PX - 32)
            if _tile_at(ground, region, cx, cy, lx, ly) in WATER_IDS:
                continue
            tx, ty = lx // TILE_PX, ly // TILE_PX
            if collision[ty, tx] != 0:
                continue
            spawns.append({"table": region, "x": lx, "y": ly, "tags": rng.randrange(8)})
            break

    # ---- 一次性事件：约 1/23 块
    events: list[str] = []
    if (cx * 7 + cy * 13 + region * 5) % 23 == 0:
        events.append(EVENT_IDS[(cx + cy * 3 + region) % len(EVENT_IDS)])

    ground_chunk = ground[
        cy * TILES_PER_CHUNK_SIDE:(cy + 1) * TILES_PER_CHUNK_SIDE,
        (cx - region * REGION_COLS) * TILES_PER_CHUNK_SIDE:(cx - region * REGION_COLS + 1) * TILES_PER_CHUNK_SIDE,
    ]
    has_water = bool(np.isin(ground_chunk, WATER_IDS).any())
    npc_chunk = (cx == region * REGION_COLS + ENTRY_CX and cy == ENTRY_CY)

    return {
        "cx": cx,
        "cy": cy,
        "region": region,
        "ground": ground_chunk.reshape(-1),
        "decal": decal.reshape(-1),
        "collision": collision.reshape(-1),
        "tall": tall,
        "low": low,
        "spawns": spawns,
        "events": events,
        "flags": (2 if has_water else 0) | (4 if events else 0) | (8 if npc_chunk else 0) | (16 if landmark else 0),
        "landmark": landmark,
        "npc": npc_chunk,
        "has_water": has_water,
    }


# ---------------------------------------------------------------- 编码
def rle_encode(arr: np.ndarray) -> tuple[bytes, int]:
    """u16 = (run-1)<<10 | id；run 1..64，id 0..1023。"""
    out = bytearray()
    runs = 0
    prev = -1
    run = 0
    for raw in arr:
        v = int(raw)
        if v == prev and run < 64:
            run += 1
        else:
            if run:
                out += struct.pack("<H", ((run - 1) << 10) | prev)
                runs += 1
            prev = v
            run = 1
    if run:
        out += struct.pack("<H", ((run - 1) << 10) | prev)
        runs += 1
    return bytes(out), runs


def encode_chunk(ch: dict, event_index: dict[str, int]) -> tuple[bytes, dict]:
    g_bytes, g_runs = rle_encode(ch["ground"])
    d_bytes, d_runs = rle_encode(ch["decal"])
    c_bytes, c_runs = rle_encode(ch["collision"])
    tall = b"".join(struct.pack("<HHH", p["k"] | (p["v"] << 5) | (p["f"] << 8), p["x"], p["y"]) for p in ch["tall"])
    low = b"".join(struct.pack("<HHH", p["k"] | (p["v"] << 5) | (p["f"] << 8), p["x"], p["y"]) for p in ch["low"])
    spawns = b"".join(struct.pack("<BHHB", s["table"], s["x"], s["y"], s["tags"]) for s in ch["spawns"])
    events = b"".join(struct.pack("<H", event_index[e]) for e in ch["events"])
    header = struct.pack(
        "<HBBHHHHHHH",
        CHUNK_MAGIC, CHUNK_VER, ch["flags"],
        g_runs, d_runs, c_runs,
        len(ch["tall"]), len(ch["low"]), len(ch["spawns"]), len(ch["events"]),
    )
    body = header + g_bytes + d_bytes + c_bytes + tall + low + spawns + events
    layers = {
        "header": len(header),
        "ground_rle": len(g_bytes),
        "decal_rle": len(d_bytes),
        "collision_rle": len(c_bytes),
        "tall": len(tall),
        "low": len(low),
        "spawns": len(spawns),
        "events": len(events),
    }
    return body, layers


# ---------------------------------------------------------------- 主流程
def bake(args: argparse.Namespace) -> int:
    t0 = time.time()
    out_dir = Path(args.out)
    out_dir.mkdir(parents=True, exist_ok=True)
    seed = args.seed
    gen_version = args.gen_version

    grounds = [build_ground(r, seed) for r in range(REGION_COUNT)]
    segs = [bytearray() for _ in range(REGION_COUNT)]
    entries = [None] * CHUNK_COUNT
    layers_total = {k: 0 for k in
                    ("header", "ground_rle", "decal_rle", "collision_rle", "tall", "low", "spawns", "events")}
    chunk_sizes: list[int] = []
    stats = {
        "props": 0, "tall": 0, "low": 0, "landmarks": 0, "spawns": 0,
        "events": 0, "npc": 0, "water_chunks": 0,
    }
    json_regions: dict[int, list] = {r: [] for r in range(REGION_COUNT)} if args.emit_json else {}

    for cy in range(ROWS):
        for cx in range(COLS):
            region = cx // REGION_COLS
            ch = generate_chunk(region, cx, cy, grounds[region], seed)
            body, layers = encode_chunk(ch, EVENT_INDEX)
            crc = crc16(body)
            off = len(segs[region])
            segs[region] += body
            entries[cy * COLS + cx] = {
                "offset": off, "size": len(body), "crc": crc, "flags": ch["flags"],
                "region": region, "zone": region,
            }
            for k, v in layers.items():
                layers_total[k] += v
            chunk_sizes.append(len(body))
            stats["props"] += len(ch["tall"]) + len(ch["low"])
            stats["tall"] += len(ch["tall"])
            stats["low"] += len(ch["low"])
            stats["landmarks"] += 1 if ch["landmark"] else 0
            stats["spawns"] += len(ch["spawns"])
            stats["events"] += len(ch["events"])
            stats["npc"] += 1 if ch["npc"] else 0
            stats["water_chunks"] += 1 if ch["has_water"] else 0
            if args.emit_json:
                json_regions[region].append({
                    "cx": cx, "cy": cy, "flags": ch["flags"],
                    "ground": ch["ground"].tolist(),
                    "decal": ch["decal"].tolist(),
                    "collision": ch["collision"].tolist(),
                    "tall": ch["tall"], "low": ch["low"],
                    "spawns": ch["spawns"], "events": ch["events"],
                })

    # 段文件
    seg_bytes = 0
    for r in range(REGION_COUNT):
        p = out_dir / f"seg_{REGIONS[r]['id'].split('.', 1)[1]}.bin"
        p.write_bytes(segs[r])
        seg_bytes += len(segs[r])

    # 字符串池
    str_bytes = bytearray(struct.pack("<H", len(EVENT_IDS)))
    for s in EVENT_IDS:
        b = s.encode("utf-8")
        str_bytes += struct.pack("<B", len(b)) + b
    (out_dir / "world.str").write_bytes(str_bytes)

    # 索引
    idx = bytearray(struct.pack(
        "<4sHHHHHHIIHBBHH",
        IDX_MAGIC, IDX_VER, gen_version, COLS, ROWS, CHUNK_PX, TILE_PX,
        WORLD_W, WORLD_H, CHUNK_COUNT, REGION_COUNT, 0, len(EVENT_IDS), 0,
    ))
    for e in entries:
        idx += struct.pack("<IHHHBBI", e["offset"], e["size"], e["crc"], e["flags"], e["region"], e["zone"], 0)
    seg_offsets = []
    for r in range(REGION_COUNT):
        # 按 region 拆文件后，段内偏移从 0 开始；offset 字段预留给未来合并 world.bin
        seg_offsets.append((r, r, 0, len(segs[r])))
    for r, z, so, ss in seg_offsets:
        idx += struct.pack("<BBHII", r, z, 0, so, ss)
    (out_dir / "world.idx").write_bytes(idx)

    # 区域小数据
    regions_doc = {
        "unit_px_per_m": 32,
        "chunk_px": CHUNK_PX,
        "tile_px": TILE_PX,
        "world": [WORLD_W, WORLD_H],
        "cols": COLS,
        "rows": ROWS,
        "origin_version": 2,
        "regions": [
            {
                "id": REGIONS[r]["id"],
                "zone": REGIONS[r]["zone"],
                "name_key": REGIONS[r]["name_key"],
                "bounds": [r * REGION_W, 0, REGION_W, WORLD_H],
                "entry_spawn": [r * REGION_W + ENTRY_CX * CHUNK_PX + CHUNK_PX // 2, ENTRY_Y + CHUNK_PX // 2],
                "npc_chunk": [r * REGION_COLS + ENTRY_CX, ENTRY_CY],
            }
            for r in range(REGION_COUNT)
        ],
    }
    (out_dir / "regions.json").write_text(json.dumps(regions_doc, ensure_ascii=False, indent=2), encoding="utf-8")

    if args.emit_json:
        jdir = out_dir / "json"
        jdir.mkdir(exist_ok=True)
        for r in range(REGION_COUNT):
            doc = {"region": REGIONS[r]["id"], "chunks": json_regions[r]}
            (jdir / f"region_{REGIONS[r]['id'].split('.', 1)[1]}.json").write_text(
                json.dumps(doc, ensure_ascii=False), encoding="utf-8")

    # 版本
    version_path = Path(args.version or (out_dir.parent / "version.json"))
    version_doc = {
        "content_version": "2.0.0-b1",
        "gen_version": gen_version,
        "schema_version": 5,
        "world": {"w": WORLD_W, "h": WORLD_H, "chunk_px": CHUNK_PX, "cols": COLS, "rows": ROWS},
    }
    version_path.write_text(json.dumps(version_doc, ensure_ascii=False, indent=2), encoding="utf-8")

    total_bytes = len(idx) + seg_bytes + len(str_bytes)
    per_screen = stats["props"] * (640 * 360) / (WORLD_W * WORLD_H)
    chunk_sizes.sort()
    manifest = {
        "generated_at": time.strftime("%Y-%m-%d %H:%M:%S"),
        "generator": "tools/bake_world.py",
        "seed": seed,
        "gen_version": gen_version,
        "world": {"w": WORLD_W, "h": WORLD_H, "chunk_px": CHUNK_PX, "tile_px": TILE_PX,
                  "cols": COLS, "rows": ROWS, "chunks": CHUNK_COUNT, "last_row_padded": True},
        "bytes": {"idx": len(idx), "segments": seg_bytes, "strings": len(str_bytes), "total": total_bytes},
        "layers": layers_total,
        "density": {
            "props_total": stats["props"],
            "props_per_chunk": round(stats["props"] / CHUNK_COUNT, 2),
            "props_per_screen": round(per_screen, 2),
            "tall_avg": round(stats["tall"] / CHUNK_COUNT, 2),
            "low_avg": round(stats["low"] / CHUNK_COUNT, 2),
        },
        "landmarks": {"count": stats["landmarks"], "groups": ((COLS + 1) // 2) * ((ROWS + 1) // 2),
                      "coverage": round(stats["landmarks"] / (((COLS + 1) // 2) * ((ROWS + 1) // 2)), 4)},
        "spawns": stats["spawns"],
        "events": stats["events"],
        "npc_chunks": stats["npc"],
        "water_chunks": stats["water_chunks"],
        "chunk_size": {
            "p50": chunk_sizes[len(chunk_sizes) // 2],
            "p95": chunk_sizes[int(len(chunk_sizes) * 0.95)],
            "max": chunk_sizes[-1],
            "min": chunk_sizes[0],
        },
        "bake_ms": int((time.time() - t0) * 1000),
    }
    (out_dir / "manifest.json").write_text(json.dumps(manifest, ensure_ascii=False, indent=2), encoding="utf-8")

    print(f"[bake] 完成：{CHUNK_COUNT} 块 / {total_bytes / 1024 / 1024:.2f} MB "
          f"(idx {len(idx)/1024:.0f} KB + seg {seg_bytes/1024/1024:.2f} MB + str {len(str_bytes)} B)")
    print(f"[bake] 密度 {per_screen:.2f} 件/屏；高 {stats['tall']/CHUNK_COUNT:.2f}/块，矮 {stats['low']/CHUNK_COUNT:.2f}/块")
    print(f"[bake] 地标 {stats['landmarks']}/{manifest['landmarks']['groups']} 组；"
          f"事件 {stats['events']}；遇敌点 {stats['spawns']}；耗时 {manifest['bake_ms']} ms")
    print(f"[bake] 单块 p50 {manifest['chunk_size']['p50']} B / p95 {manifest['chunk_size']['p95']} B / "
          f"max {manifest['chunk_size']['max']} B")
    return 0


def check(args: argparse.Namespace) -> int:
    """读回产物做快速一致性检查（完整校验见 validate_world.py）。"""
    out_dir = Path(args.out)
    try:
        idx = (out_dir / "world.idx").read_bytes()
        manifest = json.loads((out_dir / "manifest.json").read_text(encoding="utf-8"))
    except OSError as e:
        print(f"[check] 读不到产物：{e}", file=sys.stderr)
        return 2
    if idx[:4] != IDX_MAGIC or struct.unpack_from("<H", idx, 4)[0] != IDX_VER:
        print("[check] 索引 magic/版本不符", file=sys.stderr)
        return 1
    cols, rows = struct.unpack_from("<HH", idx, 8)
    if cols != COLS or rows != ROWS:
        print(f"[check] 列行不符：{cols}×{rows}", file=sys.stderr)
        return 1
    total = 0
    bad = 0
    for i in range(CHUNK_COUNT):
        off, size, crc = struct.unpack_from("<IHH", idx, IDX_HEADER_SIZE + i * IDX_ENTRY_SIZE)
        region = idx[IDX_HEADER_SIZE + i * IDX_ENTRY_SIZE + 10]
        seg = (out_dir / f"seg_{REGIONS[region]['id'].split('.', 1)[1]}.bin").read_bytes()
        body = seg[off:off + size]
        total += size
        if len(body) != size or crc16(body) != crc:
            bad += 1
    ok = bad == 0 and abs(total - manifest["bytes"]["segments"]) < 64
    print(f"[check] {'PASS' if ok else 'FAIL'}：块 {CHUNK_COUNT}，CRC 错 {bad}，"
          f"段体 {total/1024/1024:.2f} MB")
    return 0 if ok else 1


EVENT_INDEX: dict[str, int] = {}


def main() -> int:
    ap = argparse.ArgumentParser(description="拾山海 2.0 B1 世界烘焙器")
    ap.add_argument("--all", action="store_true", help="全量烘焙（默认动作）")
    ap.add_argument("--region", type=str, default=None, help="仅烘焙指定 region（预留增量，当前仍写全量索引）")
    ap.add_argument("--check", action="store_true", help="只读回产物做检查")
    ap.add_argument("--out", type=str, default=str(Path(__file__).resolve().parent.parent / "data" / "world"))
    ap.add_argument("--version", type=str, default=None, help="data/version.json 输出路径")
    ap.add_argument("--seed", type=int, default=20261219)
    ap.add_argument("--gen-version", type=int, default=GEN_VERSION)
    ap.add_argument("--emit-json", action="store_true", help="额外导出 authoring JSON（约 20MB）")
    args = ap.parse_args()

    global EVENT_INDEX
    EVENT_INDEX = {e: i for i, e in enumerate(EVENT_IDS)}
    if args.check:
        return check(args)
    if args.region is not None:
        print("[bake] --region 增量目前仍写全量索引，避免索引与段不一致；直接执行全量。")
    return bake(args)


if __name__ == "__main__":
    raise SystemExit(main())
