///|
/// Keep physical line numbers for parse errors, leaving the header and row
/// widths to the caller. Core skips blank lines. "" encodes one empty field.
fn rows_from_csv(text : String) -> Result[Array[Array[String]], String] {
  let data = if text.has_prefix("\u{FEFF}") { text[1:] } else { text[:] }
  let rows = @csv.decode(data, fields_per_record=Variable) catch {
    err => return Err(err.to_string())
  }
  // The core decoder treats a bare CR in an unquoted field as data. Check
  // only files containing CR. With quoting already validated, doubled quotes
  // toggle the state twice, so they leave the surrounding state unchanged.
  if text.contains_char('\r') {
    let mut quoted = false
    let mut line = 1
    for i in 0..<text.length() {
      match text[i] {
        '"' => quoted = !quoted
        '\n' => line += 1
        '\r' if !quoted && (i + 1 == text.length() || text[i + 1] != '\n') =>
          return Err("bare CR on line \{line} outside a quoted field")
        _ => ()
      }
    }
  }
  Ok(rows)
}

///|
/// Encode records with LF terminators. If core emitted a literal U+FEFF at
/// the start, quote the first field so a reader won't mistake it for a BOM.
fn rows_to_csv(rows : Array[Array[String]]) -> String {
  let encoded = @csv.encode(rows)
  if encoded.has_prefix("\u{FEFF}") {
    let first = rows[0][0]
    "\"\{first}\"\{encoded[first.length():]}"
  } else {
    encoded
  }
}
