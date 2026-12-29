///|
/// Read a fixed-width ASCII field. Callers check the total input length first.
fn calendar_digits(text : String, start : Int32, width : Int32) -> Int32? {
  let mut n = 0
  for i in start..<(start + width) {
    let digit = text[i].to_int() - '0'.to_int()
    guard digit >= 0 && digit <= 9 else { return None }
    n = n * 10 + digit
  }
  Some(n)
}

///|
/// Calendar-year quarter, encoded as year * 4 + (quarter - 1).
fn parse_quarter(text : String) -> Int32? {
  guard text.length() == 6 && text[4] == 'Q' else { return None }
  guard calendar_digits(text, 0, 4) is Some(year) && year > 0 else {
    return None
  }
  guard calendar_digits(text, 5, 1) is Some(q) && q >= 1 && q <= 4 else {
    return None
  }
  Some(year * 4 + q - 1)
}

///|
/// Format a valid calendar quarter (IDs 4 through 39999).
fn quarter_label(id : Int32) -> String {
  let year = (id / 4).to_string().pad_start(4, '0')
  "\{year}Q\{id % 4 + 1}"
}

///|
/// Format the last day of a valid calendar quarter.
fn quarter_end(id : Int32) -> String {
  let year = (id / 4).to_string().pad_start(4, '0')
  let suffix = match id % 4 {
    0 => "-03-31"
    1 => "-06-30"
    2 => "-09-30"
    _ => "-12-31"
  }
  year + suffix
}

///|
/// Only exact quarter-end dates map to reporting periods.
fn period_id(text : String) -> Int32? {
  guard parse_day(text) is Some(date) else { return None }
  let offset = match date % 10000 {
    331 => 0
    630 => 1
    930 => 2
    1231 => 3
    _ => return None
  }
  Some(date / 10000 * 4 + offset)
}

///|
/// Parse YYYY-MM-DD in the first ten code units of a date or timestamp.
fn calendar_day_prefix(text : String) -> Int32? {
  guard text[4] == '-' && text[7] == '-' else { return None }
  guard calendar_digits(text, 0, 4) is Some(year) && year > 0 else {
    return None
  }
  guard calendar_digits(text, 5, 2) is Some(month) else { return None }
  guard calendar_digits(text, 8, 2) is Some(day) else { return None }
  let last = match month {
    1 | 3 | 5 | 7 | 8 | 10 | 12 => 31
    4 | 6 | 9 | 11 => 30
    2 =>
      if year % 4 == 0 && (year % 100 != 0 || year % 400 == 0) {
        29
      } else {
        28
      }
    _ => return None
  }
  guard day > 0 && day <= last else { return None }
  Some(year * 10000 + month * 100 + day)
}

///|
/// A Gregorian date encoded as YYYYMMDD for ordering.
fn parse_day(text : String) -> Int32? {
  guard text.length() == 10 else { return None }
  calendar_day_prefix(text)
}

///|
/// Strict fixed-offset timestamp. The YYYYMMDDHHMMSS key supports ordering only.
fn parse_instant(text : String) -> Int64? {
  guard text.length() == 25 &&
    text[10] == 'T' &&
    text[13] == ':' &&
    text[16] == ':' &&
    text.has_suffix("+08:00") else {
    return None
  }
  guard calendar_day_prefix(text) is Some(date) else { return None }
  guard calendar_digits(text, 11, 2) is Some(hour) && hour < 24 else {
    return None
  }
  guard calendar_digits(text, 14, 2) is Some(minute) && minute < 60 else {
    return None
  }
  guard calendar_digits(text, 17, 2) is Some(second) && second < 60 else {
    return None
  }
  Some(
    date.to_int64() * 1000000L +
    (hour * 10000 + minute * 100 + second).to_int64(),
  )
}
