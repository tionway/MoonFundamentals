///|
/// A single visible input, prior to quarter or TTM arithmetic.
pub struct Source {
  report_id : String
  period : String
  revision : Int32
  kind : String
  basis_id : String
  fen : BigInt
  published_at : String
  received_at : String
  available_at : String
}

///|
priv enum Visibility {
  Hidden
  Unknown
  Known(String)
}

///|
/// ISO strings are compared only after validating their calendar and fixed
/// offset. A known future receipt rules a report out even with partial dates.
fn visibility(f : Filing, query : Query) -> Visibility {
  let day = f.published[:10].to_owned()
  if query.policy == "prior_disclosure_day" {
    return if day < query.cutoff { Known(day) } else { Hidden }
  }
  if f.published > query.cutoff ||
    (query.policy == "strict" && f.received > query.cutoff) {
    return Hidden
  }
  if f.published.length() == 10 {
    return Unknown
  }
  if query.policy == "published" {
    return Known(f.published)
  }
  if f.received.is_empty() {
    return Unknown
  }
  Known(if f.published > f.received { f.published } else { f.received })
}

///|
/// Rank by economic period first, revision second. A tie or unknown time
/// matters only for the top candidate, independently of input order.
fn Ledger::select_filing(
  self : Ledger,
  query : Query,
  quarter : Int32?,
) -> Result[(Filing, String), String] {
  guard self.by_issuer.get(query.issuer_id) is Some(history) else {
    return Err("NOT_VISIBLE")
  }
  let mut winner : Filing? = None
  let mut unknown = false
  let mut ambiguous = false
  let mut at = ""
  for f in history {
    if quarter is Some(q) && q != f.period {
      continue
    }
    let v = visibility(f, query)
    if v is Hidden {
      continue
    }
    if winner is Some(old) {
      if f.period < old.period ||
        (f.period == old.period && f.revision < old.revision) {
        continue
      }
      if f.period == old.period && f.revision == old.revision {
        ambiguous = true
        if v is Unknown {
          unknown = true
        }
        continue
      }
    }
    winner = Some(f)
    ambiguous = f.conflict
    unknown = v is Unknown
    if v is Known(time) {
      at = time
    }
  }
  guard winner is Some(chosen) else { return Err("NOT_VISIBLE") }
  if unknown {
    return Err("UNKNOWN_TIME")
  }
  if ambiguous {
    return Err("AMBIGUOUS_REVISION")
  }
  Ok((chosen, at))
}

///|
fn read_source(
  f : Filing,
  at : String,
  query : Query,
) -> Result[Source, String] {
  guard f.fields.get(query.metric) is Some(x) && x.amount is Some(fen) else {
    return Err("MISSING_FIELD")
  }
  guard (query.metric == "book_equity") == (x.kind == "POINT") else {
    return Err("UNSUPPORTED_KIND")
  }
  Ok({
    report_id: f.id,
    period: quarter_label(f.period),
    revision: f.revision,
    kind: x.kind,
    basis_id: x.basis,
    fen,
    published_at: f.published,
    received_at: if query.policy == "strict" {
      f.received
    } else {
      ""
    },
    available_at: at,
  })
}

///|
/// Inspect the selected raw field. A YTD field is returned unchanged.
pub fn Ledger::source(self : Ledger, query : Query) -> Result[Source, String] {
  if query.validate() is Err(message) {
    return Err(message)
  }
  match self.select_filing(query, parse_quarter(query.target_period)) {
    Err(code) => Err(code)
    Ok((f, at)) => read_source(f, at, query)
  }
}
