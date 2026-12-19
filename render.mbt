///|
fn fmt_2(x : Double) -> String {
  let scaled = (x * 100.0).round().to_int64()
  let negative = scaled < 0
  let abs_scaled = if negative { -scaled } else { scaled }
  let whole = abs_scaled / 100
  let frac = abs_scaled % 100
  let frac_text = if frac < 10 { "0\{frac}" } else { "\{frac}" }
  let sign = if negative { "-" } else { "" }
  "\{sign}\{whole}.\{frac_text}"
}

///|
pub fn fmt_ms(us : Double) -> String {
  "\{fmt_2(us / 1000.0)} ms"
}

///|
pub fn fmt_pct(pct : Double) -> String {
  "\{fmt_2(pct)}%"
}

///|
fn fmt_signed_ms(us : Double) -> String {
  if us > 0.0 {
    "+" + fmt_ms(us)
  } else if us < 0.0 {
    "-" + fmt_ms(-us)
  } else {
    fmt_ms(0.0)
  }
}

///|
fn fmt_signed_pct(pct : Double) -> String {
  if pct > 0.0 {
    "+" + fmt_pct(pct)
  } else if pct < 0.0 {
    "-" + fmt_pct(-pct)
  } else {
    fmt_pct(0.0)
  }
}

///|
fn pad_end(s : String, width : Int32) -> String {
  let sb = StringBuilder()
  sb.write_string(s)
  let mut len = s.length()
  while len < width {
    sb.write_string(" ")
    len += 1
  }
  sb.to_string()
}

///|
fn task_label(t : TaskGroup) -> String {
  if t.action == "" {
    t.desc
  } else if t.pkg == "" {
    t.action
  } else if t.target == "" {
    "\{t.action}  \{t.pkg}"
  } else {
    "\{t.action}  \{t.pkg}  [\{t.target}]"
  }
}

///|
/// Render a compact terminal report.
pub fn render_report_text(report : Report, top : Int32) -> String {
  let sb = StringBuilder()
  sb.write_string("MoonXray - build trace report\n\n")
  sb.write_string("Build total   \{fmt_ms(report.total_us)}\n")
  sb.write_string(
    "Phase root    \{report.phase_root} (\{fmt_ms(report.phase_total_us)})\n",
  )
  sb.write_string(
    "Events \{report.event_count} | spans \{report.span_count} | threads \{report.thread_count} | n2 tasks \{report.n2_task_count}\n",
  )
  sb.write_string("\nPhase breakdown\n")
  if report.phases.length() == 0 {
    sb.write_string("  (no phase breakdown available)\n")
  } else {
    for p in report.phases {
      sb.write_string(
        "  \{pad_end(fmt_ms(p.us), 12)} \{pad_end(fmt_pct(p.pct), 8)} \{p.name}\n",
      )
    }
    let gap_pct = if report.phase_total_us > 0.0 {
      report.unaccounted_us / report.phase_total_us * 100.0
    } else {
      0.0
    }
    sb.write_string(
      "  \{pad_end(fmt_ms(report.unaccounted_us), 12)} \{pad_end(fmt_pct(gap_pct), 8)} (unaccounted gaps)\n",
    )
  }
  sb.write_string("\nSlowest task groups by total time\n")
  let task_shown = if top < 0 { 0 } else { top }
  if report.tasks.length() == 0 {
    sb.write_string("  (no n2.task spans)\n")
  } else {
    for i, t in report.tasks {
      if i < task_shown {
        sb.write_string(
          "  \{pad_end(fmt_ms(t.total_us), 12)} \{task_label(t)}  x\{t.count}\n",
        )
      }
    }
    if report.tasks.length() > task_shown {
      sb.write_string(
        "  ... \{report.tasks.length() - task_shown} more group(s); use --top to show more\n",
      )
    }
    sb.write_string(
      "  n2.task time (sum) \{fmt_ms(report.n2_task_total_us)} | peak concurrency \{report.peak_task_concurrency}\n",
    )
  }
  if report.warnings.length() > 0 {
    sb.write_string("\nWarnings\n")
    for w in report.warnings {
      sb.write_string("  - \{w}\n")
    }
  }
  sb.to_string()
}

///|
/// Render a Markdown report suitable for a pull request comment or README.
pub fn render_report_markdown(report : Report, top : Int32) -> String {
  let sb = StringBuilder()
  sb.write_string("# MoonXray build report\n\n")
  sb.write_string("- **Build total:** \{fmt_ms(report.total_us)}\n")
  sb.write_string(
    "- **Phase root:** `\{report.phase_root}` (\{fmt_ms(report.phase_total_us)})\n",
  )
  sb.write_string(
    "- **Trace:** \{report.event_count} events, \{report.span_count} spans, \{report.thread_count} threads, \{report.n2_task_count} n2 tasks\n\n",
  )
  sb.write_string("## Phase breakdown\n\n")
  if report.phases.length() == 0 {
    sb.write_string("_No phase breakdown available._\n")
  } else {
    sb.write_string("| Phase | Time | Share |\n|---|---:|---:|\n")
    for p in report.phases {
      sb.write_string("| `\{p.name}` | \{fmt_ms(p.us)} | \{fmt_pct(p.pct)} |\n")
    }
    let gap_pct = if report.phase_total_us > 0.0 {
      report.unaccounted_us / report.phase_total_us * 100.0
    } else {
      0.0
    }
    sb.write_string(
      "| _unaccounted gaps_ | \{fmt_ms(report.unaccounted_us)} | \{fmt_pct(gap_pct)} |\n",
    )
  }
  sb.write_string("\n## Slowest task groups\n\n")
  let task_shown = if top < 0 { 0 } else { top }
  if report.tasks.length() == 0 {
    sb.write_string("_No n2.task spans._\n")
  } else {
    sb.write_string("| Task | Count | Total | Max |\n|---|---:|---:|---:|\n")
    for i, t in report.tasks {
      if i < task_shown {
        sb.write_string(
          "| `\{task_label(t)}` | \{t.count} | \{fmt_ms(t.total_us)} | \{fmt_ms(t.max_us)} |\n",
        )
      }
    }
    sb.write_string(
      "\nn2.task time (sum): **\{fmt_ms(report.n2_task_total_us)}**; peak concurrency: **\{report.peak_task_concurrency}**\n",
    )
  }
  if report.warnings.length() > 0 {
    sb.write_string("\n## Warnings\n\n")
    for w in report.warnings {
      sb.write_string("- \{w}\n")
    }
  }
  sb.to_string()
}

