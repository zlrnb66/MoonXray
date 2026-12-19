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
