///|
let report_header : Array[String] = [
  "issuer_id", "period_end", "metric", "kind", "amount", "basis_id", "revision",
  "report_id", "published_at", "received_at",
]

///|
#derive(Eq)
priv struct Field {
  kind : String
  amount : BigInt?
  basis : String
}

///|
/// Rows from the same filing are selected together, even when a metric is absent.
priv struct Filing {
  issuer : String
  period : Int32
  revision : Int32
  id : String
  published : String
  received : String
  fields : Map[String, Field]
  mut conflict : Bool
}

///|
/// Validated, in-memory history. Read-only after import.
struct Ledger {
  by_issuer : Map[String, Array[Filing]]
  reports : Int32
}

///|
fn version_number(value : String) -> Int32? {
  guard value.length() > 0 && value.length() <= 9 && value[0] != '0' else {
    return None
  }
  calendar_digits(value, 0, value.length())
}

///|
fn add_field(
  row : Array[String],
  ids : Map[String, Filing],
  by_issuer : Map[String, Array[Filing]],
) -> Result[Unit, String] {
  let issuer = row[0]
  guard period_id(row[1]) is Some(period) else {
    return Err("invalid period_end")
  }
  let metric = row[2]
  let kind = row[3]
  guard is_flow(metric) || metric == "book_equity" else {
    return Err("unknown metric")
  }
  guard kind == "YTD" || kind == "QUARTER" || kind == "POINT" else {
    return Err("invalid kind")
  }
  let amount = if row[4].is_empty() {
    None
  } else {
    guard parse_yuan(row[4]) is Some(value) else {
      return Err("invalid amount")
    }
    Some(value)
  }
  let basis = row[5]
  guard version_number(row[6]) is Some(revision) else {
    return Err("invalid revision")
  }
  let id = row[7]
  guard valid_id(issuer) && valid_id(basis) && valid_id(id) else {
    return Err("invalid issuer_id, basis_id or report_id")
  }
  let published = row[8]
  let received = row[9]
  guard parse_day(published) is Some(_) || parse_instant(published) is Some(_) else {
    return Err("invalid published_at")
  }
  guard received.is_empty() || parse_instant(received) is Some(_) else {
    return Err("invalid received_at")
  }
  guard published >= row[1] else { return Err("publication before period_end") }
  let filing = ids.get_or_init(id, () => {
    let f : Filing = {
      issuer,
      period,
      revision,
      id,
      published,
      received,
      fields: Map([]),
      conflict: false,
    }
    by_issuer.get_or_init(issuer, () => []).push(f)
    f
  })
  guard filing.issuer == issuer &&
    filing.period == period &&
    filing.revision == revision &&
    filing.published == published &&
    filing.received == received else {
    return Err("inconsistent metadata for report_id " + id)
  }
  let field : Field = { kind, amount, basis, }
  match filing.fields.get(metric) {
    Some(old) if old != field => filing.conflict = true
    _ => filing.fields[metric] = field
  }
  Ok(())
}

///|
/// Parse one standardized CNY source. A report ID denotes a complete version,
/// not an update to be merged into an earlier document.
pub fn Ledger::from_csv(text : String) -> Result[Ledger, String] {
  let rows = match read_table(text, report_header) {
    Err(message) => return Err("reports: " + message)
    Ok(rows) => rows
  }
  let by_issuer = Map([])
  let ids = Map([])
  for i, row in rows {
    if add_field(row, ids, by_issuer) is Err(message) {
      return Err("reports record \{i+2}: " + message)
    }
  }
  Ok({ by_issuer, reports: ids.length(), })
}

///|
/// Number of distinct filing IDs, including superseded versions.
pub fn Ledger::report_count(self : Ledger) -> Int32 {
  self.reports
}