///|
/// Serialize a report to pretty-printed JSON (`moonxray.report.v1`).
pub fn report_json_string(report : Report) -> String {
  @json.to_json(report).stringify(indent=2)
}

///|
/// Render a terminal diff report. Task rows are sorted by absolute change.
pub fn render_diff_text(diff : DiffReport, top : Int32) -> String {
  let sb = StringBuilder()
  sb.write_string("MoonXray - build diff\n\n")
  sb.write_string("Baseline   \{fmt_ms(diff.baseline_total_us)}\n")
  sb.write_string("Current    \{fmt_ms(diff.current_total_us)}\n")
  sb.write_string(
    "Delta      \{fmt_signed_ms(diff.delta_us)} (\{fmt_signed_pct(diff.delta_pct)})\n",
  )
  sb.write_string("\nLargest task-group changes\n")
  let tasks = diff.tasks.copy()
  tasks.sort_by(fn(a, b) {
    let a_abs = if a.delta_us < 0.0 { -a.delta_us } else { a.delta_us }
    let b_abs = if b.delta_us < 0.0 { -b.delta_us } else { b.delta_us }
    if a_abs > b_abs {
      -1
    } else if a_abs < b_abs {
      1
    } else if a.desc < b.desc {
      -1
    } else if a.desc > b.desc {
      1
    } else {
      0
    }
  })
  let shown = if top < 0 { 0 } else { top }
  if tasks.length() == 0 {
    sb.write_string("  (no task-group changes)\n")
  } else {
    for i, t in tasks {
      if i < shown {
        let label = if t.action == "" {
          t.desc
        } else if t.target == "" {
          "\{t.action}  \{t.pkg}"
        } else {
          "\{t.action}  \{t.pkg}  [\{t.target}]"
        }
        sb.write_string(
          "  \{pad_end(fmt_signed_ms(t.delta_us), 14)} \{label}  (\{fmt_ms(t.baseline_us)} -> \{fmt_ms(t.current_us)})\n",
        )
      }
    }
    if tasks.length() > shown {
      sb.write_string("  ... \{tasks.length() - shown} more group(s)\n")
    }
  }
  sb.to_string()
}

///|
/// Render a Markdown diff report.
pub fn render_diff_markdown(diff : DiffReport, top : Int32) -> String {
  let sb = StringBuilder()
  sb.write_string("# MoonXray build diff\n\n")
  sb.write_string("| Metric | Value |\n|---|---:|\n")
  sb.write_string("| Baseline | \{fmt_ms(diff.baseline_total_us)} |\n")
  sb.write_string("| Current | \{fmt_ms(diff.current_total_us)} |\n")
  sb.write_string(
    "| Delta | \{fmt_signed_ms(diff.delta_us)} (\{fmt_signed_pct(diff.delta_pct)}) |\n\n",
  )
  sb.write_string("## Largest task-group changes\n\n")
  let tasks = diff.tasks.copy()
  tasks.sort_by(fn(a, b) {
    let a_abs = if a.delta_us < 0.0 { -a.delta_us } else { a.delta_us }
    let b_abs = if b.delta_us < 0.0 { -b.delta_us } else { b.delta_us }
    if a_abs > b_abs {
      -1
    } else if a_abs < b_abs {
      1
    } else {
      0
    }
  })
  let shown = if top < 0 { 0 } else { top }
  if tasks.length() == 0 {
    sb.write_string("_No task-group changes._\n")
  } else {
    sb.write_string(
      "| Task | Baseline | Current | Delta |\n|---|---:|---:|---:|\n",
    )
    for i, t in tasks {
      if i < shown {
        let label = if t.action == "" {
          t.desc
        } else if t.target == "" {
          "\{t.action} \{t.pkg}"
        } else {
          "\{t.action} \{t.pkg} [\{t.target}]"
        }
        sb.write_string(
          "| `\{label}` | \{fmt_ms(t.baseline_us)} | \{fmt_ms(t.current_us)} | \{fmt_signed_ms(t.delta_us)} |\n",
        )
      }
    }
  }
  sb.to_string()
}

///|
/// Serialize a diff to pretty-printed JSON (`moonxray.diff.v1`).
pub fn diff_json_string(diff : DiffReport) -> String {
  @json.to_json(diff).stringify(indent=2)
}
