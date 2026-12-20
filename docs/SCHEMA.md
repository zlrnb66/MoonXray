# MoonXray JSON schema reference

MoonXray emits two versioned JSON documents. Both use snake_case field names and all `*_us`
values are **microseconds** (Chrome trace timestamps are microseconds as well). `schema` is the
discriminator you should check before consuming a document.

## `moonxray.report.v1`

Produced by `report --format json` and consumed by `diff` / `load_report`.

| Field | Type | Meaning |
|---|---|---|
| `schema` | string | Always `"moonxray.report.v1"` |
| `total_us` | number | Duration of the longest `run_build` span; if absent, the envelope of all spans |
| `phase_root` | string | Name of the container used for the phase breakdown (prefers `run_build_rr`, then `run_build_internal`, `run_build`, then the longest span) |
| `phase_total_us` | number | Duration of that container |
| `unaccounted_us` | number | `phase_total_us` minus the sum of direct-child durations, clamped at 0 |
| `event_count` | integer | Raw events in the JSON array (including ignored metadata/instant events) |
| `span_count` | integer | Paired B/E spans plus X spans |
| `thread_count` | integer | Distinct `pid:tid` pairs that have spans |
| `n2_task_count` | integer | Number of `n2.task` spans |
| `n2_task_total_us` | number | Sum of all `n2.task` durations (can exceed wall time when tasks run in parallel) |
| `peak_task_concurrency` | integer | Maximum simultaneously active `n2.task` spans |
| `phases[]` | array | `Phase` objects sorted by `us` descending |
| `tasks[]` | array | `TaskGroup` objects sorted by `total_us` descending |
| `warnings[]` | string array | Non-fatal parse/robustness notes (unmatched events, multiple roots, missing descriptions... |

### `Phase`

| Field | Type | Meaning |
|---|---|---|
| `name` | string | Event name, e.g. `execute_build` |
| `cat` | string | Chrome trace category, e.g. `moonbuild::execution` |
| `start_us` | number | Start relative to the container start (microseconds) |
| `us` | number | Duration |
| `pct` | number | `us / phase_total_us * 100` |

A phase is a direct child of the container on the same `pid:tid` (depth +1) whose interval lies
within the container interval (0.001 us tolerance). `unaccounted_us` covers the gaps.

### `TaskGroup`

| Field | Type | Meaning |
|---|---|---|
| `desc` | string | Unquoted task description; aggregation key |
| `action` | string | Parsed first word, e.g. `build` / `link` (empty if unknown) |
| `pkg` | string | Parsed package portion (best effort) |
| `target` | string | Parsed backend, e.g. `native`, `wasm`, `wasm-gc` (empty if unknown) |
| `count` | integer | Number of `n2.task` spans with this description |
| `total_us` | number | Sum of their durations |
| `max_us` | number | Longest single occurrence |

## `moonxray.diff.v1`

Produced by `diff --format json`.

| Field | Type | Meaning |
|---|---|---|
| `schema` | string | Always `"moonxray.diff.v1"` |
| `baseline_total_us` | number | Baseline `total_us` |
| `current_total_us` | number | Current `total_us` |
| `delta_us` | number | `current_total_us - baseline_total_us` (positive = slower) |
| `delta_pct` | number | `delta_us / baseline_total_us * 100`; 0 when baseline is 0 |
| `tasks[]` | array | Only task groups whose aggregated time or count changed, sorted by absolute delta |

### `TaskDelta`

| Field | Type | Meaning |
|---|---|---|
| `desc` | string | Task description (matching key) |
| `action` / `pkg` / `target` | string | Parsed fields from the description |
| `baseline_us` / `current_us` | number | Aggregated time per side (0 if the group is absent) |
| `delta_us` | number | `current_us - baseline_us` |
| `baseline_count` / `current_count` | integer | Occurrences per side (0 if absent) |

## Gate semantics

Exit codes: `0` success, `1` regression gate failed, `2` usage or input error.
`--max-regression-ms N` fails when `delta_us > N * 1000`.
`--max-regression-pct N` fails when `delta_pct > N`.
If both are supplied, exceeding either one fails; if neither is supplied the CLI only reports.

## Example

```json
{
  "schema": "moonxray.report.v1",
  "total_us": 1222726.8,
  "phase_root": "run_build_rr",
  "phase_total_us": 1221515.6,
  "unaccounted_us": 10137.6,
  "event_count": 2639,
  "span_count": 1072,
  "thread_count": 36,
  "n2_task_count": 8,
  "n2_task_total_us": 2397068.2,
  "peak_task_concurrency": 3,
  "phases": [
    {"name":"execute_build","cat":"moonbuild::execution","start_us":103304.8,"us":1115511.2,"pct":91.3218955206139}
  ],
  "tasks": [
    {"desc":"link zlrnb66/moonxray/cmd/main (native)","action":"link","pkg":"zlrnb66/moonxray/cmd/main","target":"native","count":1,"total_us":649222.5,"max_us":649222.5}
  ],
  "warnings": []
}
```

(The example is abridged; the actual document contains all phases/tasks. Field names are stable
for the stated schema version; new optional fields may be added only with a new schema string.)
