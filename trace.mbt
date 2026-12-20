///|
/// An event after the small amount of filtering needed for pairing.
priv struct RawEvent {
  name : String
  cat : String
  ph : String
  ts : Double
  dur : Double
  pid : Int32
  tid : Int32
  args : Map[String, Json]
  seq : Int32
}

///|
/// A paired Chrome Trace interval (B/E pair or X event).
priv struct Span {
  name : String
  cat : String
  ts : Double
  dur : Double
  pid : Int32
  tid : Int32
  depth : Int32
  args : Map[String, Json]
}

///|
fn field_string(m : Map[String, Json], key : String) -> String {
  match m.get(key) {
    Some(String(s)) => s
    _ => ""
  }
}

///|
fn field_number_or(
  m : Map[String, Json],
  key : String,
  fallback : Double,
) -> Double {
  match m.get(key) {
    Some(Number(n, ..)) => n
    _ => fallback
  }
}

///|
fn raw_event_of_json(j : Json, seq : Int32) -> RawEvent? {
  match j {
    Object(m) => {
      let name = field_string(m, "name")
      let ph = field_string(m, "ph")
      if name == "" || ph == "" {
        None
      } else {
        match m.get("ts") {
          Some(Number(ts, ..)) => {
            let cat = field_string(m, "cat")
            let dur = field_number_or(m, "dur", 0.0)
            let pid = field_number_or(m, "pid", 1.0).to_int()
            let tid = field_number_or(m, "tid", 0.0).to_int()
            let args = match m.get("args") {
              Some(Object(a)) => a
              _ => Map([])
            }
            Some({ name, cat, ph, ts, dur, pid, tid, args, seq, })
          }
          _ => None
        }
      }
    }
    _ => None
  }
}

///|
/// Compare raw events chronologically; `seq` is the original order tie-break.
fn raw_event_cmp(a : RawEvent, b : RawEvent) -> Int32 {
  if a.ts < b.ts {
    -1
  } else if a.ts > b.ts {
    1
  } else if a.seq < b.seq {
    -1
  } else if a.seq > b.seq {
    1
  } else {
    0
  }
}

///|
/// Pair B/E events per (pid, tid) using the usual Chrome Trace stack discipline.
/// Returns (spans, unmatched E observations, unclosed B observations).
fn build_spans(raw : Array[RawEvent]) -> (Array[Span], Int32, Int32) {
  let stacks : Map[String, Array[RawEvent]] = Map([])
  let spans : Array[Span] = []
  let mut unmatched_e = 0
  for e in raw {
    match e.ph {
      "B" => {
        let key = "\{e.pid}:\{e.tid}"
        match stacks.get(key) {
          Some(st) => st.push(e)
          None => stacks.set(key, [e])
        }
      }
      "E" => {
        let key = "\{e.pid}:\{e.tid}"
        match stacks.get(key) {
          Some(st) =>
            match st.pop() {
              Some(b) => {
                let dur = e.ts - b.ts
                spans.push({
                  name: b.name,
                  cat: b.cat,
                  ts: b.ts,
                  dur: if dur > 0.0 {
                    dur
                  } else {
                    0.0
                  },
                  pid: b.pid,
                  tid: b.tid,
                  depth: st.length(),
                  args: b.args,
                })
              }
              None => unmatched_e += 1
            }
          None => unmatched_e += 1
        }
      }
      "X" =>
        spans.push({
          name: e.name,
          cat: e.cat,
          ts: e.ts,
          dur: if e.dur > 0.0 {
            e.dur
          } else {
            0.0
          },
          pid: e.pid,
          tid: e.tid,
          depth: 0,
          args: e.args,
        })
      _ => ()
    }
  }
  let mut unclosed = 0
  for _, st in stacks {
    unclosed += st.length()
  }
  (spans, unmatched_e, unclosed)
}

///|
fn largest_span_named(spans : Array[Span], name : String) -> Span? {
  let mut best : Span? = None
  for s in spans {
    if s.name == name {
      match best {
        None => best = Some(s)
        Some(b) => if s.dur > b.dur { best = Some(s) }
      }
    }
  }
  best
}

///|
fn largest_span(spans : Array[Span]) -> Span? {
  let mut best : Span? = None
  for s in spans {
    match best {
      None => best = Some(s)
      Some(b) => if s.dur > b.dur { best = Some(s) }
    }
  }
  best
}

