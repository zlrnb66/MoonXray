///|
fn sample_trace() -> String {
  (
    #|[
    #|{"name":"run_build","cat":"moon::cli::build","ph":"B","ts":0,"pid":1,"tid":0},
    #|{"name":"run_build_rr","cat":"moon::cli::build","ph":"B","ts":50,"pid":1,"tid":0},
    #|{"name":"phase_a","cat":"moonbuild::x","ph":"B","ts":50,"pid":1,"tid":0},
    #|{"name":"n2.task","cat":"n2::task","ph":"B","ts":100,"pid":1,"tid":1,"args":{"desc":"\"build demo (wasm)\""}},
    #|{"name":"n2.task","cat":"n2::task","ph":"B","ts":300,"pid":1,"tid":2,"args":{"desc":"\"link demo (wasm)\""}},
    #|{"name":"n2.task","cat":"n2::task","ph":"E","ts":350,"pid":1,"tid":1},
    #|{"name":"phase_a","cat":"moonbuild::x","ph":"E","ts":450,"pid":1,"tid":0},
    #|{"name":"phase_b","cat":"moonbuild::y","ph":"B","ts":450,"pid":1,"tid":0},
    #|{"name":"n2.task","cat":"n2::task","ph":"E","ts":850,"pid":1,"tid":2},
    #|{"name":"phase_b","cat":"moonbuild::y","ph":"E","ts":950,"pid":1,"tid":0},
    #|{"name":"run_build_rr","cat":"moon::cli::build","ph":"E","ts":950,"pid":1,"tid":0},
    #|{"name":"run_build","cat":"moon::cli::build","ph":"E","ts":1000,"pid":1,"tid":0},
    #|{"name":"thread_name","ph":"M","pid":1,"tid":0,"args":{"name":"main"}}
    #|]
  )
}

///|
test "analyze_trace summarizes a synthetic trace" {
  let report = analyze_trace(sample_trace())
  assert_eq(report.schema, report_schema)
  assert_eq(report.total_us, 1000.0)
  assert_eq(report.phase_root, "run_build_rr")
  assert_eq(report.phase_total_us, 900.0)
  assert_eq(report.unaccounted_us, 0.0)
  assert_eq(report.event_count, 13)
  assert_eq(report.span_count, 6)
  assert_eq(report.thread_count, 3)
  assert_eq(report.n2_task_count, 2)
  assert_eq(report.n2_task_total_us, 800.0)
  assert_eq(report.peak_task_concurrency, 2)
  assert_eq(report.warnings.length(), 0)
  assert_eq(report.phases.length(), 2)
  assert_eq(report.phases[0].name, "phase_b")
  assert_eq(report.phases[0].us, 500.0)
  assert_eq(report.phases[0].start_us, 400.0)
  assert_eq(report.phases[1].name, "phase_a")
  assert_eq(report.phases[1].us, 400.0)
  assert_true(report.phases[0].pct > 55.0 && report.phases[0].pct < 56.0)
  assert_eq(report.tasks.length(), 2)
  assert_eq(report.tasks[0].desc, "link demo (wasm)")
  assert_eq(report.tasks[0].action, "link")
  assert_eq(report.tasks[0].pkg, "demo")
  assert_eq(report.tasks[0].target, "wasm")
  assert_eq(report.tasks[0].total_us, 550.0)
  assert_eq(report.tasks[0].count, 1)
  assert_eq(report.tasks[1].desc, "build demo (wasm)")
  assert_eq(report.tasks[1].total_us, 250.0)
}

///|
test "task_fields parses quoted and unquoted descriptions" {
  let (a, p, t) = task_fields("\"build owner/pkg (wasm-gc)\"")
  assert_eq(a, "build")
  assert_eq(p, "owner/pkg")
  assert_eq(t, "wasm-gc")
  let (a2, p2, t2) = task_fields("   ")
  assert_eq(a2, "")
  assert_eq(p2, "")
  assert_eq(t2, "")
}

///|
test "analyze_trace accepts a traceEvents wrapper and BOM" {
  let text = "\u{feff}{\"traceEvents\":" + sample_trace() + "}"
  let report = analyze_trace(text)
  assert_eq(report.total_us, 1000.0)
  assert_eq(report.phases.length(), 2)
}

