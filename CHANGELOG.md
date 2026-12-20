# Changelog

All notable changes to MoonXray. Version numbers follow the published mooncakes module
`zlrnb66/moonxray`.

## Unreleased

- Warn when a trace contains more than one `run_build` root (the longest is analyzed).
- Warn when an `n2.task` span has no `args.desc` instead of silently grouping it under an
  empty description.
- Added tests for complete (`X`) events and empty traces; test suite is now 18 tests.
- Added `docs/SCHEMA.md` (field-level reference for `moonxray.report.v1` and `moonxray.diff.v1`).
- Added a CLI gate smoke test and JSON schema/CHANGELOG links.

## 0.1.2 - 2026-12-20

- Reads BOM-marked UTF-16LE/BE as well as UTF-8 / UTF-8 BOM inputs (classic Windows
  PowerShell `>` redirection produces UTF-16LE).
- Phase breakdown now only includes direct children whose intervals lie inside the phase
  container (prevents leakage from later same-depth spans).
- Removed an unused baseline lookup map.
- 16 tests across wasm / wasm-gc / js / native; CI on Linux, macOS and Windows.

## 0.1.1 - 2026-12-19

- Added the 17-second demo GIF, warm/cold demo traces, and `docs/DEMO.md`.
- Moved the MoonBit module namespace to `zlrnb66/moonxray`.

## 0.1.0 - 2026-12-19

- Initial public release: `report` (phase breakdown, task groups, concurrency),
  `diff` (delta + optional CI gate), text / Markdown / JSON output, B/E trace parser.