///|
/// The span whose direct children make the most useful phase breakdown.
/// Moon's build pipeline wraps everything in run_build ->
/// run_build_internal -> run_build_rr; prefer the innermost of those.
fn find_phase_container(spans : Array[Span]) -> Span? {
  match largest_span_named(spans, "run_build_rr") {
    Some(s) => Some(s)
    None =>
      match largest_span_named(spans, "run_build_internal") {
        Some(s) => Some(s)
        None =>
          match largest_span_named(spans, "run_build") {
            Some(s) => Some(s)
            None => largest_span(spans)
          }
      }
  }
}

///|
/// `moon build --trace` stores the task description as a JSON-quoted string.
fn unquote_desc(desc : String) -> String {
  match desc.strip_prefix("\"") {
    Some(v) =>
      match v.strip_suffix("\"") {
        Some(w) => w.to_owned()
        None => desc
      }
    None => desc
  }
}

///|
/// Best-effort split of `"build owner/pkg (wasm)"` into action, package and target.
/// Returns (action, package, target); fields that cannot be parsed stay empty.
fn task_fields(desc : String) -> (String, String, String) {
  let trimmed = unquote_desc(desc)
  let mut action = ""
  let mut rest = trimmed
  match trimmed.split_once(" ") {
    Some((a, r)) => {
      action = a.to_owned()
      rest = r.trim().to_owned()
    }
    None => ()
  }
  let mut pkg = rest
  let mut target = ""
  if rest.has_suffix(")") {
    match rest.find(" (") {
      Some(i) => {
        pkg = rest[:i].to_owned()
        target = rest[i + 2:rest.length() - 1].to_owned()
      }
      None => ()
    }
  }
  (action, pkg, target)
}

///|
fn span_task_desc(s : Span) -> String {
  match s.args.get("desc") {
    Some(String(v)) => unquote_desc(v)
    _ => ""
  }
}

///|
/// Compute the maximum number of simultaneously active `n2.task` spans.
fn peak_task_concurrency(tasks : Array[Span]) -> Int32 {
  let events : Array[(Double, Int32)] = []
  for t in tasks {
    events.push((t.ts, 1))
    events.push((t.ts + t.dur, -1))
  }
  events.sort_by(fn(a, b) {
    if a.0 < b.0 {
      -1
    } else if a.0 > b.0 {
      1
    } else if a.1 < b.1 {
      -1
    } else if a.1 > b.1 {
      1
    } else {
      0
    }
  })
  let mut current = 0
  let mut peak = 0
  for e in events {
    current += e.1
    if current > peak {
      peak = current
    }
  }
  peak
}

///|
/// Strip a UTF-8 BOM some Windows shells add when redirecting command output.
fn strip_bom(text : String) -> String {
  match text.strip_prefix("\u{feff}") {
    Some(v) => v.to_owned()
    None => text
  }
}

