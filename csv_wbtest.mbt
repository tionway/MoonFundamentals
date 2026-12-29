///|
test "csv accepts a BOM, mixed line endings, ragged rows and no final newline" {
  let input = "\u{FEFF}key,note\r\nA,\"中,文 🌙\"\nB,\"x\"\"y\r\nz\n\"\r\nC,"
  let expected = [
    ["key", "note"],
    ["A", "中,文 🌙"],
    ["B", "x\"y\r\nz\n"],
    ["C", ""],
  ]
  assert_eq(rows_from_csv(input), Ok(expected))
  assert_eq(rows_from_csv("\u{FEFF}\"a\",b"), Ok([["a", "b"]]))
  assert_eq(
    rows_from_csv("a\nb,c\n,d,\n"),
    Ok([["a"], ["b", "c"], ["", "d", ""]]),
  )
}

///|
test "csv keeps empty fields and whitespace while skipping empty lines" {
  assert_eq(rows_from_csv(""), Ok([]))
  assert_eq(rows_from_csv("\u{FEFF}"), Ok([]))
  assert_eq(rows_from_csv("\n\r\n"), Ok([]))
  assert_eq(
    rows_from_csv(" ,a ,,\t\n\n\"\"\r\n,"),
    Ok([[" ", "a ", "", "\t"], [""], ["", ""]]),
  )
  assert_eq(rows_to_csv([]), "")
  assert_eq(
    rows_to_csv([[""], ["a,b", "x\"y"], ["z", ""]]),
    "\"\"\n\"a,b\",\"x\"\"y\"\nz,\n",
  )
}

///|
test "csv rejects broken quoting and unquoted CR at the physical line" {
  for
    (input, line) in [
      ("a\r", 1),
      ("x\ry,z", 1),
      ("a\r\nb,\r,\n", 2),
      ("\"a\r\nb\",c\nx\ry", 3),
      ("\"a\"\"\rb\",c\rx", 1),
      ("a,\n\"x", 2),
      ("x,\"y\nz\n", 3),
      ("a\r\nb\"c,d", 2),
      ("a\n\"x\"z,b", 2),
      ("\"a\" \n", 1),
      ("a\n\"x\nb\"z", 3),
    ] {
    match rows_from_csv(input) {
      Ok(_) => fail("malformed CSV accepted: \{input.escape()}")
      Err(msg) => assert_true(msg.contains("line \{line}"), msg~)
    }
  }
}

///|
test "csv protects leading U+FEFF in user data and keeps BOM inside a field" {
  let rows = [["\u{FEFF}🌙", "x"], ["\u{FEFF}", "a\u{FEFF}b"]]
  let output = rows_to_csv(rows)
  assert_true(!output.has_prefix("\u{FEFF}"))
  assert_eq(rows_from_csv(output), Ok(rows))
  assert_eq(rows_from_csv("\u{FEFF}" + output), Ok(rows))
}

///|
test "csv round trip for all pairs of special fields in different positions" {
  let values = [
    "", "a", ",", "\"", "\"\"", "a\"b", "a\r", "\n", "\r\n", "\u{FEFF}", "中🌙",
    " a ", "\t",
  ]
  for a in values {
    for b in values {
      let rows = [[a, b], [b], [a, "", b], [b, a]]
      let output = rows_to_csv(rows)
      assert_eq(rows_from_csv(output), Ok(rows))
    }
  }
}
