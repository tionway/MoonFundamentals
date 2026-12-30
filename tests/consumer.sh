#!/bin/sh
# Use only the archive contents and a new local workspace, without credentials.
set -eu
cd "$(dirname "$0")/.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
moon package
unzip -q _build/publish/tionway-moonfundamentals-0.1.0.zip -d "$tmp/library"
# Match the packaged interfaces against the exact ones under test.
for path in src/pkg.generated.mbti src/cmd/main/pkg.generated.mbti; do
  cmp "$path" "$tmp/library/$path"
done
cd "$tmp"
test -s library/src/moon.pkg
test -s library/src/cmd/main/moon.pkg
test ! -e library/moon.pkg
test ! -e library/cmd
cmp library/README.mbt.md library/src/README.mbt.md
test -s library/examples/moutai/reports.csv
test -s library/README.mbt.md
test -s library/LICENSE
test ! -e library/_build
test ! -e library/.git
mkdir consumer
cat >consumer/moon.mod <<'MOD'
name = "offline/consumer"
version = "0.1.0"
import {
  "tionway/moonfundamentals@0.1.0",
}
MOD
cat >consumer/moon.pkg <<'PKG'
import {
  "tionway/moonfundamentals" @fund,
} for "test"
PKG
cat >consumer/consumer_test.mbt <<'MBT'
///|
test "import the published surface of the packaged source" {
  let reports =
    #|issuer_id,period_end,metric,kind,amount,basis_id,revision,report_id,published_at,received_at
    #|ZZ,2025-03-31,net_income,YTD,4.11,base,1,r1,2025-04-10,
    #|ZZ,2025-06-30,net_income,YTD,3,base,1,r2,2025-08-10,
  let request : @fund.Query = {
    query_id:"case1", issuer_id:"ZZ",target_period:"latest",cutoff:"2025-08-11",
    policy:"prior_disclosure_day", metric:"net_income",measure:"QUARTER",
  }
  guard @fund.Ledger::from_csv(reports) is Ok(db) else { fail("load") }
  guard db.lookup(request) is Ok(observation) else { fail("lookup") }
  assert_true(observation.fen == Some(-111N))
  assert_eq(observation.evidence[1].source.report_id,"r1")
  guard @fund.reconstruct(reports, @fund.queries_to_csv([request])) is Ok(data) else { fail("batch") }
  assert_true(data.values.contains("-1.11,OK_DATE_ONLY"))
}
MBT
moon work init library consumer
cd consumer
moon test --target wasm-gc -p offline/consumer
echo "PASS: independent consumer imported the packaged public API"
