# Fixtures

## `sample-native-build.trace.json`

A real `moon build --trace` capture from building this repository's native CLI on Windows:

- MoonBit toolchain: `moon 0.1.20261207`, `moonc v1.0.0-rc2+ca74ebe6d` (2026-12-04)
- Target: native
- Events: 2,639 raw events (1,072 duration spans, 36 threads, 8 `n2.task` spans)
- Total build span: ~1.22 s

The JSON is the original event stream with absolute user paths replaced by neutral paths
(`C:\workspace\MoonXray`, `C:\moon\...`, `C:\user\...`, `C:\runner\...`) and the username
removed. Event names, timestamps, durations, task descriptions, categories, and structure are
unchanged. It is kept in the repository so the README output and the real-fixture test are
reproducible offline.

Regenerate a trace for your own checkout with:

```bash
moon build --trace
```

`trace.json` at the repository root is ignored by git.

## Demo traces: `demo-warm.trace.json` / `demo-cold.trace.json`

Two real `moon build --trace` captures used for the demo diff:

| File | Build state | `run_build` total | n2 tasks |
|---|---|---:|---:|
| `demo-warm.trace.json` | incremental build | 1351.50 ms | 8 |
| `demo-cold.trace.json` | after removing `_build` in the same checkout | 1630.56 ms | 35 |

The cold build recompiles runtime objects, which is what the diff report shows. These traces
were sanitized the same way as the sample fixture: absolute paths and the username were
replaced; event fields and timings are unchanged. They are used by the `docs/demo.gif` demo
and by the commands in `docs/DEMO.md`.
