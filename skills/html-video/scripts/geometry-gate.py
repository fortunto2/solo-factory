#!/usr/bin/env python3
"""Fail on any layout finding in a `hyperframes check` report, whatever its severity.

`check` already measures boxes (overlap, out of canvas, safe zones), but it files a
text leaving the canvas as `info` and a half-faded overlap as `info` or `warning`,
so a plain run passes. `--strict` fails on those, and also on style advice
(`timeline_track_too_dense`). This gate fails on geometry only.

Usage: geometry-gate.py [report.json]   (default: newest report under
.hyperframes/artifacts/checks/ in the current directory). Run the check first with
`--at-transitions`: the default 9 midpoint samples miss a 0.15 s overlap.
Exit 0 = no layout finding, 1 = findings printed, 2 = no report.
"""

import glob
import json
import os
import sys


def findings(node, out):
    if isinstance(node, dict):
        if "code" in node and "severity" in node:
            out.add(
                (
                    node.get("time"),
                    node["code"],
                    node["severity"],
                    node.get("selector", ""),
                    node.get("message", ""),
                )
            )
        for value in node.values():
            findings(value, out)
    elif isinstance(node, list):
        for value in node:
            findings(value, out)
    return out


def main() -> int:
    if len(sys.argv) > 1:
        path = sys.argv[1]
    else:
        reports = glob.glob(".hyperframes/artifacts/checks/*.json")
        if not reports:
            print(
                "geometry-gate: no check report; run `hyperframes check --at-transitions` first"
            )
            return 2
        path = max(reports, key=os.path.getmtime)
    with open(path) as f:
        report = json.load(f)
    hits = sorted(
        findings(report.get("layout", {}), set()), key=lambda h: (h[0] or 0, h[1])
    )
    for t, code, severity, selector, message in hits:
        print(
            f"{t if t is not None else '-':>6}s  {code} [{severity}]  {selector}  {message}"
        )
    print(f"geometry-gate: {len(hits)} layout finding(s) in {os.path.basename(path)}")
    return 1 if hits else 0


if __name__ == "__main__":
    sys.exit(main())
