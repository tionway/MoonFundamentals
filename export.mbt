///|
/// In-memory UTF-8 export payloads. Row-level failures still have a values row.
pub(all) struct Exports {
  values : String
  evidence : String
  diagnostics : String
  manifest : String
  failures : Int32
}

///|
/// Run a batch in sorted query ID order. Input shape errors fail the whole
/// batch. Business failures are counted separately and never yield an amount.
pub fn reconstruct(
  reports : String,
  queries : String,
) -> Result[Exports, String] {
  let db = match Ledger::from_csv(reports) {
    Err(msg) => return Err(msg)
    Ok(db) => db
  }
  let batch = match queries_from_csv(queries) {
    Err(msg) => return Err(msg)
    Ok(batch) => batch
  }
  batch.sort_by_key(q => q.query_id)
  let results = [
    [
      "query_id", "issuer_id", "target_period", "cutoff", "policy", "metric", "measure",
      "period", "amount_yuan", "status", "available_at",
    ],
  ]
  let evidence = [
    [
      "query_id", "component", "operation", "report_id", "period", "revision", "kind",
      "basis_id", "amount_yuan", "published_at", "received_at", "available_at", "status",
    ],
  ]
  let issues = [
    ["query_id", "issuer_id", "metric", "period", "status", "detail"],
  ]
  let policies : Map[String, Int32] = Map([])
  for q in batch {
    policies[q.policy] = policies.get_or_default(q.policy, 0) + 1
    let out = match db.lookup(q) {
      Ok(out) => out
      Err(msg) => return Err(q.query_id + ": " + msg)
    }
    let value = match out.fen {
      Some(amount) => format_yuan(amount)
      None => {
        issues.push([
          q.query_id,
          q.issuer_id,
          q.metric,
          out.period,
          out.status,
          out.detail,
        ])
        ""
      }
    }
    results.push([
      q.query_id,
      q.issuer_id,
      q.target_period,
      q.cutoff,
      q.policy,
      q.metric,
      q.measure,
      out.period,
      value,
      out.status,
      out.available_at,
    ])
    for term in out.evidence {
      let s = term.source
      evidence.push([
        q.query_id,
        term.component,
        term.operation,
        s.report_id,
        s.period,
        s.revision.to_string(),
        s.kind,
        s.basis_id,
        format_yuan(s.fen),
        s.published_at,
        s.received_at,
        s.available_at,
        out.status,
      ])
    }
  }
  let failures = issues.length() - 1
  let manifest : Json = {
    "version": "0.1.0",
    "currency": "CNY",
    "unit": "yuan",
    "timezone": "+08:00",
    "reports": @json.to_json(db.report_count()),
    "queries": @json.to_json(batch.length()),
    "failures": @json.to_json(failures),
    "operands": @json.to_json(evidence.length() - 1),
    "policies": @json.to_json(policies),
  }
  Ok({
    values: rows_to_csv(results),
    evidence: rows_to_csv(evidence),
    diagnostics: rows_to_csv(issues),
    manifest: manifest.stringify() + "\n",
    failures,
  })
}
