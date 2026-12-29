///|
test "CSV queries round trip without changing IDs or intent" {
  let header = "query_id,issuer_id,target_period,cutoff,policy,metric,measure\n"
  let row = "101,000001.SZ,latest,2024-03-31T12:12:00+08:00,strict,book_equity,POINT\n"
  let valid = header + row
  guard @moonfundamentals.queries_from_csv(valid) is Ok(batch) else {
    fail("valid CSV rejected")
  }
  assert_eq(@moonfundamentals.queries_to_csv(batch), valid)
  for
    invalid in [
      header,
      "",
      row,
      valid + row,
      valid + "short",
      valid + "bad,\"",
      header + "x,c,latest,2024-04-31,prior_disclosure_day,revenue,QUARTER",
    ] {
    assert_true(@moonfundamentals.queries_from_csv(invalid) is Err(_))
  }
}
