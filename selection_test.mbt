///|
let reports_header = "issuer_id,period_end,metric,kind,amount,basis_id,revision,report_id,published_at,received_at\n"

///|
let may : @moonfundamentals.Query = {
  query_id: "may",
  issuer_id: "A02",
  target_period: "latest",
  cutoff: "2024-05-31T15:30:00+08:00",
  policy: "strict",
  metric: "book_equity",
  measure: "POINT",
}

///|
let first = "A02,2024-03-31,book_equity,POINT,83000000,main,1,f1,2024-04-26T08:30:00+08:00,2024-04-26T08:31:00+08:00\n"

///|
let next = "A02,2024-03-31,book_equity,POINT,78000000,main,2,f2,2024-05-31T15:00:00+08:00,2024-05-31T16:15:00+08:00\n"

///|
test "visibility, exact receipt equality, duplicates and report period ordering" {
  let old = "A02,2023-12-31,book_equity,POINT,1,main,5,late,2024-05-31T15:10:00+08:00,2024-05-31T15:15:00+08:00\n"
  for rows in [old + first + next, next + first + first + old] {
    guard @moonfundamentals.Ledger::from_csv(reports_header + rows) is Ok(db) else {
      fail("bad fixture")
    }
    assert_eq(db.report_count(), 3)
    assert_true(db.source(may) is Ok({ report_id: "f1", fen: 8300000000N, .. }))
    assert_true(
      db.source({ ..may, policy: "published", }) is Ok({ report_id: "f2", .. }),
    )
    assert_true(
      db.source({ ..may, cutoff: "2024-05-31T16:15:00+08:00", })
      is Ok({ report_id: "f2", .. }),
    )
    assert_true(
      db.source({ ..may, target_period: "2023Q4", })
      is Ok({ report_id: "late", .. }),
    )
    assert_true(db.source({ ..may, issuer_id: "none", }) is Err("NOT_VISIBLE"))
  }
}

///|
test "ambiguous version blocks just the visible winning period" {
  let clash = next.replace(old="78000000", new="90000000")
  for conflict in [clash, clash.replace(old="f2", new="other")] {
    guard @moonfundamentals.Ledger::from_csv(
        reports_header + conflict + first + next,
      )
      is Ok(db) else {
      fail("bad fixture")
    }
    assert_true(db.source(may) is Ok(_))
    assert_true(
      db.source({ ..may, policy: "published", }) is Err("AMBIGUOUS_REVISION"),
    )
  }
}

///|
test "partial evidence cannot silently select the old value" {
  let partial = "A02,2024-03-31,revenue,YTD,100,main,2,f2,2024-05-31,\n"
  guard @moonfundamentals.Ledger::from_csv(reports_header + first + partial)
    is Ok(db) else {
    fail("bad fixture")
  }
  assert_true(db.source(may) is Err("UNKNOWN_TIME"))
  assert_true(db.source({ ..may, policy: "published", }) is Err("UNKNOWN_TIME"))
  assert_true(
    db.source({ ..may, policy: "prior_disclosure_day", cutoff: "2024-05-31", })
    is Ok({ report_id: "f1", .. }),
  )
  assert_true(
    db.source({ ..may, policy: "prior_disclosure_day", cutoff: "2024-06-01", })
    is Err("MISSING_FIELD"),
  )
}

///|
test "report validation rejects malformed amounts, dates, identifiers and metadata" {
  for
    bad in [
      first.replace(old="83000000", new="8.003"),
      first.replace(old="2024-03-31", new="2024-03-30"),
      first.replace(old="2024-04-26T08:30:00+08:00", new="2024-01-01"),
      first.replace(old="POINT", new="RATE"),
      first.replace(old="book_equity", new="EPS"),
      first.replace(old="main", new=""),
      first.replace(old=",1,", new=",0,"),
      first + next.replace(old="f2", new="f1"),
    ] {
    assert_true(
      @moonfundamentals.Ledger::from_csv(reports_header + bad) is Err(_),
    )
  }
}

///|
test "invalid timestamps are structural errors, missing receipt is an observation error" {
  for
    bad in [
      first.replace(old="08:30:00+08:00", new="08:30:00"),
      first.replace(old="08:31:00", new="08:90:00"),
    ] {
    assert_true(
      @moonfundamentals.Ledger::from_csv(reports_header + bad) is Err(_),
    )
  }
  let missing = first
    .replace(old="2024-04-26T08:31:00+08:00", new="")
    .replace(old="f1", new="alternate")
  for rows in [first + missing, missing + first] {
    guard @moonfundamentals.Ledger::from_csv(reports_header + rows) is Ok(db) else {
      fail("bad fixture")
    }
    assert_true(db.source(may) is Err("UNKNOWN_TIME"))
  }
}

///|
test "lower revision arriving after the correction does not overwrite it" {
  let late = first.replace(old="2024-04-26T08:31", new="2024-06-01T08:31")
  guard @moonfundamentals.Ledger::from_csv(reports_header + next + late)
    is Ok(db) else {
    fail("bad fixture")
  }
  assert_true(
    db.source({ ..may, cutoff: "2024-06-01T08:31:00+08:00", })
    is Ok({ report_id: "f2", .. }),
  )
}