///|
/// Analyze the text of a Chrome Trace Event JSON file produced by
/// `moon build --trace`.
///
/// Accepts either a top-level JSON array of events or an object with a
/// `traceEvents` array. Malformed individual events are skipped and reported
/// in `warnings`.
pub fn analyze_trace(text : String) -> Report raise TraceError {
  let text = strip_bom(text)
  let root = @json.parse(text) catch {
    e => raise TraceError("invalid JSON: \{e}")
  }
  let events = match root {
    Array(a) => a
    Object(m) =>
      match m.get("traceEvents") {
        Some(Array(a)) => a
        _ =>
          raise TraceError(
            "trace must be a JSON array of events or an object with traceEvents",
          )
      }
    _ =>
      raise TraceError(
        "trace must be a JSON array of events or an object with traceEvents",
      )
  }
  let raw : Array[RawEvent] = []
  let mut skipped = 0
  for i, j in events {
    match j {
      Object(m) => {
        let ph = field_string(m, "ph")
        // Metadata (M) and instant (i) events are not durations; ignore them.
        if ph == "B" || ph == "E" || ph == "X" {
          match raw_event_of_json(j, i) {
            Some(e) => raw.push(e)
            None => skipped += 1
          }
        }
      }
      _ => skipped += 1
    }
  }
  raw.sort_by(raw_event_cmp)
  let (spans, unmatched_e, unclosed) = build_spans(raw)

  let warnings : Array[String] = []
  if skipped > 0 {
    warnings.push("\{skipped} malformed event(s) skipped")
  }
  if unmatched_e > 0 {
    warnings.push("\{unmatched_e} E event(s) without a matching B event")
  }
  if unclosed > 0 {
    warnings.push("\{unclosed} B event(s) without a matching E event")
  }

  let mut run_build_count = 0
  for s in spans {
    if s.name == "run_build" {
      run_build_count += 1
    }
  }
  if run_build_count > 1 {
    warnings.push(
      "\{run_build_count} run_build spans found; using the longest one",
    )
  }

  let root_span = largest_span_named(spans, "run_build")
  let mut total_us = 0.0
  match root_span {
    Some(r) => total_us = r.dur
    None =>
      match largest_span(spans) {
        Some(s) =>
          if spans.length() > 0 {
            let mut min_ts = s.ts
            let mut max_end = s.ts + s.dur
            for x in spans {
              if x.ts < min_ts {
                min_ts = x.ts
              }
              if x.ts + x.dur > max_end {
                max_end = x.ts + x.dur
              }
            }
            total_us = max_end - min_ts
            warnings.push(
              "no run_build span; total is the envelope of all spans",
            )
          }
        None => warnings.push("no B/E or X spans found")
      }
  }

  let threads : Map[String, Bool] = Map([])
  for s in spans {
    threads.set("\{s.pid}:\{s.tid}", true)
  }

  let n2_spans : Array[Span] = spans.filter(fn(s) { s.name == "n2.task" })
  let n2_task_count = n2_spans.length()
  let mut n2_task_total_us = 0.0
  for s in n2_spans {
    n2_task_total_us += s.dur
  }
  let peak = peak_task_concurrency(n2_spans)

  // Aggregate n2.task spans by description.
  // Map value tuple: (total_us, count, max_us).
  let task_stats : Map[String, (Double, Int32, Double)] = Map([])
  let mut missing_desc = 0
  for s in n2_spans {
    let desc = span_task_desc(s)
    if desc == "" {
      missing_desc += 1
    }
    match task_stats.get(desc) {
      Some((total, count, max_us)) => {
        let new_max = if s.dur > max_us { s.dur } else { max_us }
        task_stats.set(desc, (total + s.dur, count + 1, new_max))
      }
      None => task_stats.set(desc, (s.dur, 1, s.dur))
    }
  }
  if missing_desc > 0 {
    warnings.push(
      "\{missing_desc} n2.task span(s) have no args.desc; grouped under an empty description",
    )
  }
  let tasks : Array[TaskGroup] = []
  for desc, (total, count, max_us) in task_stats {
    let (action, pkg, target) = task_fields(desc)
    tasks.push({ desc, action, pkg, target, count, total_us: total, max_us, })
  }
  tasks.sort_by(fn(a, b) {
    if a.total_us > b.total_us {
      -1
    } else if a.total_us < b.total_us {
      1
    } else if a.desc < b.desc {
      -1
    } else if a.desc > b.desc {
      1
    } else {
      0
    }
  })

  // Phase breakdown: direct children of the container on its own thread.
  let phases : Array[Phase] = []
  let mut phase_root = ""
  let mut phase_total_us = 0.0
  let mut unaccounted_us = 0.0
  match find_phase_container(spans) {
    Some(c) => {
      phase_root = c.name
      phase_total_us = c.dur
      let c_end = c.ts + c.dur
      let eps = 0.001
      let children : Array[Span] = spans.filter(fn(s) {
        s.tid == c.tid &&
        s.pid == c.pid &&
        s.depth == c.depth + 1 &&
        s.ts >= c.ts - eps &&
        s.ts + s.dur <= c_end + eps
      })
      children.sort_by(fn(a, b) {
        if a.ts < b.ts {
          -1
        } else if a.ts > b.ts {
          1
        } else {
          0
        }
      })
      let mut child_sum = 0.0
      for s in children {
        child_sum += s.dur
        let pct = if c.dur > 0.0 { s.dur / c.dur * 100.0 } else { 0.0 }
        phases.push({
          name: s.name,
          cat: s.cat,
          start_us: s.ts - c.ts,
          us: s.dur,
          pct,
        })
      }
      unaccounted_us = if c.dur > child_sum { c.dur - child_sum } else { 0.0 }
      phases.sort_by(fn(a, b) {
        if a.us > b.us {
          -1
        } else if a.us < b.us {
          1
        } else if a.start_us < b.start_us {
          -1
        } else if a.start_us > b.start_us {
          1
        } else {
          0
        }
      })
    }
    None => ()
  }

  {
    schema: report_schema,
    total_us,
    phase_root,
    phase_total_us,
    unaccounted_us,
    event_count: events.length(),
    span_count: spans.length(),
    thread_count: threads.length(),
    n2_task_count,
    n2_task_total_us,
    peak_task_concurrency: peak,
    phases,
    tasks,
    warnings,
  }
}
