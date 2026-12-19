///|
/// Compare two reports by total build time and aggregated n2.task groups.
///
/// Task matching is by `desc` (the task description recorded by `moon
/// build --trace`). Tasks that only exist in one report are reported with 0
/// on the other side. Deltas are `current - baseline`; positive means slower.
/// The returned `tasks` array contains only groups whose time or count changed.
pub fn compare_reports(baseline : Report, current : Report) -> DiffReport {
  let delta_us = current.total_us - baseline.total_us
  let delta_pct = if baseline.total_us > 0.0 {
    delta_us / baseline.total_us * 100.0
  } else {
    0.0
  }
  let base_map : Map[String, TaskGroup] = Map([])
  for t in baseline.tasks {
    base_map.set(t.desc, t)
  }
  let cur_map : Map[String, TaskGroup] = Map([])
  for t in current.tasks {
    cur_map.set(t.desc, t)
  }
  let seen : Map[String, Bool] = Map([])
  let deltas : Array[TaskDelta] = []
  for t in baseline.tasks {
    seen.set(t.desc, true)
    let cur = match cur_map.get(t.desc) {
      Some(c) => c
      None =>
        {
          desc: t.desc,
          action: t.action,
          pkg: t.pkg,
          target: t.target,
          count: 0,
          total_us: 0.0,
          max_us: 0.0,
        }
    }
    let delta = cur.total_us - t.total_us
    deltas.push({
      desc: t.desc,
      action: t.action,
      pkg: t.pkg,
      target: t.target,
      baseline_us: t.total_us,
      current_us: cur.total_us,
      delta_us: delta,
      baseline_count: t.count,
      current_count: cur.count,
    })
  }
  for t in current.tasks {
    if !seen.contains(t.desc) {
      deltas.push({
        desc: t.desc,
        action: t.action,
        pkg: t.pkg,
        target: t.target,
        baseline_us: 0.0,
        current_us: t.total_us,
        delta_us: t.total_us,
        baseline_count: 0,
        current_count: t.count,
      })
    }
  }
  let changed = deltas.filter(fn(t) {
    t.delta_us != 0.0 || t.baseline_count != t.current_count
  })
  changed.sort_by(fn(a, b) {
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
  {
    schema: diff_schema,
    baseline_total_us: baseline.total_us,
    current_total_us: current.total_us,
    delta_us,
    delta_pct,
    tasks: changed,
  }
}
