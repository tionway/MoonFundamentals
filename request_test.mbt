///|
test "policy and the measure are part of the query contract" {
  let q : @moonfundamentals.Query = {
    query_id: "a",
    issuer_id: "000001.SZ",
    target_period: "2024Q1",
    cutoff: "2024-04-30",
    policy: "prior_disclosure_day",
    metric: "net_income",
    measure: "QUARTER",
  }
  assert_true(q.validate() is Ok(_))
  assert_eq(q.period_end(), Some("2024-03-31"))
  assert_eq(@moonfundamentals.reporting_quarter("2024-03-31"), Some("2024Q1"))
  assert_eq(@moonfundamentals.reporting_quarter("2024-03-30"), None)
  let invalid : Array[@moonfundamentals.Query] = [
    { ..q, policy: "strict", },
    { ..q, policy: "auto", },
    { ..q, cutoff: "2024-02-30", },
    { ..q, metric: "book_equity", },
    { ..q, metric: "n_income", },
    { ..q, measure: "POINT", },
    { ..q, target_period: "2023Q5", },
    { ..q, issuer_id: "", },
    { ..q, query_id: "=1+2", },
  ]
  for request in invalid {
    assert_true(request.validate() is Err(_))
  }
}
