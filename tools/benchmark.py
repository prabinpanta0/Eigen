#!/usr/bin/env python3
"""Benchmark leaderboard: invert a fixed well-conditioned 6x6 matrix
N times in every client (CLI invocations, process startup included)
and rank by total wall time.

Usage: python3 tools/benchmark.py [--runs N] [--clients a,b,c]
Client binaries are built with `nix build .#eigen-<lang>` into the
same cache layout as tools/differential.py.
"""
import argparse
import importlib.util
import subprocess
import sys
import time

spec = importlib.util.spec_from_file_location(
    "differential", __file__.rsplit("/", 1)[0] + "/differential.py")
diff = importlib.util.module_from_spec(spec)
spec.loader.exec_module(diff)

M6 = [
    [10, 1, 2, 0, 1, 3],
    [2, 11, 1, 3, 0, 1],
    [1, 2, 12, 1, 2, 0],
    [0, 3, 1, 13, 2, 1],
    [2, 0, 1, 2, 14, 3],
    [1, 1, 0, 3, 2, 15],
]


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--runs", type=int, default=50)
    ap.add_argument("--clients", default=",".join(diff.CLIENTS))
    args = ap.parse_args()
    wanted = [c.strip() for c in args.clients.split(",") if c.strip()]
    bins = diff.build_clients(wanted)
    lit = diff.literal(M6)

    results = []
    for name in wanted:
        binary = bins[name]
        if name == "python":
            cmd = [binary, f"inv({diff.bracket(M6)})"]
        else:
            cmd = [binary, "inverse", lit]
        # Warm-up (also catches build/exec errors early).
        subprocess.run(cmd, capture_output=True, timeout=120)
        start = time.perf_counter()
        for _ in range(args.runs):
            subprocess.run(cmd, capture_output=True, timeout=120)
        elapsed = time.perf_counter() - start
        results.append((elapsed, name))
        print(f"{name:10s} {elapsed:7.2f}s total  {elapsed * 1000 / args.runs:8.1f} ms/run",
              file=sys.stderr)

    results.sort()
    print(f"\nLeaderboard: inverse 6x6, {args.runs} CLI invocations each "
          "(process startup included)\n")
    print("| Rank | Client | Total | Per run |")
    print("|-----:|--------|------:|--------:|")
    for rank, (elapsed, name) in enumerate(results, 1):
        print(f"| {rank} | {name} | {elapsed:.2f}s | {elapsed * 1000 / args.runs:.1f} ms |")
    return 0


if __name__ == "__main__":
    sys.exit(main())
