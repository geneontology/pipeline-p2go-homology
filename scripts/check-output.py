#!/usr/bin/env python3
"""Compare a new p2go-homology GAF with the one currently published.

Exits 1 when the new file has lost more than --max-drop of the published
file's annotations, in total or under either orthology reference. The
counts are printed, and written to --report, either way.
"""

import argparse
import gzip
import sys
from collections import Counter

# Human-to-mouse and rat-to-mouse orthology inference.
WATCHED_REFERENCES = ("GO_REF:0000119", "GO_REF:0000096")


def count_annotations(path):
    """Count annotation lines in a gzipped GAF, in total and per watched reference."""
    counts = Counter()
    with gzip.open(path, "rt") as gaf:
        for line in gaf:
            if line.startswith("!") or not line.strip():
                continue
            counts["total"] += 1
            columns = line.split("\t")
            if len(columns) > 5:
                for reference in WATCHED_REFERENCES:
                    if reference in columns[5]:
                        counts[reference] += 1
    return counts


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--new", required=True, help="the GAF this run produced (gzipped)")
    parser.add_argument("--published", required=True, help="the GAF currently published (gzipped)")
    parser.add_argument("--max-drop", type=float, default=0.10, help="largest tolerated loss, as a fraction")
    parser.add_argument("--report", help="also write the comparison to this file")
    args = parser.parse_args()

    new = count_annotations(args.new)
    published = count_annotations(args.published)

    lines = []
    failed = False
    for key in ("total",) + WATCHED_REFERENCES:
        before, after = published[key], new[key]
        if before == 0:
            verdict = "FAIL" if key == "total" or after == 0 else "ok"
            change = "n/a"
        else:
            drop = (before - after) / before
            verdict = "FAIL" if drop > args.max_drop else "ok"
            change = f"{-100 * drop:+.1f}%"
        failed = failed or verdict == "FAIL"
        lines.append(f"{key:<16} published={before:>8} new={after:>8} change={change:>7} {verdict}")
    lines.append(f"largest tolerated loss: {100 * args.max_drop:.0f}%")
    lines.append("RESULT: " + ("FAIL" if failed else "ok"))

    text = "\n".join(lines) + "\n"
    sys.stdout.write(text)
    if args.report:
        with open(args.report, "w") as report:
            report.write(text)
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
