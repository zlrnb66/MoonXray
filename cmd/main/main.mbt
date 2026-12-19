///|
fn usage() -> String {
  let sb = StringBuilder()
  sb.write_string(
    "MoonXray \{@lib.moonxray_version} - MoonBit build trace analyzer\n\n",
  )
  sb.write_string("USAGE\n")
  sb.write_string("  moonxray report [trace.json] [options]\n")
  sb.write_string("  moonxray diff <baseline> <current> [options]\n")
  sb.write_string("  moonxray --help | --version\n\n")
  sb.write_string("COMMANDS\n")
  sb.write_string("  report   Summarize one `moon build --trace` trace\n")
  sb.write_string(
    "  diff     Compare two reports (or raw traces); optionally gate on regression\n\n",
  )
  sb.write_string("OPTIONS (both commands)\n")
  sb.write_string("  --top <N>        Task groups to show (default 10)\n")
  sb.write_string("  --format <fmt>   text | markdown | json (default text)\n")
  sb.write_string("  --json           Shorthand for --format json\n")
  sb.write_string("  --md             Shorthand for --format markdown\n\n")
  sb.write_string("DIFF GATE OPTIONS\n")
  sb.write_string(
    "  --max-regression-ms <N>   Exit 1 when total time grew by more than N ms\n",
  )
  sb.write_string(
    "  --max-regression-pct <N>  Exit 1 when total time grew by more than N %\n",
  )
  sb.write_string(
    "  If both are given, exceeding either one fails the gate.\n\n",
  )
  sb.write_string("EXAMPLES\n")
  sb.write_string("  moon build --trace\n")
  sb.write_string("  moonxray report trace.json\n")
  sb.write_string(
    "  moonxray report trace.json --format json > baseline.json\n",
  )
  sb.write_string(
    "  moonxray diff baseline.json trace.json --max-regression-ms 500\n",
  )
  sb.write_string("  moonxray report trace.json --format markdown\n\n")
  sb.write_string(
    "Exit codes: 0 success, 1 regression gate failed, 2 usage/input error.\n",
  )
  sb.to_string()
}

///|
fn fail_usage(message : String) -> Unit {
  println("error: \{message}\n")
  println(usage())
  @env.exit(2)
}

///|
fn parse_top(text : String) -> Int32 {
  let parsed = Some(@string.parse_int(text)) catch { _ => None }
  match parsed {
    Some(n) =>
      if n > 0 {
        n
      } else {
        fail_usage("--top must be a positive integer, got \{text}")
        0
      }
    None => {
      fail_usage("--top expects a positive integer, got \{text}")
      0
    }
  }
}

///|
fn parse_threshold(text : String, flag : String) -> Double {
  let parsed = Some(@string.parse_double(text)) catch { _ => None }
  match parsed {
    Some(x) =>
      if x >= 0.0 {
        x
      } else {
        fail_usage("\{flag} must be non-negative, got \{text}")
        0.0
      }
    None => {
      fail_usage("\{flag} expects a number, got \{text}")
      0.0
    }
  }
}

///|
fn is_format(s : String) -> Bool {
  s == "text" || s == "markdown" || s == "json"
}

///|
fn run_report(args : ArrayView[String]) -> Unit {
  let mut path = ""
  let mut top = 10
  let mut format = "text"
  let mut i = 0
  let mut want_help = false
  while i < args.length() {
    let a = args[i]
    if a == "--help" || a == "-h" {
      want_help = true
      i += 1
    } else if a == "--top" {
      if i + 1 >= args.length() {
        fail_usage("--top requires a value")
      }
      top = parse_top(args[i + 1])
      i += 2
    } else if a == "--format" {
      if i + 1 >= args.length() {
        fail_usage("--format requires text, markdown or json")
      }
      if !is_format(args[i + 1]) {
        fail_usage("unknown format: \{args[i + 1]}")
      }
      format = args[i + 1]
      i += 2
    } else if a == "--json" {
      format = "json"
      i += 1
    } else if a == "--md" || a == "--markdown" {
      format = "markdown"
      i += 1
    } else if a.has_prefix("-") {
      fail_usage("unknown option for report: \{a}")
    } else if path == "" {
      path = a
      i += 1
    } else {
      fail_usage("report accepts at most one trace path (got extra: \{a})")
    }
  }
  if want_help {
    println(usage())
    return
  }
  if path == "" {
    path = "trace.json"
  }
  try {
    let report = @lib.analyze_trace(@lib.read_text_file(path))
    if format == "json" {
      println(@lib.report_json_string(report))
    } else if format == "markdown" {
      println(@lib.render_report_markdown(report, top))
    } else {
      println(@lib.render_report_text(report, top))
    }
  } catch {
    @lib.TraceError(msg) => {
      println("error: \{msg}")
      @env.exit(2)
    }
  }
}

