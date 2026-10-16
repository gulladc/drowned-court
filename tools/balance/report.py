#!/usr/bin/env python3
"""Summarize bot results.  python3 tools/balance/report.py balance/baseline_skill0.7.jsonl [more.jsonl ...]
Groups by label (run_batch.py --label) or else pact policy; prints win rate, deaths by room, run time, damage per
room, final stand rate, ability casts per run and Blood: average during fights, and flush% = share of fight time with
enough Blood for the dearest ability."""
import json
import statistics as st
import sys
from collections import defaultdict


def load(paths):
    rows = []
    for p in paths:
        for line in open(p):
            if line.strip():
                rows.append(json.loads(line))
    return rows


def summarize(rows, key):
    groups = defaultdict(list)
    for r in rows:
        groups[key(r)].append(r)
    out = []
    for k, rs in groups.items():
        ok = [r for r in rs if r.get("outcome") in ("victory", "death", "unmoored", "timeout")]
        n = len(ok)
        if not n:
            continue
        wins = sum(r["outcome"] == "victory" for r in ok)
        stands = [r for r in ok if r.get("stand")]
        death_room = defaultdict(int)
        for r in ok:
            if r["outcome"] != "victory":
                death_room[r["room"]] += 1
        dmg = defaultdict(list)
        for r in ok:
            for room in "12345":
                dmg[room].append(r["dmg_by_room"].get(room, 0.0))
        out.append({
            "key": k, "n": n, "win": wins / n, "stand_rate": len(stands) / n,
            "dead_room": dict(sorted(death_room.items())), "time": st.mean(r["time"] for r in ok),
            "dmg": {room: st.mean(v) for room, v in dmg.items()},
            "sanity_min": st.mean(r["sanity_min"] for r in ok),
            "unmoored": sum(r["outcome"] == "unmoored" for r in ok),
            "casts": st.mean(sum((r.get("abilities_used") or {}).values()) for r in ok),
            "blood_avg": st.mean(r.get("blood_avg", 0.0) for r in ok),
            "flush": st.mean(r.get("blood_flush_pct", 0.0) for r in ok),
        })
    return sorted(out, key=lambda o: -o["win"])


def main():
    rows = load(sys.argv[1:])
    def base(r):
        return r.get("label") or str(r.get("policy"))
    key = base if len({r.get("skill") for r in rows}) == 1 else (lambda r: f"{base(r)}@{r.get('skill')}")
    print(f"{'group':26} {'n':>3} {'win%':>5} {'stand%':>6} {'time':>5} {'sanMin':>6} {'casts':>5} {'blood':>5} "
          f"{'flush%':>6}  dmg r1..r5           deaths by room")
    for s in summarize(rows, key):
        d = " ".join(f"{s['dmg'][r]:3.0f}" for r in "12345")
        print(f"{s['key']:26} {s['n']:3d} {s['win']*100:5.0f} {s['stand_rate']*100:6.0f} {s['time']:5.0f} "
              f"{s['sanity_min']:6.0f} {s['casts']:5.1f} {s['blood_avg']:5.0f} {s['flush']:6.0f}  {d}   {s['dead_room']}")


main()
