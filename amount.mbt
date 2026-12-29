///|
/// Parse a signed decimal CNY amount into exact fen. Accept at most 30 whole
/// digits and two fractional digits. Missing values are handled by the reader.
pub fn parse_yuan(text : String) -> BigInt? {
  guard text.length() > 0 && text.length() <= 34 else { return None }
  let negative = text[0] == '-'
  let start = if negative { 1 } else { 0 }
  let mut whole = 0
  let mut fraction = -1
  let mut value = 0N
  for i in start..<text.length() {
    if text[i] == '.' && fraction < 0 {
      fraction = 0
      continue
    }
    let d = text[i].to_int() - '0'.to_int()
    guard d >= 0 && d <= 9 else { return None }
    if fraction < 0 {
      whole += 1
    } else {
      fraction += 1
    }
    value = value * 10N + BigInt::from_int(d)
  }
  guard whole > 0 && whole <= 30 else { return None }
  let scale = match fraction {
    -1 => 100N
    1 => 10N
    2 => 1N
    _ => return None
  }
  Some(if negative { -(value * scale) } else { value * scale })
}

///|
/// Format an integer number of fen with a decimal point and two digits.
pub fn format_yuan(fen : BigInt) -> String {
  let (whole, rem) = fen.abs().div_rem(100N)
  let sign = if fen < 0N { "-" } else { "" }
  "\{sign}\{whole}.\{rem.to_string().pad_start(2, '0')}"
}