///|
test "analyze_trace warns about unmatched spans" {
  let text =
    #|[
    #|{"name":"run_build","ph":"B","ts":0,"pid":1,"tid":0},
    #|{"name":"run_build","ph":"E","ts":10,"pid":1,"tid":0},
    #|{"name":"orphan","ph":"E","ts":20,"pid":1,"tid":3},
    #|{"name":"never_closed","ph":"B","ts":30,"pid":1,"tid":4}
    #|]
  let report = analyze_trace(text)
  assert_eq(report.total_us, 10.0)
  assert_eq(report.warnings.length(), 2)
  assert_true(report.warnings[0].contains("E event(s)"))
  assert_true(report.warnings[1].contains("B event(s)"))
}

///|
test "invalid JSON becomes a TraceError" {
  let mut caught = ""
  try {
    let _ = analyze_trace("{not json")
  } catch {
    TraceError(message) => caught = message
  }
  assert_true(caught.contains("invalid JSON"))
}

///|
test "non-trace JSON is rejected" {
  let mut caught = ""
  try {
    let _ = analyze_trace("{\"hello\":1}")
  } catch {
    TraceError(message) => caught = message
  }
  assert_true(caught.contains("trace must be"))
}

///|
test "compare_reports computes a total-time diff" {
  let baseline = analyze_trace(sample_trace())
  let slower_text = sample_trace().replace_all(
    old="\"ts\":1000",
    new="\"ts\":2000",
  )
  let current = analyze_trace(slower_text)
  let diff = compare_reports(baseline, current)
  assert_eq(diff.schema, diff_schema)
  assert_eq(diff.baseline_total_us, 1000.0)
  assert_eq(diff.current_total_us, 2000.0)
  assert_eq(diff.delta_us, 1000.0)
  assert_eq(diff.delta_pct, 100.0)
  assert_eq(diff.tasks.length(), 0)
}

///|
test "compare_reports reports changed task groups only" {
  let baseline = analyze_trace(sample_trace())
  let slower_text = sample_trace().replace_all(
    old="\"ts\":850",
    new="\"ts\":950",
  )
  let current = analyze_trace(slower_text)
  let diff = compare_reports(baseline, current)
  assert_eq(diff.delta_us, 0.0)
  assert_eq(diff.tasks.length(), 1)
  assert_eq(diff.tasks[0].desc, "link demo (wasm)")
  assert_eq(diff.tasks[0].baseline_us, 550.0)
  assert_eq(diff.tasks[0].current_us, 650.0)
  assert_eq(diff.tasks[0].delta_us, 100.0)
}

///|
test "renderers and JSON serialization cover the report" {
  let report = analyze_trace(sample_trace())
  let text = render_report_text(report, 1)
  assert_true(text.contains("MoonXray - build trace report"))
  assert_true(text.contains("phase_b"))
  assert_true(text.contains("link  demo  [wasm]"))
  assert_true(text.contains("1 more group"))
  let markdown = render_report_markdown(report, 2)
  assert_true(markdown.contains("| `phase_b` |"))
  let json_text = report_json_string(report)
  let parsed = report_from_json_text(json_text)
  assert_eq(parsed.total_us, report.total_us)
  assert_eq(parsed.phases.length(), report.phases.length())
  assert_eq(parsed.tasks.length(), report.tasks.length())
}

///|
test "diff renderers cover both directions" {
  let baseline = analyze_trace(sample_trace())
  let slower_text = sample_trace().replace_all(
    old="\"ts\":1000",
    new="\"ts\":2000",
  )
  let current = analyze_trace(slower_text)
  let diff = compare_reports(baseline, current)
  let text = render_diff_text(diff, 2)
  assert_true(text.contains("+1.00 ms"))
  assert_true(text.contains("+100.00%"))
  let markdown = render_diff_markdown(diff, 2)
  assert_true(markdown.contains("# MoonXray build diff"))
  let roundtrip = try {
    let parsed : DiffReport = @json.from_json(
      @json.parse(diff_json_string(diff)),
    )
    parsed.delta_us
  } catch {
    _ => -1.0
  }
  assert_eq(roundtrip, 1000.0)
}

