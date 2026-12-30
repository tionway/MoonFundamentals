///|
/// One result per query. Dates and Shanghai timestamps must use the exact CSV
/// formats. Use "latest" to select the most recent visible reporting period.
pub(all) struct Query {
  query_id : String
  issuer_id : String
  target_period : String
  cutoff : String
  policy : String
  metric : String
  measure : String
}

///|
fn valid_id(text : String) -> Bool {
  guard !text.is_empty() && text.length() <= 128 else { return false }
  for i in 0..<text.length() {
    let c = text[i].to_int()
    if (c >= 48 && c <= 57) || (c >= 65 && c <= 90) || (c >= 97 && c <= 122) {
      continue
    }
    if i > 0 && (text[i] == '-' || text[i] == '_' || text[i] == '.') {
      continue
    }
    return false
  }
  true
}

///|
fn is_flow(metric : String) -> Bool {
  metric == "net_income" ||
  metric == "adjusted_parent_profit" ||
  metric == "revenue"
}

///|
/// Convert a Gregorian quarter end (e.g. 2024-06-30) to its label (2024Q2).
pub fn reporting_quarter(period_end : String) -> String? {
  period_id(period_end).map(quarter_label)
}

///|
/// Validate the query shape independently of data availability.
pub fn Query::validate(self : Query) -> Result[Unit, String] {
  guard valid_id(self.query_id) && valid_id(self.issuer_id) else {
    return Err("invalid query_id or issuer_id")
  }
  if self.target_period != "latest" && parse_quarter(self.target_period) == None {
    return Err("target_period must be latest or YYYYQ1 to YYYYQ4")
  }
  match self.policy {
    "strict" | "published" => {
      guard parse_instant(self.cutoff) is Some(_) else {
        return Err("cutoff must use YYYY-MM-DDTHH:MM:SS+08:00")
      }
    }
    "prior_disclosure_day" => {
      guard parse_day(self.cutoff) is Some(_) else {
        return Err("cutoff must use YYYY-MM-DD")
      }
    }
    _ => return Err("unknown policy")
  }
  if self.metric == "book_equity" {
    guard self.measure == "POINT" else {
      return Err("book_equity requires POINT")
    }
  } else {
    guard is_flow(self.metric) else { return Err("unknown metric") }
    guard self.measure == "QUARTER" || self.measure == "TTM" else {
      return Err("flow requires QUARTER or TTM")
    }
  }
  Ok(())
}

///|
/// Last calendar date of a fixed reporting period. A latest request is
/// resolved only when the ledger is read.
pub fn Query::period_end(self : Query) -> String? {
  parse_quarter(self.target_period).map(quarter_end)
}
