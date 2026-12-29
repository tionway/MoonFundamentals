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

///|
test "Q2 through next Q1 TTM uses the prior Q1 as a fifth input period" {
  let fresh = "\nA02,2025-03-31,net_income,YTD,55,g,1,new,2025-04-23,"
  let target : @moonfundamentals.Query = { ..quarterly, measure: "TTM", }
  guard @moonfundamentals.Ledger::from_csv(reports_header + annual + fresh)
    is Ok(db) else {
    fail("bad fixture")
  }
  guard db.lookup(target) is Ok(o) else { fail("bad query") }
  assert_true(o.fen == Some(55500N))
  assert_eq(o.period, "2025Q1")
  assert_eq(o.evidence.map(x => x.source.report_id), [
    "new", "q4", "q3", "q3", "q2", "q2", "q1",
  ])
  let changed = fresh.replace(old="55,g", new="55,other")
  guard @moonfundamentals.Ledger::from_csv(reports_header + annual + changed)
    is Ok(other) else {
    fail("bad fixture")
  }
  assert_true(
    other.lookup(target) is Ok({ status: "INCOMPATIBLE_BASIS", fen: None, .. }),
  )
}

///|
test "unknown time of the preceding operand blocks a difference" {
  let data =
    #|A02,2024-03-31,net_income,YTD,12,b,1,r1,2024-04-01T12:00:00+08:00,
    #|A02,2024-06-30,net_income,YTD,15,b,1,r2,2024-07-30T12:00:00+08:00,2024-07-30T12:00:01+08:00
  let q : @moonfundamentals.Query = {
    ..quarterly,
    policy: "strict",
    cutoff: "2024-08-01T00:00:00+08:00",
  }
  guard @moonfundamentals.Ledger::from_csv(reports_header + data) is Ok(db) else {
    fail("bad fixture")
  }
  assert_true(db.lookup(q) is Ok({ status: "UNKNOWN_TIME", fen: None, .. }))
  assert_true(
    db.lookup({ ..q, policy: "published", }) is Ok({ fen: Some(300N), .. }),
  )
  assert_true(
    db.lookup({ ..q, issuer_id: "absent", })
    is Ok({ status: "NOT_VISIBLE", .. }),
  )
  assert_true(db.lookup({ ..q, query_id: "!", }) is Err(_))
  assert_true(db.source({ ..q, policy: "unknown", }) is Err(_))
}

///|
test "the first possible report cannot create a four-quarter history" {
  let data = "A02,0001-03-31,net_income,YTD,1,g,1,old,0001-04-01,"
  guard @moonfundamentals.Ledger::from_csv(reports_header + data) is Ok(db) else {
    fail("bad fixture")
  }
  assert_true(
    db.lookup({ ..quarterly, measure: "TTM", })
    is Ok({ status: "GAP_IN_TTM", .. }),
  )
}
