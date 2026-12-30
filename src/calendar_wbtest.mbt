///|
test "calendar quarter IDs preserve fiscal year boundaries and leading zeros" {
  assert_eq(parse_quarter("0001Q1"), Some(4))
  assert_eq(parse_quarter("2024Q4"), Some(8099))
  assert_eq(parse_quarter("2025Q1"), Some(8100))
  assert_eq(parse_quarter("9999Q4"), Some(39999))
  assert_eq(quarter_label(4), "0001Q1")
  assert_eq(quarter_label(39999), "9999Q4")
  assert_eq(quarter_end(4), "0001-03-31")
  assert_eq(quarter_end(8097), "2024-06-30")
  assert_eq(quarter_end(8098), "2024-09-30")
  assert_eq(quarter_end(39999), "9999-12-31")
}

///|
test "calendar every representable quarter round-trips through both formats" {
  for id in 4..<40000 {
    assert_eq(parse_quarter(quarter_label(id)), Some(id))
    assert_eq(period_id(quarter_end(id)), Some(id))
  }
}

///|
test "calendar malformed labels and ordinary calendar days cannot be reporting periods" {
  for
    text in [
      "", "0000Q1", "10000Q1", "024Q2", "2024Q0", "2024Q5", "2024q1", "2024-Q1",
      "2024Q01", "2024Q１", "2024Q ", "2024Q1 ", " 2024Q1", "20/4Q1",
    ] {
    assert_eq(parse_quarter(text), None)
  }
  for
    text in [
      "", "0000-12-31", "2024-02-29", "2024-03-30", "2024-06-31", "2024-09-29", "2024-12-30",
      "2024-10-31", "20240331", "2024-03-31T00:00:00+08:00",
    ] {
    assert_eq(period_id(text), None)
  }
}

///|
test "calendar Gregorian month lengths, leap centuries and invalid fields" {
  assert_eq(parse_day("0001-01-01"), Some(10101))
  assert_eq(parse_day("0004-02-29"), Some(40229))
  assert_eq(parse_day("1900-02-28"), Some(19000228))
  assert_eq(parse_day("2000-02-29"), Some(20000229))
  assert_eq(parse_day("2024-02-29"), Some(20240229))
  assert_eq(parse_day("9999-12-31"), Some(99991231))
  for
    text in [
      "", "0000-01-01", "10000-01-01", "2024-00-01", "2024-13-01", "2024-04-00",
      "2024-01-32", "2024-04-31", "2024-06-31", "2024-09-31", "2024-11-31", "1900-02-29",
      "2100-02-29", "2023-02-29", "2024-02-30", "2024/03/31", "2024-03/31", "2024-3-31",
      "2024-03-1", "2024-03-31 ", "2024-0a-12", "2024-01-０１",
    ] {
    assert_eq(parse_day(text), None)
  }
}

///|
test "calendar timestamp keys preserve fixed-offset dates and seconds" {
  assert_eq(parse_instant("0001-01-01T00:00:00+08:00"), Some(10101000000L))
  assert_eq(parse_instant("2024-02-29T23:59:59+08:00"), Some(20240229235959L))
  assert_eq(parse_instant("2024-05-31T15:30:00+08:00"), Some(20240531153000L))
  assert_eq(parse_instant("2024-05-31T16:15:01+08:00"), Some(20240531161501L))
  assert_eq(parse_instant("9999-12-31T23:59:59+08:00"), Some(99991231235959L))
}

///|
test "calendar reject imprecise, unsupported offsets and invalid timestamp fields" {
  for
    text in [
      "", "2024-05-31", "2024-05-31T15:30:00", "2024-05-31T15:30:00Z", "2024-05-31T15:30:00+00:00",
      "2024-05-31T15:30:00+08:01", "2024-05-31T15:30:00-08:00", "2024-05-31T15:30:00+0800",
      "2024-05-31T15:30:00.000+08:00", "2024-05-31 15:30:00+08:00", "2024-05-31t15:30:00+08:00",
      "2024-05-31T15-30:00+08:00", "2024-05-31T15:30.00+08:00", "2024-05-31T24:00:00+08:00",
      "2024-05-31T23:60:00+08:00", "2024-05-31T23:59:60+08:00", "2024-05-31T1x:30:00+08:00",
      "2024-05-31T07:5b:00+08:00", "2024-05-31T15:30: 0+08:00", "2024-05-31T15:30:00+08:00 ",
      "2024-05-31T9:30:00+08:00", "2023-02-29T12:00:00+08:00", "0000-01-01T00:00:00+08:00",
    ] {
    assert_eq(parse_instant(text), None)
  }
}
