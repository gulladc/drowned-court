#!/usr/bin/env python3
"""Run many bot runs in parallel and append results to a CSV/JSONL file.
  python3 tools/balance/run_batch.py --runs 40 --pact none --skill 0.7 --out balance/baseline.jsonl [--jobs 2]
  python3 tools/balance/run_batch.py --runs 20 --pact all --skill 0.7 --out balance/pacts.jsonl   (each pact x runs)
Env GODOT overrides the Godot binary path."""
import argparse
import json
import os
import subprocess
import sys
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
GODOT = os.environ.get("GODOT", "/home/claude/godot-bin/x/Godot_v4.3-stable_linux.x86_64")


def run_one(job):
    pact, skill, seed, extra = job
    cmd = [GODOT, "--headless", "--path", str(ROOT), "--fixed-fps", "60", "-s", "tools/balance/bot.gd", "--",
           f"seed={seed}", f"pact={pact}", f"skill={skill}", "max=1500"] + extra
    try:
        out = subprocess.run(cmd, capture_output=True, text=True, timeout=400).stdout
    except subprocess.TimeoutExpired:
        return {"seed": seed, "policy": pact, "skill": skill, "outcome": "hang"}
    for line in out.splitlines():
        if line.startswith("RESULT "):
            return json.loads(line[7:])
    return {"seed": seed, "policy": pact, "skill": skill, "outcome": "error"}


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--runs", type=int, default=20)
    ap.add_argument("--pact", default="none", help="none | random | all | a pact id")
    ap.add_argument("--skill", type=float, default=0.7)
    ap.add_argument("--seed0", type=int, default=1)
    ap.add_argument("--jobs", type=int, default=2)
    ap.add_argument("--out", required=True)
    ap.add_argument("--extra", nargs="*", default=[], help="extra key=value args for the bot, e.g. start=boss")
    a = ap.parse_args()
    pacts = [a.pact]
    if a.pact == "all":
        pacts = ["none"] + sorted(p.stem for p in (ROOT / "data" / "pacts").glob("*.json"))
    jobs = [(p, a.skill, a.seed0 + i, a.extra) for p in pacts for i in range(a.runs)]
    out = Path(a.out)
    out.parent.mkdir(parents=True, exist_ok=True)
    done = 0
    with ThreadPoolExecutor(a.jobs) as ex, out.open("a") as f:
        for res in ex.map(run_one, jobs):
            f.write(json.dumps(res) + "\n")
            f.flush()
            done += 1
            if done % 10 == 0:
                print(f"{done}/{len(jobs)}", file=sys.stderr)


main()
