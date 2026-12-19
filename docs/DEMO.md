# MoonXray demo

![MoonXray demo](demo.gif)

The 17-second GIF is a terminal rendering generated from **real MoonXray CLI output**
(not hand-edited numbers). It was recorded at 1280 x 800; the GIF lives in this repository and
`demo-poster.png` is a still frame.

## What the animation shows

1. Title: `MoonXray - See where your MoonBit build time goes.`
2. `moon run cmd/main -- report fixtures/sample-native-build.trace.json --top 4`
   - Build total 1222.73 ms, 2639 events, 1072 spans, 36 threads, 8 n2 tasks
   - phase breakdown starts with `execute_build` (1115.51 ms, 91.32%)
   - slowest task group: `link zlrnb66/moonxray/cmd/main [native]` (649.22 ms)
3. `moon run cmd/main -- diff fixtures/demo-warm.trace.json fixtures/demo-cold.trace.json --max-regression-ms 200 --top 3`
   - baseline 1351.50 ms -> current 1630.56 ms
   - delta +279.06 ms (+20.65%)
   - `REGRESSION GATE: FAIL`; the command exits with code 1
4. End card: `moon add zlrnb66/moonxray@0.1.1`, repo and mooncakes links.

## Reproduce the commands

```bash
moon run cmd/main -- report fixtures/sample-native-build.trace.json --top 4

moon run cmd/main -- diff fixtures/demo-warm.trace.json fixtures/demo-cold.trace.json --max-regression-ms 200 --top 3
# REGRESSION GATE: FAIL  (exit code 1)

moon run cmd/main -- diff fixtures/demo-warm.trace.json fixtures/demo-cold.trace.json --max-regression-ms 400 --top 1
# REGRESSION GATE: PASS  (exit code 0)
```

## Where the diff numbers come from

The two demo traces are real `moon build --trace` captures from this checkout on Windows with
`moon 0.1.20261207` / `moonc v1.0.0-rc2`:

- `demo-warm.trace.json`: an incremental build (1351.50 ms, 8 n2 tasks).
- `demo-cold.trace.json`: after removing `_build` in the same checkout and rebuilding
  (1630.56 ms, 35 n2 tasks). The cold build recompiles runtime objects, so the task count and
  total time go up.

This is a warm-cache vs cold-cache experiment, not a benchmark of a code change: it simply
gives the gate a real observed slowdown to catch. Both fixtures have absolute user paths
replaced by neutral paths; event names, timestamps, durations, categories and task descriptions
are unchanged. See `fixtures/README.md`.

## How the GIF was made

CLI stdout was captured without a TTY wrapper, then rendered to Pillow frames with a terminal
window, typed commands, and line-by-line output reveal. GIF timing totals 17.2 s (139 input
frames; Pillow merges identical frames when saving). No numbers were changed. If you change the
CLI output, re-capture the two commands above before re-rendering a demo.
