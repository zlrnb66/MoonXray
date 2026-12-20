///|
/// Decode trace/report text from bytes. Windows PowerShell 5 redirection
/// (`> baseline.json`) writes UTF-16LE with a BOM, so plain UTF-8 decoding is
/// not enough for a file that a Windows user naturally produces.
fn decode_text_bytes(bytes : Bytes) -> String {
  if bytes.length() >= 2 && bytes[0] == b'\xFF' && bytes[1] == b'\xFE' {
    @utf16.decode_lossy(bytes, ignore_bom=true, endianness=@utf16.Little)
  } else if bytes.length() >= 2 && bytes[0] == b'\xFE' && bytes[1] == b'\xFF' {
    @utf16.decode_lossy(bytes, ignore_bom=true, endianness=@utf16.Big)
  } else {
    @utf8.decode_lossy(bytes, ignore_bom=true)
  }
}

///|
/// Read a trace/report text file (UTF-8, or BOM-marked UTF-16LE/BE),
/// mapping I/O failures to `TraceError`.
pub fn read_text_file(path : String) -> String raise TraceError {
  let bytes = @fs.read_file_to_bytes(path) catch {
    _ => raise TraceError("cannot read \{path}")
  }
  decode_text_bytes(bytes)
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
