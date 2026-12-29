///|
let query_header : Array[String] = [
  "query_id", "issuer_id", "target_period", "cutoff", "policy", "metric", "measure",
]

///|
fn read_table(
  text : String,
  header : Array[String],
) -> Result[ArrayView[Array[String]], String] {
  let rows = match rows_from_csv(text) {
    Err(message) => return Err(message)
    Ok(rows) => rows
  }
  guard rows is [first, .. data] && first == header else {
    return Err("expected header \{header.join(",")}")
  }
  guard !data.is_empty() else { return Err("no data records") }
  for i, row in data {
    if row.length() != header.length() {
      return Err(
        "record \{i+2}: expected \{header.length()} fields, found \{row.length()}",
      )
    }
  }
  Ok(data)
}

///|
/// Parse a batch of uniquely named requests. Record numbers include the header.
pub fn queries_from_csv(text : String) -> Result[Array[Query], String] {
  let rows = match read_table(text, query_header) {
    Err(message) => return Err("queries: " + message)
    Ok(rows) => rows
  }
  let ids : Map[String, Bool] = Map([])
  let result = []
  for i, row in rows {
    let q : Query = {
      query_id: row[0],
      issuer_id: row[1],
      target_period: row[2],
      cutoff: row[3],
      policy: row[4],
      metric: row[5],
      measure: row[6],
    }
    if q.validate() is Err(message) {
      return Err("queries record \{i+2}: " + message)
    }
    if ids.contains(q.query_id) {
      return Err("queries record \{i+2}: duplicate query_id \{q.query_id}")
    }
    ids[q.query_id] = true
    result.push(q)
  }
  Ok(result)
}

///|
/// Serialize requests using the same header and field order as the CLI.
pub fn queries_to_csv(queries : ArrayView[Query]) -> String {
  let rows = [query_header]
  for q in queries {
    rows.push([
      q.query_id,
      q.issuer_id,
      q.target_period,
      q.cutoff,
      q.policy,
      q.metric,
      q.measure,
    ])
  }
  rows_to_csv(rows)
}
