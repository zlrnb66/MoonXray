///|
/// Errors raised by MoonXray's trace loader, parser and analyzers.
pub suberror TraceError {
  TraceError(String)
}

///|
/// One direct child of the build container span (for example `execute_build`).
/// Times are in microseconds, matching Chrome Trace Event Format.
#derive(@json.ToJson, @json.FromJson)
pub(all) struct Phase {
  name : String
  cat : String
  start_us : Double
  us : Double
  pct : Double
}

///|
/// All `n2.task` spans that share the same description, aggregated.
#derive(@json.ToJson, @json.FromJson)
pub(all) struct TaskGroup {
  desc : String
  action : String
  pkg : String
  target : String
  count : Int32
  total_us : Double
  max_us : Double
}

///|
/// A complete report for one `moon build --trace` trace.
///
/// `total_us` is the duration of the outermost `run_build` span (or the
/// envelope of all spans when that span is absent). `phase_total_us` is the
/// duration of the container chosen for the phase breakdown; percentages in
/// `phases` are relative to it. All times are microseconds.
#derive(@json.ToJson, @json.FromJson)
pub(all) struct Report {
  schema : String
  total_us : Double
  phase_root : String
  phase_total_us : Double
  unaccounted_us : Double
  event_count : Int32
  span_count : Int32
  thread_count : Int32
  n2_task_count : Int32
  n2_task_total_us : Double
  peak_task_concurrency : Int32
  phases : Array[Phase]
  tasks : Array[TaskGroup]
  warnings : Array[String]
}

///|
/// One task description's change between two reports.
#derive(@json.ToJson, @json.FromJson)
pub(all) struct TaskDelta {
  desc : String
  action : String
  pkg : String
  target : String
  baseline_us : Double
  current_us : Double
  delta_us : Double
  baseline_count : Int32
  current_count : Int32
}

///|
/// Result of comparing two reports.
#derive(@json.ToJson, @json.FromJson)
pub(all) struct DiffReport {
  schema : String
  baseline_total_us : Double
  current_total_us : Double
  delta_us : Double
  delta_pct : Double
  tasks : Array[TaskDelta]
}

///|
pub let report_schema : String = "moonxray.report.v1"

///|
pub let diff_schema : String = "moonxray.diff.v1"

///|
pub let moonxray_version : String = "0.1.0"
