#!/usr/bin/env python3
"""Check the native CLI against a trusted Quant Lab teaching checkout (Python 3.10+).

Only data/raw/financials.csv is read as input. The default check imports the
checkout's existing latest_fundamentals function. Use --prepare DIR to write
just the two input CSVs, without importing course code or running MoonBit.
"""

import argparse
import csv
import subprocess
import sys
from collections import defaultdict
from decimal import Decimal, InvalidOperation
from pathlib import Path
from tempfile import TemporaryDirectory

ROOT = Path(__file__).resolve().parents[1]
DAYS = ("2024-03-29", "2024-04-30", "2024-05-31")
# Metric, source kind, requested measure, Quant Lab attribute.
METRICS = (
    ("book_equity", "POINT", "POINT", "book_equity"),
    ("net_income", "QUARTER", "TTM", "net_income_ttm"),
    ("revenue", "QUARTER", "TTM", "revenue_ttm"),
)
# Independent hand checks at the second the A02 correction becomes visible.
# The course function only accepts dates, with a fixed 15:30 decision time.
REVISION = {
    "2024-05-31T16:14:59+08:00": (83_000_000, 4_176_000, 79_140_000),
    "2024-05-31T16:15:00+08:00": (78_000_000, 3_986_000, 78_760_000),
}


def read_reports(quant):
    path = quant / "data/raw/financials.csv"
    grouped = defaultdict(list)
    with path.open(encoding="utf-8-sig", newline="") as src:
        for row in csv.DictReader(src):
            grouped[row["security_id"]].append(row)
    if len(grouped) != 10 or sum(map(len, grouped.values())) != 61 or "A02" not in grouped:
        raise ValueError(f"{path} must contain the 61-report, 10-issuer Quant Lab fixture")
    return grouped


def write_inputs(folder, grouped):
    with (folder / "reports.csv").open("x", encoding="utf-8", newline="") as out:
        writer = csv.writer(out, lineterminator="\n")
        writer.writerow(("issuer_id", "period_end", "metric", "kind", "amount", "basis_id",
                         "revision", "report_id", "published_at", "received_at"))
        for issuer, rows in sorted(grouped.items()):
            for r in rows:
                end, rev = r["period_end"], r["revision"]
                report_id = f"{issuer}-{end[:4]}Q{int(end[5:7]) // 3}-v{rev}"
                # The teaching data combines publication and receipt in one local time.
                at = r["available_at"] + "+08:00"
                for metric, kind, _, _ in METRICS:
                    writer.writerow((issuer, end, metric, kind, r[metric], "lab", rev,
                                     report_id, at, at))

    with (folder / "queries.csv").open("x", encoding="utf-8", newline="") as out:
        writer = csv.writer(out, lineterminator="\n")
        writer.writerow(("query_id", "issuer_id", "target_period", "cutoff",
                         "policy", "metric", "measure"))
        for issuer, rows in sorted(grouped.items()):
            for day in DAYS:
                for metric, _, measure, _ in METRICS:
                    writer.writerow((f"{issuer}-{day}-{metric}", issuer, "latest",
                                     day + "T15:30:00+08:00", "strict", metric, measure))
        for cutoff in REVISION:
            for metric, _, measure, _ in METRICS:
                writer.writerow((f"A02-{cutoff[11:19].replace(':', '')}-{metric}", "A02",
                                 "latest", cutoff, "strict", metric, measure))


def reference(quant, grouped):
    sys.dont_write_bytecode = True
    source = quant / "python"
    if not (source / "quant_lab/factors/panel.py").is_file():
        raise ValueError(f"Missing Quant Lab Python reference under {source}")
    sys.path.insert(0, str(source))
    from quant_lab.factors.panel import latest_fundamentals

    expected = {}
    for issuer, rows in grouped.items():
        for day in DAYS:
            snapshot = latest_fundamentals(rows, day)
            for metric, _, _, attr in METRICS:
                key = f"{issuer}-{day}-{metric}"
                value = getattr(snapshot, attr, None)
                if value is None:
                    raise ValueError(f"{key} is missing from the Quant Lab reference")
                expected[key] = Decimal(str(value))
    for cutoff, amounts in REVISION.items():
        for (metric, *_), amount in zip(METRICS, amounts, strict=True):
            expected[f"A02-{cutoff[11:19].replace(':', '')}-{metric}"] = Decimal(amount)
    return expected


def check_values(path, expected):
    seen = set()
    with path.open(encoding="utf-8-sig", newline="") as stream:
        reader = csv.DictReader(stream)
        if not {"query_id", "status", "amount_yuan"}.issubset(reader.fieldnames or ()):
            raise ValueError(f"{path} lacks query_id, status or amount_yuan")
        for row in reader:
            key = row["query_id"]
            if key not in expected or key in seen:
                raise ValueError(f"Unexpected or duplicate query_id {key!r}")
            seen.add(key)
            if row["status"] != "OK":
                raise ValueError(f"{key} returned {row['status']!r}, expected OK")
            try:
                actual = Decimal(row["amount_yuan"] or "")
            except InvalidOperation as err:
                raise ValueError(f"{key} has invalid amount {row['amount_yuan']!r}") from err
            if not actual.is_finite() or actual != expected[key]:
                raise ValueError(f"{key} returned {actual}, expected {expected[key]} yuan")
    missing = expected.keys() - seen
    if missing:
        raise ValueError(f"Missing queries: {', '.join(sorted(missing))}")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--quant", type=Path, required=True, help="trusted Quant Lab root")
    parser.add_argument("--prepare", type=Path, metavar="DIR",
                        help="only create input CSVs in a new directory")
    args = parser.parse_args()
    quant = args.quant.resolve(strict=True)
    grouped = read_reports(quant)
    if args.prepare is not None:
        args.prepare.mkdir(parents=True, exist_ok=False)
        write_inputs(args.prepare, grouped)
        print(f"Wrote reports.csv and queries.csv to {args.prepare}")
        return

    expected = reference(quant, grouped)
    with TemporaryDirectory(prefix="quant-check-") as temp:
        folder = Path(temp).resolve()
        write_inputs(folder, grouped)
        out = folder / "result"
        subprocess.run([
            "moon", "run", "src/cmd/main", "--target", "native", "--", "reconstruct",
            "--reports", str(folder / "reports.csv"), "--queries", str(folder / "queries.csv"),
            "--out", str(out), "--strict",
        ], cwd=ROOT, check=True)
        check_values(out / "values.csv", expected)
    print(f"PASS: {len(expected)} amounts (90 Quant Lab snapshot values + 6 A02 revision checks)")


if __name__ == "__main__":
    try:
        main()
    except (OSError, ImportError, KeyError, ValueError, subprocess.CalledProcessError) as err:
        sys.exit(f"check_quant: {err}")
