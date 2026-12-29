///|
/// A signed operand in a reconstructed quarter. For TTM, one report can be
/// used by adjacent quarters with opposite signs. Both uses are retained.
pub struct Operand {
  component : String
  operation : String
  source : Source
}

///|
/// Business failures have no amount or usable time. Their evidence lists the
/// visible operands inspected before the error, never a partial sum.
pub struct Observation {
  period : String
  status : String
  fen : BigInt?
  available_at : String
  evidence : Array[Operand]
  detail : String
}

///|
fn rejected(
  period : String,
  status : String,
  detail : String,
  evidence : Array[Operand],
) -> Observation {
  { period, status, fen: None, available_at: "", evidence, detail, }
}

///|
/// Read one point/quarter, adding its inputs to the evidence trail. Never
/// substitute a single-quarter predecessor for a cumulative operand, even in a Q2 calculation.
fn Ledger::append_component(
  self : Ledger,
  query : Query,
  id : Int32,
  evidence : Array[Operand],
) -> Result[Unit, (String, String)] {
  let component = quarter_label(id)
  let (filing, time) = match self.select_filing(query, Some(id)) {
    Err(code) => {
      if code == "NOT_VISIBLE" && query.measure == "TTM" {
        return Err(("GAP_IN_TTM", "no visible filing for " + component))
      }
      return Err((code, "cannot select filing for " + component))
    }
    Ok(pair) => pair
  }
  let x = match read_source(filing, time, query) {
    Err(code) =>
      return Err((code, "check " + filing.id + " for " + query.metric))
    Ok(value) => value
  }
  evidence.push({ component, operation: "add", source: x, })
  if x.basis_id != evidence[0].source.basis_id {
    return Err(("INCOMPATIBLE_BASIS", "inconsistent TTM basis at " + component))
  }
  if x.kind != "YTD" || id % 4 == 0 {
    return Ok(())
  }
  let previous = quarter_label(id - 1)
  let (prev, at) = match self.select_filing(query, Some(id - 1)) {
    Err("NOT_VISIBLE") =>
      return Err(("MISSING_PREDECESSOR", "need cumulative " + previous))
    Err(code) => return Err((code, "cannot select cumulative " + previous))
    Ok(pair) => pair
  }
  let y = match read_source(prev, at, query) {
    Err(code) =>
      return Err(
        (code, "check predecessor " + prev.id + " for " + query.metric),
      )
    Ok(value) => value
  }
  evidence.push({ component, operation: "subtract", source: y, })
  if y.kind != "YTD" {
    return Err(("INCOMPATIBLE_KIND", "expected YTD in " + prev.id))
  }
  if y.basis_id != x.basis_id {
    return Err(
      ("INCOMPATIBLE_BASIS", "cannot combine " + filing.id + " and " + prev.id),
    )
  }
  Ok(())
}

///|
/// Compute one amount at the requested cutoff. Malformed requests return
/// Err. Check the status and optional fen before using an observation.
pub fn Ledger::lookup(
  self : Ledger,
  query : Query,
) -> Result[Observation, String] {
  if query.validate() is Err(message) {
    return Err(message)
  }
  Ok(self.evaluate(query))
}

///|
/// Only called after Query::validate, including when reading CSV batches.
fn Ledger::evaluate(self : Ledger, query : Query) -> Observation {
  let evidence = []
  let end = match parse_quarter(query.target_period) {
    Some(id) => id
    None =>
      match self.select_filing(query, None) {
        Ok((f, _)) => f.period
        Err(code) =>
          return rejected("", code, "cannot resolve latest filing", evidence)
      }
  }
  let period = quarter_label(end)
  let width = if query.measure == "TTM" { 4 } else { 1 }
  for offset in 0..<width {
    let id = end - offset
    if id < 4 {
      return rejected(period, "GAP_IN_TTM", "window before 0001Q1", evidence)
    }
    if self.append_component(query, id, evidence) is Err((code, detail)) {
      return rejected(period, code, detail, evidence)
    }
  }
  let mut total = 0N
  let mut available_at = ""
  for operand in evidence {
    let source = operand.source
    if source.available_at > available_at {
      available_at = source.available_at
    }
    if operand.operation == "add" {
      total = total + source.fen
    } else {
      total = total - source.fen
    }
  }
  let status = if query.policy == "prior_disclosure_day" {
    "OK_DATE_ONLY"
  } else {
    "OK"
  }
  { period, status, fen: Some(total), available_at, evidence, detail: "", }
}
