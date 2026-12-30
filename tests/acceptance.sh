#!/bin/sh
# Offline check from the repository root. Only generated temporary files are removed.
set -eu
cd "$(dirname "$0")/.."
export LC_ALL=C
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
# A successful moon test exit alone does not catch missing documentation tests.
cmp README.mbt.md src/README.mbt.md
moon test --target native --outline > "$tmp/outline"
if [ "$(grep -c ' README[.]mbt[.]md:' "$tmp/outline")" -lt 2 ]; then
  echo "Expected both README tests in the core package" >&2
  exit 1
fi
moon build --target native --release --deny-warn
bin=_build/native/release/build/cmd/main/main.exe
"$bin" --help >/dev/null
for case_name in moutai east replay; do
  src=examples/$case_name
  dest=$tmp/$case_name
  "$bin" reconstruct --reports "$src/reports.csv" --queries "$src/queries.csv" --out "$dest"
  # These three projected columns contain only safe ASCII IDs, decimals and status codes.
  cut -d, -f1,9,10 "$dest/values.csv" | sort > "$tmp/actual"
  sort "$src/expected.csv" > "$tmp/expected"
  diff -u "$tmp/expected" "$tmp/actual"
  test -s "$dest/evidence.csv" && test -s "$dest/manifest.json" || exit 1
  failures=0
  if [ "$case_name" = replay ]; then failures=3; fi
  test "$(wc -l < "$dest/diagnostics.csv")" -eq $((failures + 1))
  grep -q "\"failures\":$failures" "$dest/manifest.json"
done
grep -q '^before,2023Q3,subtract,east-2023Q2-v1,' "$tmp/east/evidence.csv"
grep -q '^after,2023Q3,subtract,east-2023Q2-v2,' "$tmp/east/evidence.csv"
grep -q '^gap,' "$tmp/replay/diagnostics.csv"
test "$(grep -c '^ttm,' "$tmp/moutai/evidence.csv")" -eq 7

expect_exit() {
  expected=$1
  shift
  code=0
  "$bin" reconstruct "$@" > "$tmp/out" 2> "$tmp/error" || code=$?
  if [ "$expected" -ne "$code" ]; then
    cat "$tmp/error" >&2
    echo "expected exit $expected, got $code" >&2
    exit 1
  fi
  test -s "$tmp/error"
}
expect_exit 1 --reports examples/replay/reports.csv --queries examples/replay/queries.csv --out "$tmp/strict" --strict
diff -r "$tmp/replay" "$tmp/strict"
expect_exit 2 --reports examples/east/reports.csv --queries examples/east/queries.csv --out "$tmp/strict"
diff -r "$tmp/replay" "$tmp/strict"
printf 'wrong,header\n' > "$tmp/bad"
expect_exit 2 --reports "$tmp/bad" --queries examples/replay/queries.csv --out "$tmp/malformed"
test ! -e "$tmp/malformed"
printf '\377' > "$tmp/bad"
expect_exit 2 --reports examples/replay/reports.csv --queries "$tmp/bad" --out "$tmp/broken"
test ! -e "$tmp/broken"
echo 'PASS: 14 queries, 3 expected refusals, evidence, strict mode, output protection, malformed inputs'
