///|
/// Read a UTF-8 text file, mapping I/O failures to `TraceError`.
pub fn read_text_file(path : String) -> String raise TraceError {
  @fs.read_file_to_string(path) catch {
    _ => raise TraceError("cannot read \{path}")
  }
}

///|
/// Parse a `moonxray.report.v1` JSON document.
pub fn report_from_json_text(text : String) -> Report raise TraceError {
  let text = strip_bom(text)
  let j = @json.parse(text) catch {
    e => raise TraceError("invalid report JSON: \{e}")
  }
  let report : Report = @json.from_json(j) catch {
    e => raise TraceError("not a valid moonxray report: \{e}")
  }
  if report.schema != report_schema {
    raise TraceError("unsupported report schema: \{report.schema}")
  }
  report
}

///|
/// Load either a `moonxray report --format json` document or a raw
/// `moon build --trace` trace. Useful for `moonxray diff`, so both sides may
/// be report JSON or raw traces.
pub fn load_report(path : String) -> Report raise TraceError {
  let text = strip_bom(read_text_file(path))
  let j = @json.parse(text) catch {
    e => raise TraceError("invalid JSON in \{path}: \{e}")
  }
  match j {
    Object(m) =>
      match m.get("schema") {
        Some(String(s)) =>
          if s == report_schema {
            report_from_json_text(text)
          } else {
            analyze_trace(text)
          }
        _ => analyze_trace(text)
      }
    _ => analyze_trace(text)
  }
}
