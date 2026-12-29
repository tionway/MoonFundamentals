#!/usr/bin/env python3
"""Use known single-quarter amounts to check YTD reconstruction in a native CLI."""

import argparse
import csv
import random
import subprocess
import sys
from decimal import Decimal, InvalidOperation
from pathlib import Path
from tempfile import TemporaryDirectory

SEED = 20240531
REPORTS = "issuer_id,period_end,metric,kind,amount,basis_id,revision,report_id,published_at,received_at"
QUERIES = "query_id,issuer_id,target_period,cutoff,policy,metric,measure"
BEFORE = "2025-04-09T11:59:59+08:00"
AFTER = "2025-04-09T12:00:00+08:00"


def yuan(fen):
    whole, fraction = divmod(abs(fen), 100)
    return f"{'-' if fen < 0 else ''}{whole}.{fraction:02d}"


def generate(rng):
    base, updates, queries, answers = [], [], [], {}
    for issuer in ("001", "002", "003"):
        for metric in ("revenue", "net_income", "adjusted_parent_profit"):
            original = [rng.randrange(-10**9, 10**10) for _ in range(12)]
            if metric == "revenue":
                original = list(map(abs, original))
                original[4:6] = [2**53 + 1, 1]
            else:
                original[1:4] = [-1, 0, -(2**70 + 1)]

            # Only 2023 Q4 changes, so all following YTD inputs stay identical.
            revised = original.copy()
            revised[7] += rng.randrange(1, 10**7)
            for i in range(12):
                year, q = 2022 + i // 4, i % 4
                period = f"{year}Q{q + 1}"
                end = f"{year}-" + ("03-31", "06-30", "09-30", "12-31")[q]
                date = f"{year + (q == 3)}-" + ("04", "07", "10", "03")[q] + "-20"
                row = (issuer, end, metric, "YTD")
                ytd = sum(original[i - q:i + 1])
                base.append((*row, yuan(ytd), "group", 1, f"{issuer}-{period}-1",
                             date + "T08:00:00+08:00", date + "T08:01:00+08:00"))
                if i == 7:
                    updates.append((*row, yuan(sum(revised[4:8])), "group", 2,
                                    f"{issuer}-{period}-2", "2025-04-09T10:00:00+08:00", AFTER))

                # Expected values come directly from the latent quarters, never from YTD.
                for cutoff, truth in ((BEFORE, original), (AFTER, revised)):
                    for measure, width in (("QUARTER", 1), ("TTM", 4)):
                        if i + 1 < width:
                            continue
                        version = "before" if cutoff == BEFORE else "after"
                        key = f"{version}-{issuer}-{period}-{metric}-{measure}"
                        queries.append((key, issuer, period, cutoff, "strict", metric, measure))
                        answers[key] = yuan(sum(truth[i + 1 - width:i + 1]))
    return base, updates, queries, answers


def run(binary, reports, queries, answers):
    pending = {row[0]: answers[row[0]] for row in queries}
    with TemporaryDirectory(prefix="pit-differential-") as temp:
        folder = Path(temp)
        for name, header, rows in (("reports", REPORTS, reports), ("queries", QUERIES, queries)):
            with (folder / f"{name}.csv").open("w", encoding="utf-8", newline="") as stream:
                stream.write(header + "\n")
                csv.writer(stream, lineterminator="\n").writerows(rows)
        subprocess.run([str(binary), "reconstruct", "--reports", "reports.csv",
                        "--queries", "queries.csv", "--out", "result", "--strict"],
                       cwd=folder, check=True)
        with (folder / "result/values.csv").open(encoding="utf-8", newline="") as stream:
            for row in csv.DictReader(stream):
                key = row["query_id"]
                if key not in pending:
                    raise ValueError(f"unexpected or repeated query {key!r}")
                expected = pending.pop(key)
                try:
                    actual = Decimal(row["amount_yuan"] or "")
                except InvalidOperation as err:
                    raise ValueError(f"{key}: expected {expected}, got {row}") from err
                if row["status"] != "OK" or not actual.is_finite() or actual != Decimal(expected):
                    raise ValueError(f"{key}: expected OK {expected}, got {row}")
        if pending:
            raise ValueError(f"{len(pending)} missing answers, e.g. {next(iter(pending))}")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--binary", type=Path, required=True, help="compiled native CLI")
    binary = parser.parse_args().binary.resolve(strict=True)
    rng = random.Random(SEED)
    base, updates, queries, answers = generate(rng)
    old = [q for q in queries if q[3] == BEFORE]
    run(binary, base, old, answers)
    combined = base + updates
    rng.shuffle(combined)
    rng.shuffle(queries)
    run(binary, combined, queries, answers)
    print(f"PASS: seed {SEED}, {len(old)} original + {len(queries)} shuffled revision checks")


if __name__ == "__main__":
    try:
        main()
    except (KeyError, ValueError, OSError, subprocess.CalledProcessError) as err:
        sys.exit(f"differential (seed {SEED}): {err}")
