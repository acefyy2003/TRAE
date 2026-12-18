#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""把 PerfProbe 的每秒聚合 CSV 画成压测曲线（PNG）。

用法：python3 tools/plot_perf.py --dir build/perf/smoke_xxx [--out curve.png]
"""
from __future__ import annotations

import argparse
import csv
import json
from pathlib import Path

import matplotlib

matplotlib.use("Agg")
import matplotlib.pyplot as plt


def load_frames(path: Path) -> dict:
    cols: dict[str, list[float]] = {}
    with path.open(newline="", encoding="utf-8") as f:
        reader = csv.DictReader(f)
        for row in reader:
            for k, v in row.items():
                try:
                    cols.setdefault(k, []).append(float(v))
                except (TypeError, ValueError):
                    pass
    return cols


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--dir", required=True)
    ap.add_argument("--out", default=None)
    ap.add_argument("--title", default=None)
    args = ap.parse_args()
    d = Path(args.dir)
    frames = sorted(d.glob("*_frames.csv"))
    if not frames:
        print(f"[plot] 找不到 *_frames.csv：{d}")
        return 2
    data = load_frames(frames[0])
    t = data.get("t_sec", [])
    summary_path = next(iter(sorted(d.glob("*_summary.json"))), None)
    summary = json.loads(summary_path.read_text(encoding="utf-8")) if summary_path else {}

    fig, axes = plt.subplots(4, 1, figsize=(12, 10), sharex=True,
                             gridspec_kw={"height_ratios": [1.2, 1.2, 1.0, 0.9]})
    ax = axes[0]
    ax.plot(t, data.get("frame_p50_ms", []), label="frame p50", lw=1.2, color="#3b82f6")
    ax.plot(t, data.get("frame_p95_ms", []), label="frame p95", lw=1.2, color="#f59e0b")
    ax.plot(t, data.get("frame_max_ms", []), label="frame max", lw=0.8, color="#ef4444", alpha=0.7)
    ax.axhline(16.6, color="#6b7280", ls="--", lw=1, label="16.6 ms")
    ax.set_ylabel("CPU frame (ms)")
    ax.legend(loc="upper right", ncol=4, fontsize=8)
    ax.grid(alpha=0.25)

    ax = axes[1]
    ax.plot(t, data.get("stream_p95_ms", []), label="stream p95", lw=1.2, color="#10b981")
    ax.plot(t, data.get("stream_p99_ms", []), label="stream p99", lw=1.0, color="#8b5cf6")
    ax.axhline(2.5, color="#10b981", ls="--", lw=1, alpha=0.6)
    ax.axhline(4.0, color="#8b5cf6", ls="--", lw=1, alpha=0.6)
    ax.set_ylabel("stream phase (ms)")
    ax.legend(loc="upper right", ncol=4, fontsize=8)
    ax.grid(alpha=0.25)

    ax = axes[2]
    ax.plot(t, data.get("built", []), label="built", lw=1.1, color="#2563eb")
    ax.plot(t, data.get("preloaded", []), label="preloaded", lw=1.0, color="#0ea5e9")
    ax.plot(t, data.get("queue", []), label="queue", lw=1.0, color="#dc2626")
    ax.axhline(17, color="#2563eb", ls="--", lw=1, alpha=0.5)
    ax.axhline(25, color="#0ea5e9", ls="--", lw=1, alpha=0.5)
    ax.axhline(3, color="#dc2626", ls="--", lw=1, alpha=0.5)
    ax.set_ylabel("chunks")
    ax.legend(loc="upper right", ncol=3, fontsize=8)
    ax.grid(alpha=0.25)

    ax = axes[3]
    ax.plot(t, data.get("nodes", []), label="nodes", lw=1.1, color="#111827")
    ax.set_ylabel("nodes")
    ax2 = ax.twinx()
    ax2.plot(t, data.get("rss_mb", []), label="RSS MB", lw=1.1, color="#f97316")
    ax2.set_ylabel("RSS (MB)", color="#f97316")
    ax.axhline(2200, color="#111827", ls="--", lw=1, alpha=0.4)
    ax.set_xlabel("simulated seconds")
    ax.grid(alpha=0.25)
    lines1, labels1 = ax.get_legend_handles_labels()
    lines2, labels2 = ax2.get_legend_handles_labels()
    ax.legend(lines1 + lines2, labels1 + labels2, loc="upper right", fontsize=8)

    title = args.title or (
        f"{d.name} | {summary.get('frames', 0)} frames, {summary.get('sim_seconds', 0)/60:.1f} min sim, "
        f"build p95={summary.get('build_ms_p95', 0):.2f} ms, stream p95={summary.get('stream_ms_p95', 0):.2f} ms")
    fig.suptitle(title, fontsize=11)
    fig.tight_layout(rect=(0, 0, 1, 0.97))
    out = Path(args.out) if args.out else d / "curve.png"
    fig.savefig(out, dpi=130)
    print(f"[plot] 写出 {out}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
