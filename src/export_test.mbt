///|
test "mixed batch has one row per query and traceable diagnostics" {
  let header = "query_id,issuer_id,target_period,cutoff,policy,metric,measure\n"
  let good = "ok,A02,2024Q2,2025-05-01,prior_disclosure_day,net_income,QUARTER\n"
  let bad = "absent,A02,2025Q1,2025-05-01,prior_disclosure_day,revenue,QUARTER\n"
  let reports = reports_header + annual
  guard @moonfundamentals.reconstruct(reports, header + good + bad) is Ok(batch) else {
    fail("export failed")
  }
  guard @moonfundamentals.reconstruct(reports, header + bad + good) is Ok(again) else {
    fail("query permutation")
  }
  assert_eq(batch.values, again.values)
  assert_eq(batch.evidence, again.evidence)
  assert_eq(batch.manifest, again.manifest)
  assert_eq(batch.diagnostics, again.diagnostics)
  assert_eq(batch.failures, 1)
  assert_true(batch.values.contains("2024Q2,150.00,OK_DATE_ONLY,2024-07-25\n"))
  assert_true(batch.values.contains("2025Q1,,NOT_VISIBLE,\n"))
  assert_true(
    batch.diagnostics.contains("absent,A02,revenue,2025Q1,NOT_VISIBLE"),
  )
  assert_true(
    batch.evidence.contains("ok,2024Q2,subtract,q1,2024Q1,1,YTD,g,100.00"),
  )
  assert_true(batch.manifest.contains("\"queries\":2"))
  assert_true(
    @moonfundamentals.reconstruct(reports, header + good + good) is Err(_),
  )
  assert_true(@moonfundamentals.reconstruct("bad", header + good) is Err(_))
}

///|
test "publication-only history never exposes a future receipt timestamp" {
  let input = reports_header + next
  let queries = @moonfundamentals.queries_to_csv([
    { ..may, policy: "published", },
    {
      ..may,
      query_id: "day",
      policy: "prior_disclosure_day",
      cutoff: "2024-06-01",
    },
  ])
  let changed = input.replace(old="2024-05-31T16:15", new="2024-06-20T22:00")
  guard @moonfundamentals.reconstruct(input, queries) is Ok(a) else {
    fail("first replay")
  }
  guard @moonfundamentals.reconstruct(changed, queries) is Ok(b) else {
    fail("second replay")
  }
  assert_eq(a.failures, 0)
  assert_eq(a.values, b.values)
  assert_eq(a.evidence, b.evidence)
  assert_false(a.evidence.contains("16:15"))
  assert_true(a.evidence.contains("78000000.00"))
}
