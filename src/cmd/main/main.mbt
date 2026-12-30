///|
let usage : String =
  #|Usage
  #|  moon run src/cmd/main --target native -- reconstruct --reports FILE --queries FILE --out DIR [--strict]
  #|
  #|Read two UTF-8 CSV files. DIR must be new and its parent must exist.
  #|Write values.csv, evidence.csv, diagnostics.csv and manifest.json.
  #|
  #|Exit codes
  #|  0  Export completed. Review diagnostics.csv for skipped queries.
  #|  1  --strict found failed queries. The export is available for review.
  #|  2  Invalid arguments, input structure, encoding or file access.

///|
priv struct Options {
  reports : String
  queries : String
  out : String
  strict : Bool
}

///|
priv suberror CliError {
  CliError(String)
}

///|
fn parse_args(args : ArrayView[String]) -> Options raise CliError {
  guard args is ["reconstruct", .. tail] else {
    raise CliError("expected the reconstruct command")
  }
  let paths : Map[String, String] = Map([])
  let mut strict = false
  for rest = tail {
    match rest {
      [] => break
      ["--strict", .. more] => {
        guard !strict else { raise CliError("duplicate --strict") }
        strict = true
        continue more
      }
      [flag, .. more] => {
        guard flag == "--reports" || flag == "--queries" || flag == "--out" else {
          raise CliError("unknown argument '\{flag}'")
        }
        guard !paths.contains(flag) else { raise CliError("duplicate \{flag}") }
        guard more is [path, .. left] &&
          !path.is_empty() &&
          !path.has_prefix("--") else {
          raise CliError("expected a path after \{flag}")
        }
        paths[flag] = path
        continue left
      }
    }
  }
  guard paths.get("--reports") is Some(reports) else {
    raise CliError("missing --reports")
  }
  guard paths.get("--queries") is Some(queries) else {
    raise CliError("missing --queries")
  }
  guard paths.get("--out") is Some(out) else { raise CliError("missing --out") }
  { reports, queries, out, strict, }
}

///|
async fn read_csv(path : String) -> String {
  let bytes = @fs.read_binary(path) catch {
    e => raise CliError("cannot read '\{path}': \{e}")
  }
  @utf8.decode(bytes, ignore_bom=true) catch {
    _ => raise CliError("invalid UTF-8 in '\{path}'")
  }
}

///|
/// Publish the four files together. Only the directory created by this run
/// is eligible for cleanup. The no-replace rename also protects against
/// another writer choosing the same output after the initial check.
async fn publish(out : String, data : @lib.Exports) -> Unit {
  guard !@fs.exists(out) else {
    raise CliError("refusing to overwrite '\{out}'")
  }
  guard @env.rand(12) is Some(random) else {
    raise CliError("cannot generate a staging directory name")
  }
  let parent = @path.Path(out).dirname()
  let stage = "\{parent}/.moonfundamentals-\{@hex.encode(random)}"
  @fs.mkdir(stage, permission=0o700, allow_existing=false)
  errdefer @fs.remove(stage, recursive=true, allow_missing=true)
  @fs.write_text("\{stage}/values.csv", data.values, create_mode=CreateNew)
  @fs.write_text("\{stage}/evidence.csv", data.evidence, create_mode=CreateNew)
  @fs.write_text(
    "\{stage}/diagnostics.csv",
    data.diagnostics,
    create_mode=CreateNew,
  )
  @fs.write_text("\{stage}/manifest.json", data.manifest, create_mode=CreateNew)
  @fs.rename(stage, out, replace=false)
}

///|
async fn run(options : Options) -> Int32 {
  let reports = read_csv(options.reports)
  let queries = read_csv(options.queries)
  let data = match @lib.reconstruct(reports, queries) {
    Err(message) => raise CliError(message)
    Ok(data) => data
  }
  publish(options.out, data) catch {
    CliError(s) => raise CliError(s)
    err => raise CliError("cannot write '\{options.out}': \{err}")
  }
  if options.strict && data.failures > 0 {
    @stdio.stderr.text.write(
      "Strict mode detected failures (\{data.failures}). See '\{options.out}/diagnostics.csv'\n",
    )
    1
  } else {
    println("Exported to '\{options.out}' (failed queries: \{data.failures})")
    0
  }
}

///|
async fn main {
  let args = @env.args()[1:]
  match args {
    ["--help" | "-h"] | ["reconstruct", "--help" | "-h"] => println(usage)
    _ => {
      let options = parse_args(args) catch {
        CliError(s) => {
          @stdio.stderr.text.write("moonfundamentals: \{s}\n\n\{usage}\n")
          @env.exit(2)
        }
      }
      let code = run(options) catch {
        CliError(s) => {
          @stdio.stderr.text.write("moonfundamentals: \{s}\n")
          2
        }
        e => {
          @stdio.stderr.text.write("moonfundamentals: \{e}\n")
          2
        }
      }
      if code != 0 {
        @env.exit(code)
      }
    }
  }
}
