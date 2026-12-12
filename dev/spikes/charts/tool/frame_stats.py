#!/usr/bin/env python3
"""Summarise spike timelines: python3 tool/frame_stats.py build/perf > results.md

UI time   = async "Frame" begin->end on the platform/UI thread (what
            TimelineSummary calls frame build time).
Raster    = "GPURasterizer::Draw" B->E on io.flutter.raster.
"""
import glob, json, os, sys

def pct(v, p):
    return v[min(len(v) - 1, round((len(v) - 1) * p))] if v else float('nan')

def summarize(ui, rs):
    ui = sorted(ui); rs = sorted(rs)
    return {
        'frames': len(ui),
        'ui_p50': pct(ui, .5), 'ui_p90': pct(ui, .9), 'ui_p99': pct(ui, .99), 'ui_worst': ui[-1] if ui else float('nan'),
        'r_p90': pct(rs, .9), 'r_worst': rs[-1] if rs else float('nan'),
        'over16': sum(1 for u in ui if u > 16.67), 'over8': sum(1 for u in ui if u > 8.33),
    }

def stats(path):
    """All frames, plus 'step' (frames begun inside a qv_step span, the ones
    that apply the scenario's change) and 'settle' (every other frame)."""
    ev = json.load(open(path))['traceEvents']
    frames, rasters, steps = [], [], []
    open_async, open_r, open_step = {}, {}, None
    for e in ev:
        n, ph = e.get('name'), e.get('ph')
        if n == 'Frame' and ph in ('b', 'e'):
            k = e.get('id')
            if ph == 'b': open_async[k] = e['ts']
            elif k in open_async:
                b = open_async.pop(k)
                frames.append((b, (e['ts'] - b) / 1000))
        elif n == 'GPURasterizer::Draw' and ph in ('B', 'E'):
            k = e['tid']
            if ph == 'B': open_r[k] = e['ts']
            elif k in open_r:
                b = open_r.pop(k)
                rasters.append((b, (e['ts'] - b) / 1000))
        elif n == 'qv_step' and ph in ('B', 'E'):
            if ph == 'B': open_step = e['ts']
            elif open_step is not None:
                steps.append((open_step, e['ts'])); open_step = None
    frames.sort(); rasters.sort()
    in_step = [any(a <= b <= z for a, z in steps) for b, _ in frames]
    raster_of = [[] for _ in frames]
    fi = -1
    for b, d in rasters:
        while fi + 1 < len(frames) and frames[fi + 1][0] <= b:
            fi += 1
        if fi >= 0:
            raster_of[fi].append(d)
    def pick(want):
        ui = [d for (_, d), s in zip(frames, in_step) if want is None or s == want]
        rs = [r for rl, s in zip(raster_of, in_step) if want is None or s == want for r in rl]
        return summarize(ui, rs)
    out = pick(None)
    if steps:
        out['step'] = pick(True)
        out['settle'] = pick(False)
    return out

def main(d):
    runs = sorted(glob.glob(os.path.join(d, '*_*.json')))
    runs = [r for r in runs if not r.endswith('.timeline.json')]
    traces = ['open', 'hover', 'refresh', 'theme']
    out = {}
    for r in runs:
        m = json.load(open(r))
        name = os.path.basename(r)[:-5]
        row = {k: v for k, v in m.items() if k not in traces}
        for t in traces:
            p = os.path.join(d, f'{name}_{t}.timeline.json')
            if os.path.exists(p):
                row[t] = stats(p)
        out[name] = row
    json.dump(out, sys.stdout, indent=1, default=str)

main(sys.argv[1] if len(sys.argv) > 1 else 'build/perf')
