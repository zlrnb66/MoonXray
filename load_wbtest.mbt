///|
test "decode_text_bytes accepts UTF-16LE with BOM" {
  let text = sample_trace()
  let bytes = @utf16.encode(text, bom=true, endianness=@utf16.Little)
  assert_eq(decode_text_bytes(bytes), text)
  assert_eq(analyze_trace(decode_text_bytes(bytes)).total_us, 1000.0)
}

///|
test "decode_text_bytes accepts UTF-16BE with BOM" {
  let text = sample_trace()
  let bytes = @utf16.encode(text, bom=true, endianness=@utf16.Big)
  assert_eq(decode_text_bytes(bytes), text)
  assert_eq(analyze_trace(decode_text_bytes(bytes)).total_us, 1000.0)
}

///|
test "decode_text_bytes accepts UTF-8 with BOM" {
  let text = sample_trace()
  let bytes = @utf8.encode(text, bom=true)
  assert_eq(decode_text_bytes(bytes), text)
  assert_eq(analyze_trace(decode_text_bytes(bytes)).total_us, 1000.0)
}

///|
test "read_text_file reads a UTF-16LE report written to disk" {
  let text = report_json_string(analyze_trace(sample_trace()))
  let bytes = @utf16.encode(text, bom=true, endianness=@utf16.Little)
  let path = "fixtures/_utf16_roundtrip_test.tmp"
  @fs.write_bytes_to_file(path, bytes) catch {
    _ => fail("could not write UTF-16 test fixture")
  }
  let loaded = read_text_file(path)
  @fs.remove_file(path) catch {
    _ => ()
  }
  assert_eq(loaded, text)
  let report = report_from_json_text(loaded)
  assert_eq(report.total_us, 1000.0)
}
