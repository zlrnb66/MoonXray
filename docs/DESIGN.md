# MoonXray design notes

This document explains the choices behind the numbers. If you are reviewing the project, this is the shortest path from "what does it claim" to "how was it verified".

## Problem and boundary

`moon build --trace` writes a Chrome Trace Event JSON file (usually `trace.json`) into the working directory. The raw file has thousands of events and names such as `moonbuild_rupes_recta::discover::scan` or `n2::task`. It is useful for tracing, but not directly answerable to questions a MoonBit developer asks:

- How long was the whole build?
- Which pipeline phase took the most time?
- Which concrete compile/link/stub tasks were slowest?
- Was the machine actually using its worker threads?
- Did this change make the build slower?

MoonXray stays below those questions and does not build a general timeline viewer. It computes a deterministic report over a trace file and a deterministic diff over two reports.

Non-goals: sampling CPU profiles, measuring memory, changing the build, tracing live processes, or presenting an interactive timeline.

## Units and data model

Chrome trace timestamps are numbers in **microseconds**. MoonXray keeps them as `Double` (the trace format allows fractional values) and exposes `*_us` fields in JSON. Terminal/Markdown output converts to milliseconds with two decimals using integer-like rounding (`fmt_2`), which avoids surprising `0.30000000000000004` display.

The public report types live in `types.mbt`:

- `Report`: one trace summary (`schema = "moonxray.report.v1"`).
- `Phase`: a direct child of the phase container (`start_us` is relative to the container start).
- `TaskGroup`: one `n2.task` description after aggregation.
- `TaskDelta` / `DiffReport`: baseline vs current summary (`schema = "moonxray.diff.v1"`).

Both `ToJson` and `FromJson` are derived from the same types, so `report --format json` and `diff` share one schema. `report_from_json_text` validates the schema string.

## Parsing a trace

`read_text_file(path)` decodes bytes as UTF-8, UTF-8 with BOM, or BOM-marked UTF-16LE/BE (classic Windows PowerShell `>` writes UTF-16LE). Given a string, `analyze_trace(text)`:

1. Strips a leading U+FEFF if present.
2. Parses JSON with `moonbitlang/core/json`. The top level may be an event array or an object containing `traceEvents`.
3. Keeps only events with `ph` in `B`, `E`, `X` and a numeric `ts`; metadata (`M`) and instant (`i`) events are ignored. Malformed B/E/X events are counted as skipped and become a warning.
4. Sorts by `(ts, original_index)`. A stable chronological order plus original-index tie-break is important for equal timestamps, e.g. one phase ending before the next starts.
5. Per `(pid, tid)`:
   - `B` pushes onto a stack;
   - `E` pops; its depth is the stack length *after* the pop. `dur = E.ts - B.ts` (negative values are clamped to zero);
   - `X` becomes a zero-stack span using its `dur`.

This gives `Span` values with `name`, `cat`, `ts`, `dur`, `pid`, `tid`, `depth`, and the original `args` map.

Pairing uses stack discipline, not name matching. That follows Chrome Trace's per-thread begin/end convention: an `E` closes the most recent open `B` on the same thread.

## Phase breakdown

Moon's build runs through nested wrapper spans. The container is chosen in this order:

1. the longest `run_build_rr` span,
2. else the longest `run_build_internal` span,
3. else the longest `run_build` span,
4. else the longest span of any kind.

The direct children of that container (same pid/tid, `depth == container.depth + 1`, and start/end within the container interval with a 0.001 us tolerance) are the phases. Their duration sum is subtracted from the container duration to produce `unaccounted_us` (clamped at 0). `pct` is relative to `container.dur`, not to the outer `run_build`, so phases plus gaps sum to 100% of the phase container.

Why not just sum by `cat`? Categories overlap because they contain nested spans; naive sums double count. Using only the direct children makes the shares meaningful and the remainder explicit.

If the span names change in a future MoonBit release, the fallbacks still produce a report (with `phase_root` naming whatever was used) or no phases plus a warning. The recorded fixture is the compatibility check.

## Task aggregation

`n2.task` is the unit Moon's n2 task runner prints in the trace (`args.desc` holds strings like `"build zlrnb66/moonxray/cmd/main (native)"`).

- Group by the (unquoted) `desc`.
- Track `count`, `total_us`, `max_us`.
- Best-effort parse the description into `action` (first word), `pkg` (middle), `target` (last parenthesised group, e.g. `wasm`, `native`, `wasm-gc`). Failure leaves fields empty and keeps `desc`.
- Sort groups by `total_us` descending.

Peak concurrency is computed by turning every task into `(start, +1)` and `(end, -1)` events, sorting by time with end(-1) before start(+1) at ties, and taking the maximum running sum. A task that ends exactly when another starts is not considered concurrent.

`n2_task_total_us` is the sum of task durations, not wall-clock. With worker threads it can exceed `total_us`; the report labels it "(sum)" and shows the peak separately.

## Diff and gate semantics

`compare_reports` matches task groups by `desc` (the same identity used for aggregation).

- `delta_us = current.total_us - baseline.total_us`, `delta_pct` is relative to the baseline.
- Union of task descriptions from both reports; a missing side is treated as 0.
- Only groups where `delta_us != 0` or `count` changed are emitted in `DiffReport.tasks`; sorted by absolute delta.

The CLI gate is deliberately independent of the library:

- `--max-regression-ms N` fails when `delta_us > N * 1000`.
- `--max-regression-pct N` fails when `delta_pct > N`.
- both given → either threshold can fail.
- no threshold → exit 0, report only.

Exit codes are `0` success, `1` gate failure, `2` usage/input error. Messages go to stdout (MoonBit CLI has no separate stderr in this implementation); this is documented in the help text.

## Error handling

I/O errors and JSON errors are wrapped in the named `TraceError`. The CLI catches that error, prints `error: <message>`, and exits 2. Malformed events inside an otherwise valid trace do not fail the report; they become `warnings[]` and the report states how many were skipped or unmatched.

## Verification

- `trace_wbtest.mbt` and `load_wbtest.mbt` contain 18 tests: synthetic trace (2 phases, 3 threads, 2 tasks, concurrency 2, quoted desc), task description parsing, BOM + `traceEvents` wrapper, unmatched spans warnings, invalid JSON, non-trace JSON, total diff, changed-task diff, renderers/JSON round-trip, diff JSON round-trip, the captured real fixture, phase-span containment, UTF-16LE/BE/UTF-8 BOM decoding, a UTF-16 report round-trip, multiple root/missing-description warnings, and complete-event/empty-trace robustness.
- `fixtures/sample-native-build.trace.json` is a real trace of building MoonXray itself (moon 0.1.20261207, Windows, native target). Absolute paths were sanitized to `C:\workspace\...` / `C:\moon\...` / `C:\user\...`; event names, timings, and args remain unchanged. The report is reproducible with:

  ```bash
  moon run cmd/main -- report fixtures/sample-native-build.trace.json --top 4
  ```

- The captured real fixture is exercised by a test: it asserts the `run_build_rr` phase root, 8 n2 tasks, no warnings, `execute_build` as the first phase, the first task's action/target, and a JSON round-trip.

## Why this is "MoonBit as the main language"

All logic except the `moonbitlang/x/fs` file-read shim is MoonBit: JSON parsing uses `moonbitlang/core/json`, report types derive `ToJson`/`FromJson`, rendering uses `StringBuilder`, and the CLI is a MoonBit `cmd/main` package. There is no Python/JS script in the runtime path.
