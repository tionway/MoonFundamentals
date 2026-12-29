///|
test "options can be supplied in any order" {
  let opts = parse_args([
    "reconstruct", "--strict", "--out", "new folder", "--queries", "queries.csv",
    "--reports", "reports.csv",
  ])
  assert_eq(opts.out, "new folder")
  assert_eq(opts.reports, "reports.csv")
  assert_eq(opts.queries, "queries.csv")
  assert_true(opts.strict)
}

///|
test "missing, unexpected and duplicate options are rejected" {
  let args = ["reconstruct", "--reports", "r", "--queries", "q", "--out", "o"]
  assert_false(parse_args(args[:]).strict)
  for tail in [["--strict", "--strict"], ["--out", "other"], ["--extra"]] {
    let invalid = args + tail
    @test.assert_raise(() => parse_args(invalid[:]))
  }
  @test.assert_raise(() => parse_args(args[:6]))
  @test.assert_raise(() => parse_args(args[:5]))
  @test.assert_raise(() => parse_args(["reconstruct", "--out", "--strict"]))
}

///|
async test "inputs accept a UTF-8 BOM and reject invalid bytes" {
  let dir = @fs.tmpdir(prefix="moonfundamentals-input")
  defer @fs.remove(dir, recursive=true)
  let path = "\{dir}/reports.csv"
  @fs.write_binary(path, @utf8.encode("财报\r\n", bom=true))
  assert_eq(read_csv(path), "财报\r\n")
  @fs.write_binary(path, b"\xff")
  @test.assert_raise_async(() => read_csv(path))
}

///|
async test "output is published as a new directory and cannot be overwritten" {
  let dir = @fs.tmpdir(prefix="moonfundamentals-output")
  defer @fs.remove(dir, recursive=true)
  let out = "\{dir}/export"
  let data : @lib.Exports = {
    values: "v\n",
    evidence: "e\n",
    diagnostics: "d\n",
    manifest: "{}\n",
    failures: 0,
  }
  publish(out, data)
  assert_eq(@fs.read_text("\{out}/values.csv"), data.values)
  assert_eq(@fs.read_text("\{out}/evidence.csv"), data.evidence)
  assert_eq(@fs.read_text("\{out}/diagnostics.csv"), data.diagnostics)
  assert_eq(@fs.read_text("\{out}/manifest.json"), data.manifest)
  @fs.write_text("\{out}/values.csv", "keep")
  @test.assert_raise_async(() => publish(out, data))
  assert_eq(@fs.read_text("\{out}/values.csv"), "keep")
  assert_eq(@fs.readdir(dir, include_hidden=true).length(), 1)
}
