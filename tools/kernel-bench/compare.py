# -*- coding: koi8-u -*-
#!/usr/bin/env python3
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
"""Compare two benchmark runs produced by bench.py.

Usage:
    python3 compare.py results/<old> results/<new> [--md out.md]

Prints a per-metric table with median, delta and a verdict.  A change is
called significant only if it is larger than both 3% and the combined
run-to-run spread of the two runs, so noise does not get reported as a win.
"""

from __future__ import annotations

import argparse
import json
import sys
from pathlib import Path


def load(run_dir: Path) -> dict:
    summary = json.loads((run_dir / "summary.json").read_text())
    meta_path = run_dir / "meta.txt"
    meta = meta_path.read_text() if meta_path.exists() else ""
    return {"summary": summary, "meta": meta}


def kernel_of(meta: str) -> str:
    for line in meta.splitlines():
        if line.startswith("Linux "):
            return line.split()[2]
    return "?"


def spread(rec: dict) -> float:
    if not rec["median"]:
        return 0.0
    return (rec["max"] - rec["min"]) / abs(rec["median"])


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("old", type=Path)
    ap.add_argument("new", type=Path)
    ap.add_argument("--md", type=Path, default=None)
    args = ap.parse_args()

    old, new = load(args.old), load(args.new)
    old_recs = {(r["test"], r["metric"]): r for r in old["summary"]["records"]}
    new_recs = {(r["test"], r["metric"]): r for r in new["summary"]["records"]}

    rows = []
    for key in sorted(set(old_recs) | set(new_recs)):
        if key not in old_recs or key not in new_recs:
            rows.append((key, old_recs.get(key), new_recs.get(key), None, "only in one run"))
            continue
        a, b = old_recs[key], new_recs[key]
        if not a["median"]:
            delta = None
        else:
            delta = (b["median"] - a["median"]) / abs(a["median"]) * 100.0
        noise = max(spread(a), spread(b), 0.03)
        if delta is None:
            verdict = "n/a"
        elif abs(delta) <= noise * 100.0:
            verdict = "noise"
        elif (delta > 0) == a["higher_is_better"]:
            verdict = "faster"
        else:
            verdict = "slower"
        rows.append((key, a, b, delta, verdict))

    old_k, new_k = kernel_of(old["meta"]), kernel_of(new["meta"])
    title = f"{old_k} -> {new_k}"
    lines = [f"# Benchmark: {title}", ""]
    lines.append(f"- old: `{args.old}` (kernel {old_k})")
    lines.append(f"- new: `{args.new}` (kernel {new_k})")
    lines.append("")
    lines.append("| test | metric | old median | new median | delta | verdict |")
    lines.append("| --- | --- | ---: | ---: | ---: | --- |")
    for (test, metric), a, b, delta, verdict in rows:
        unit = (b or a)["unit"]
        old_v = f"{a['median']:,.2f}" if a else "-"
        new_v = f"{b['median']:,.2f}" if b else "-"
        d = f"{delta:+.1f}%" if delta is not None else "-"
        lines.append(f"| {test} | {metric} | {old_v} {unit} | {new_v} {unit} | {d} | {verdict} |")

    significant = [r for r in rows if r[4] in ("faster", "slower")]
    lines.append("")
    if significant:
        lines.append("## Significant changes")
        for (test, metric), a, b, delta, verdict in significant:
            lines.append(f"- **{test}/{metric}**: {delta:+.1f}% ({verdict})")
    else:
        lines.append("No change exceeded the noise threshold (3% or run spread).")

    report = "\n".join(lines) + "\n"
    print(report)
    if args.md:
        args.md.write_text(report)
        print(f"written: {args.md}", file=sys.stderr)
    return 0


if __name__ == "__main__":
    sys.exit(main())
