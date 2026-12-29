///|
test "fen stay exact above the JS safe integer range" {
  assert_true(
    @moonfundamentals.parse_yuan("90071992547409.93") == Some(9007199254740993N),
  )
  assert_eq(@moonfundamentals.format_yuan(-1N), "-0.01")
  assert_true(@moonfundamentals.parse_yuan("000123.4") == Some(12340N))
  assert_true(@moonfundamentals.parse_yuan("-0.00") == Some(0N))
  assert_true(
    @moonfundamentals.parse_yuan("999999999999999999999999999999.99") ==
    Some(99999999999999999999999999999999N),
  )
}

///|
test "only exact ordinary decimal CNY input is accepted" {
  for
    bad in [
      "", ".", "-", "01.", ".2", "1.999", "-.00", "1_0", "+1", "1e3", " 1", "1,123",
      "１２", "NaN", "1.0.0", "1234567890123456789012345678901",
    ] {
    assert_true(@moonfundamentals.parse_yuan(bad) == None)
  }
}

///|
test "signed amounts round trip through the two-decimal format" {
  for n in -500..<501 {
    let x = BigInt::from_int(n) * 123456789012345678N
    assert_true(
      @moonfundamentals.parse_yuan(@moonfundamentals.format_yuan(x)) == Some(x),
    )
  }
}