///|
fn run_diff(args : ArrayView[String]) -> Unit {
  let mut baseline_path = ""
  let mut current_path = ""
  let mut top = 10
  let mut format = "text"
  let mut max_ms : Double? = None
  let mut max_pct : Double? = None
  let mut i = 0
  let mut want_help = false
  while i < args.length() {
    let a = args[i]
    if a == "--help" || a == "-h" {
      want_help = true
      i += 1
    } else if a == "--top" {
      if i + 1 >= args.length() {
        fail_usage("--top requires a value")
      }
      top = parse_top(args[i + 1])
      i += 2
    } else if a == "--format" {
      if i + 1 >= args.length() {
        fail_usage("--format requires text, markdown or json")
      }
      if !is_format(args[i + 1]) {
        fail_usage("unknown format: \{args[i + 1]}")
      }
      format = args[i + 1]
      i += 2
    } else if a == "--json" {
      format = "json"
      i += 1
    } else if a == "--md" || a == "--markdown" {
      format = "markdown"
      i += 1
    } else if a == "--max-regression-ms" {
      if i + 1 >= args.length() {
        fail_usage("--max-regression-ms requires a value")
      }
      max_ms = Some(parse_threshold(args[i + 1], "--max-regression-ms"))
      i += 2
    } else if a == "--max-regression-pct" {
      if i + 1 >= args.length() {
        fail_usage("--max-regression-pct requires a value")
      }
      max_pct = Some(parse_threshold(args[i + 1], "--max-regression-pct"))
      i += 2
    } else if a.has_prefix("-") {
      fail_usage("unknown option for diff: \{a}")
    } else if baseline_path == "" {
      baseline_path = a
      i += 1
    } else if current_path == "" {
      current_path = a
      i += 1
    } else {
      fail_usage("diff accepts exactly two paths (got extra: \{a})")
    }
  }
  if want_help {
    println(usage())
    return
  }
  if baseline_path == "" || current_path == "" {
    fail_usage("diff requires <baseline> and <current>")
  }
  try {
    let baseline = @lib.load_report(baseline_path)
    let current = @lib.load_report(current_path)
    let diff = @lib.compare_reports(baseline, current)
    if format == "json" {
      println(@lib.diff_json_string(diff))
    } else if format == "markdown" {
      println(@lib.render_diff_markdown(diff, top))
    } else {
      println(@lib.render_diff_text(diff, top))
    }
    let mut gate_set = false
    let mut gate_failed = false
    match max_ms {
      Some(ms) => {
        gate_set = true
        if diff.delta_us > ms * 1000.0 {
          gate_failed = true
        }
      }
      None => ()
    }
    match max_pct {
      Some(pct) => {
        gate_set = true
        if diff.delta_pct > pct {
          gate_failed = true
        }
      }
      None => ()
    }
    if gate_set {
      if gate_failed {
        println(
          "\nREGRESSION GATE: FAIL (delta \{@lib.fmt_ms(diff.delta_us)}, \{@lib.fmt_pct(diff.delta_pct)})",
        )
        @env.exit(1)
      } else {
        println(
          "\nREGRESSION GATE: PASS (delta \{@lib.fmt_ms(diff.delta_us)}, \{@lib.fmt_pct(diff.delta_pct)})",
        )
      }
    }
  } catch {
    @lib.TraceError(msg) => {
      println("error: \{msg}")
      @env.exit(2)
    }
  }
}

///|
fn main {
  let args = @env.args()
  if args.length() < 2 {
    println(usage())
    @env.exit(2)
  }
  let cmd = args[1]
  if cmd == "report" || cmd == "r" {
    run_report(args[2:])
  } else if cmd == "diff" || cmd == "d" {
    run_diff(args[2:])
  } else if cmd == "help" || cmd == "--help" || cmd == "-h" {
    println(usage())
  } else if cmd == "version" || cmd == "--version" || cmd == "-V" {
    println("moonxray \{@lib.moonxray_version}")
  } else {
    println("error: unknown command: \{cmd}\n")
    println(usage())
    @env.exit(2)
  }
}
