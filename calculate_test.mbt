///|
let quarterly : @moonfundamentals.Query = {
  ..may,
  policy: "prior_disclosure_day",
  cutoff: "2025-05-01",
  metric: "net_income",
  measure: "QUARTER",
}

///|
let annual : String =
  #|A02,2024-03-31,net_income,YTD,100,g,1,q1,2024-04-15,
  #|A02,2024-06-30,net_income,YTD,250,g,1,q2,2024-07-25,
  #|A02,2024-09-30,net_income,YTD,420,g,1,q3,2024-10-28,
  #|A02,2024-12-31,net_income,YTD,600,g,1,q4,2025-03-25,

///|
test "TTM retains cancelling references and applies late revisions consistently" {
  let changed = "A02,2024-06-30,net_income,YTD,260,g,2,q2r,2025-04-21,"
  guard @moonfundamentals.Ledger::from_csv(
      reports_header + annual + "\n" + changed,
    )
    is Ok(db) else {
    fail("bad fixture")
  }
  let q2 : @moonfundamentals.Query = { ..quarterly, target_period: "2024Q2", }
  assert_true(
    db.lookup({ ..q2, cutoff: "2025-04-21", }) is Ok({ fen: Some(15000N), .. }),
  )
  assert_true(db.lookup(q2) is Ok({ fen: Some(16000N), .. }))
  assert_true(
    db.lookup({ ..q2, target_period: "2024Q3", })
    is Ok({ fen: Some(16000N), .. }),
  )
  guard db.lookup({ ..quarterly, measure: "TTM", }) is Ok(o) else {
    fail("lookup")
  }
  assert_eq(o.period, "2024Q4")
  assert_eq(o.status, "OK_DATE_ONLY")
  assert_true(o.fen == Some(60000N))
  assert_eq(o.available_at, "2025-04-21")
  assert_eq(o.evidence.map(x => x.source.report_id), [
    "q4", "q3", "q3", "q2r", "q2r", "q1", "q1",
  ])
  assert_eq(o.evidence[3].operation, "subtract")
  assert_eq(o.evidence[4].operation, "add")
}

///|
test "a missing quarter invalidates only dependent results" {
  let missing = annual.replace(
    old="2024-06-30,net_income",
    new="2024-06-30,revenue",
  )
  guard @moonfundamentals.Ledger::from_csv(reports_header + missing) is Ok(db) else {
    fail("bad fixture")
  }
  assert_true(db.lookup(quarterly) is Ok({ fen: Some(18000N), .. }))
  assert_true(
    db.lookup({ ..quarterly, measure: "TTM", })
    is Ok({ status: "MISSING_FIELD", fen: None, .. }),
  )
  assert_true(
    db.lookup({ ..quarterly, target_period: "2024Q1", measure: "TTM", })
    is Ok({ status: "GAP_IN_TTM", .. }),
  )
  assert_true(
    db.lookup({ ..quarterly, target_period: "2024Q2", })
    is Ok({ status: "MISSING_FIELD", .. }),
  )
  assert_true(
    db.lookup({ ..quarterly, target_period: "2022Q1", })
    is Ok({ status: "NOT_VISIBLE", .. }),
  )
}

///|
test "reject incompatible cumulative pairs and keep a direct negative quarter" {
  let top = "A02,2024-09-30,net_income,YTD,50,g,1,r,2024-10-28,\n"
  let base = "A02,2024-06-30,net_income,YTD,65,g,1,s,2024-08-01,\n"
  for
    (rows, expected) in [
      (top, "MISSING_PREDECESSOR"),
      (top + base.replace(old=",g,", new=",alt,"), "INCOMPATIBLE_BASIS"),
      (top + base.replace(old="YTD", new="QUARTER"), "INCOMPATIBLE_KIND"),
      (top.replace(old="YTD", new="POINT"), "UNSUPPORTED_KIND"),
    ] {
    guard @moonfundamentals.Ledger::from_csv(reports_header + rows) is Ok(db) else {
      fail("bad fixture")
    }
    guard db.lookup(quarterly) is Ok(o) else { fail("bad query") }
    assert_eq(o.status, expected)
    assert_true(o.fen == None)
  }
  for rows in [top + base, top.replace(old="YTD,50", new="QUARTER,-15")] {
    guard @moonfundamentals.Ledger::from_csv(reports_header + rows) is Ok(db) else {
      fail("bad fixture")
    }
    guard db.lookup(quarterly) is Ok(o) else { fail("bad query") }
    assert_true(o.fen == Some(-1500N))
  }
}

///|
test "point-in-time amounts are read unchanged, blank does not mean zero" {
  for (value, expected) in [("0", Some(0N)), ("", None)] {
    let r = first.replace(old="83000000", new=value)
    guard @moonfundamentals.Ledger::from_csv(reports_header + r) is Ok(db) else {
      fail("bad fixture")
    }
    guard db.lookup(may) is Ok(o) else { fail("bad query") }
    assert_true(o.fen == expected)
  }
}