///|
test "load_report reads the captured real native-build trace" {
  let report = load_report("fixtures/sample-native-build.trace.json")
  assert_true(report.total_us > 100000.0)
  assert_eq(report.phase_root, "run_build_rr")
  assert_eq(report.n2_task_count, 8)
  assert_eq(report.warnings.length(), 0)
  assert_eq(report.phases[0].name, "execute_build")
  assert_eq(report.tasks[0].action, "link")
  assert_eq(report.tasks[0].target, "native")
  let roundtrip = report_from_json_text(report_json_string(report))
  assert_eq(roundtrip.total_us, report.total_us)
  assert_eq(roundtrip.tasks.length(), report.tasks.length())
}

///|
test "phase breakdown ignores same-depth spans outside the container" {
  let text =
    #|[
    #|{"name":"run_build","ph":"B","ts":0,"pid":1,"tid":0},
    #|{"name":"run_build_rr","ph":"B","ts":10,"pid":1,"tid":0},
    #|{"name":"only_phase","ph":"B","ts":20,"pid":1,"tid":0},
    #|{"name":"only_phase","ph":"E","ts":90,"pid":1,"tid":0},
    #|{"name":"run_build_rr","ph":"E","ts":100,"pid":1,"tid":0},
    #|{"name":"other_block","ph":"B","ts":110,"pid":1,"tid":0},
    #|{"name":"leaked_phase","ph":"B","ts":120,"pid":1,"tid":0},
    #|{"name":"leaked_phase","ph":"E","ts":150,"pid":1,"tid":0},
    #|{"name":"other_block","ph":"E","ts":190,"pid":1,"tid":0},
    #|{"name":"run_build","ph":"E","ts":200,"pid":1,"tid":0}
    #|]
  let report = analyze_trace(text)
  assert_eq(report.phase_root, "run_build_rr")
  assert_eq(report.phases.length(), 1)
  assert_eq(report.phases[0].name, "only_phase")
  assert_eq(report.phases[0].us, 70.0)
  assert_eq(report.unaccounted_us, 20.0)
}

///|
test "warnings surface multiple run_build roots and missing n2 desc" {
  let text =
    #|[
    #|{"name":"run_build","ph":"B","ts":0,"pid":1,"tid":0},
    #|{"name":"run_build","ph":"E","ts":100,"pid":1,"tid":0},
    #|{"name":"run_build","ph":"B","ts":200,"pid":1,"tid":1},
    #|{"name":"run_build","ph":"E","ts":300,"pid":1,"tid":1},
    #|{"name":"n2.task","ph":"B","ts":10,"pid":1,"tid":2},
    #|{"name":"n2.task","ph":"E","ts":20,"pid":1,"tid":2}
    #|]
  let report = analyze_trace(text)
  let mut has_roots = false
  let mut has_missing = false
  for w in report.warnings {
    if w.contains("run_build spans found") {
      has_roots = true
    }
    if w.contains("no args.desc") {
      has_missing = true
    }
  }
  assert_true(has_roots)
  assert_true(has_missing)
  assert_eq(report.total_us, 100.0)
  assert_eq(report.n2_task_count, 1)
  assert_eq(report.tasks[0].desc, "")
}

///|
test "complete X events and an empty trace are handled without crashing" {
  let text =
    #|[
    #|{"name":"run_build","ph":"B","ts":0,"pid":1,"tid":0},
    #|{"name":"helper","ph":"X","ts":10,"pid":1,"tid":0,"dur":25},
    #|{"name":"run_build","ph":"E","ts":100,"pid":1,"tid":0}
    #|]
  let report = analyze_trace(text)
  assert_eq(report.total_us, 100.0)
  assert_eq(report.span_count, 2)
  assert_eq(report.thread_count, 1)
  let empty = analyze_trace("[]")
  assert_eq(empty.total_us, 0.0)
  assert_eq(empty.warnings.length(), 1)
  assert_true(empty.warnings[0].contains("no B/E or X spans"))
}
