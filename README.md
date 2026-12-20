# MoonXray

[![check](https://github.com/zlrnb66/MoonXray/actions/workflows/stable_check.yml/badge.svg?branch=main)](https://github.com/zlrnb66/MoonXray/actions/workflows/stable_check.yml)

**See where your MoonBit build time goes.**

MoonXray 读取 `moon build --trace` 写出的 Chrome Trace JSON，把它翻译成 MoonBit 开发者能直接行动的构建报告：**总耗时、阶段拆分、最慢的 n2 任务组、任务并发度**，以及一份可以放进 CI 的 **基线 diff + 回归门禁**。

纯 MoonBit 实现，原生运行；不需要 Node/Python，不联网，不修改你的构建。

已发布到 mooncakes：[`zlrnb66/moonxray@0.1.2`](https://mooncakes.io/docs/zlrnb66/moonxray) · GitHub：[zlrnb66/MoonXray](https://github.com/zlrnb66/MoonXray)

![MoonXray demo](docs/demo.gif)

_17 秒演示：`report` 找耗时 → `diff` 触发回归门禁。动画由真实 CLI 输出生成，细节与复现命令见 [docs/DEMO.md](docs/DEMO.md)。_

## 一眼看懂

```text
$ moon run cmd/main -- report fixtures/sample-native-build.trace.json --top 4
MoonXray - build trace report

Build total   1222.73 ms
Phase root    run_build_rr (1221.52 ms)
Events 2639 | spans 1072 | threads 36 | n2 tasks 8

Phase breakdown
  1115.51 ms   91.32%   execute_build
  37.50 ms     3.07%    discover_synced_project
  26.36 ms     2.16%    plan
  19.44 ms     1.59%    compile_config
  7.37 ms      0.60%    resolve_packages
  5.13 ms      0.42%    sync_module_dependencies
  0.06 ms      0.00%    select_requests
  10.14 ms     0.83%    (unaccounted gaps)

Slowest task groups by total time
  649.22 ms    link  zlrnb66/moonxray/cmd/main  [native]  x1
  621.71 ms    build  c stub moonbitlang/x/fs fs_native.c  [native]  x1
  618.68 ms    build  c stub moonbitlang/x/fs file_native.c  [native]  x1
  211.06 ms    make  executable zlrnb66/moonxray/cmd/main  [native]  x1
  ... 4 more group(s); use --top to show more
  n2.task time (sum) 2397.07 ms | peak concurrency 3
```

（这是仓库里 `fixtures/sample-native-build.trace.json` 的真实输出；该 trace 在本机 Windows、`moon 0.1.20261207` / `moonc v1.0.0-rc2` 下录制，路径已做脱敏。）

## 为什么做 MoonXray

- `moon build --trace` 会输出一份 Chrome Trace JSON。Chrome Tracing / Perfetto 能看时间线，但它们不认识 MoonBit 的构建阶段、`n2.task` 的描述，也不会帮你把一次构建和上一次比较。
- 官方 [moon-build-dashboard](https://github.com/moonbitlang/moon-build-dashboard) 做的是**整个生态**的包构建监控；MoonXray 关心的是**你本机这一次构建为什么慢**。
- MoonBit 以编译速度快著称；当它慢下来时，应该有像 `moonxray report` 这样能直接回答「时间花在哪」的工具。

## 功能

- **report**：解析 trace，给出
  - `total_us`：最外层 `run_build` span 的时长（没有就用所有 span 的包络）；
  - **阶段拆分**：`run_build_rr`（找不到就依次退回 `run_build_internal`、`run_build`、最长 span）的直接子阶段，以及 `unaccounted gaps`；
  - **任务组**：按 `n2.task` 的 `desc` 聚合，解析出 action / package / target，列出总耗时、最大单次时长、出现次数；
  - 统计信息：event / span / thread 数量、n2 task 总时长、峰值并发。
- **diff**：比较两个 report（也可以直接给两个原始 trace），给出总耗时变化和变化的 task 组；可用 `--max-regression-ms` / `--max-regression-pct` 设门禁。
- **三种输出**：终端文本（默认）、Markdown、JSON（`moonxray.report.v1` / `moonxray.diff.v1`）。
- **容错**：接受裸事件数组或 `{"traceEvents":[...]}`；忽略 metadata / instant 事件；对不匹配的 B/E 事件、多个 `run_build` 根、缺 `args.desc` 的 n2.task 发出 warning；文本读取支持 UTF-8、UTF-8 BOM，以及 Windows PowerShell 5 `>` 写出的带 BOM UTF-16LE/BE。

## 快速开始

### 要求

- 支持 `moon build --trace` 的 MoonBit 工具链。本仓库在 **moon 0.1.20261207 / moonc v1.0.0-rc2+ca74ebe6d** 上开发并测试。
- 一个能构建 native 目标的环境（MoonBit 默认的 native 构建工具链即可）。

### 运行

```bash
git clone https://github.com/zlrnb66/MoonXray.git
cd MoonXray

# 看自带的真实样例
moon run cmd/main -- report fixtures/sample-native-build.trace.json

# 也可以用仓库自带的小样例试 diff
moon run cmd/main -- diff fixtures/sample-native-build.trace.json fixtures/sample-native-build.trace.json
```

对自己的项目：

```bash
moon build --trace                    # 生成 trace.json
moon run cmd/main -- report trace.json --top 5

# 生成基线
moon run cmd/main -- report trace.json --format json > baseline.json

# 改完代码后再构建一次，然后比较并设置门禁
moon build --trace
moon run cmd/main -- diff baseline.json trace.json --max-regression-ms 500
```

也可以把库本身当作 MoonBit 依赖来用，例如在自己的工具里调用 `analyze_trace` / `compare_reports`：

```moonbit
let report = @moonxray.analyze_trace(text)
println(report.total_us)
```

或在其他 MoonBit 项目里直接添加已发布的模块：

```bash
moon add zlrnb66/moonxray@0.1.2
```

> 命令行入口在 `cmd/main`。想得到名为 `moonxray` 的独立可执行文件，可以运行 `moon build --target native --release`；在 Windows 上产物是 `_build/native/release/build/cmd/main/main.exe`（以 Artifacts 输出为准），复制/重命名为 `moonxray.exe` 放进 `PATH` 即可。

## 命令参考

```text
moonxray report [trace.json] [options]
moonxray diff <baseline> <current> [options]
moonxray --help
moonxray --version
```

`report` 的路径省略时默认读 `trace.json`。

### 通用选项

| 选项 | 说明 |
|---|---|
| `--top <N>` | 显示多少个 task 组，默认 `10` |
| `--format <fmt>` | `text`（默认） / `markdown` / `json` |
| `--json` | `--format json` 的简写 |
| `--md` / `--markdown` | `--format markdown` 的简写 |

### diff 门禁选项

| 选项 | 说明 |
|---|---|
| `--max-regression-ms <N>` | 总耗时增加超过 N ms → 退出码 1 |
| `--max-regression-pct <N>` | 总耗时增加超过 N % → 退出码 1 |

两个阈值都给时，**超过任意一个**就失败。不给阈值时只打印对比结果。**注意 `diff` 的 `<baseline>` 和 `<current>` 都可以是原始 trace，也可以是 `report --format json` 生成的报告。**

退出码：`0` 成功；`1` 回归门禁失败；`2` 用法或输入错误。

### JSON 输出

`report --format json` 的顶层字段：

| 字段 | 含义 |
|---|---|
| `schema` | `moonxray.report.v1` |
| `total_us` | 整次构建的 `run_build` 时长（微秒） |
| `phase_root` / `phase_total_us` | 阶段拆分的容器名 / 它的时长 |
| `unaccounted_us` | 容器时长 − 直接子阶段耗时之和 |
| `event_count` / `span_count` / `thread_count` | 原始事件数 / 配对的 span 数 / 线程数 |
| `n2_task_count` / `n2_task_total_us` | n2.task 个数 / 总时长（并行时会大于墙钟） |
| `peak_task_concurrency` | 同时活跃的 n2.task 最大数量（扫线法） |
| `phases[]` | `{ name, cat, start_us, us, pct }`，按耗时降序 |
| `tasks[]` | `{ desc, action, pkg, target, count, total_us, max_us }`，按总耗时降序 |
| `warnings[]` | 容错解析提示，例如未配对的 B/E 事件 |

`diff --format json` 的顶层字段：`schema`（`moonxray.diff.v1`）、`baseline_total_us`、`current_total_us`、`delta_us`、`delta_pct`，以及 `tasks[]`（只包含耗时或次数发生变化的 task 组：`desc`、`action`、`pkg`、`target`、`baseline_us`、`current_us`、`delta_us`、`baseline_count`、`current_count`）。所有 `*_us` 的单位都是微秒；`delta = current - baseline`，正数表示变慢。

## 它是怎么算的

1. **解析与配对**：读 JSON 事件，只保留 `B` / `E` / `X`；按 `ts` 排序（原顺序作 tie-break）；对每个 `(pid, tid)` 用栈把 `B` 和 `E` 配对，弹出时的栈深度就是 span 的嵌套深度。`X` 事件直接取 `dur`。
2. **阶段拆分**：优先选 `run_build_rr` span 作容器（依次回退），取容器同一线程、深度恰好为 `depth + 1`、且时间区间在容器内的直接子 span 作为阶段；`pct = 子耗时 / 容器耗时`。`unaccounted` 是没被这些直接子 span 覆盖的间隙。
3. **任务组**：筛选 `name == "n2.task"` 的 span，按 `args.desc` 聚合；`desc` 去掉 JSON 引号后再尽力解析成 `action pkg [target]`（解析失败则保留原文）。峰值并发由所有 task 的 `(start,+1)` / `(end,-1)` 事件扫线得到（同刻先处理后结束）。
4. **diff**：按 `desc` 匹配 task 组；只保留耗时或次数变化的组。总耗时 delta 用两边 report 的 `total_us`。

更详细的设计说明见 [docs/DESIGN.md](docs/DESIGN.md)；JSON 字段级说明见 [docs/SCHEMA.md](docs/SCHEMA.md)；版本记录见 [CHANGELOG.md](CHANGELOG.md)。

## 限制与非目标

- `trace.json` 是 MoonBit 工具链内部格式，不是稳定 API。Parser 对事件字段做了容错（缺字段/坏事件只 warning 或跳过），但**升级工具链后请重新跑一次 `fixtures` 验证**。
- MoonXray 分析的是 trace 里已有的 **span 墙钟时间**；它不是 CPU 采样 profiler，也不测每条指令/每个函数的 CPU 占用。`n2_task_total_us` 是各 task 的时长累加，并行时会大于墙钟总时长。
- 阶段拆分依赖 `run_build_rr` 等 span 名字；如果找不到，会退回到最长的 span 或给出空阶段（并写 warning），不会假装有数据。
- task 描述解析是 best-effort：特殊格式的 desc 会保留原文；没有 n2.task 的 trace 不会报任务。
- 不做「自动改代码」「自动优化」；输出只陈述 trace 里的可复现数字。

## 开发

```bash
moon check
moon test
moon fmt --check
```

仓库结构：

```text
moon.mod / moon.pkg          MoonBit 模块和库包
types.mbt                    Report / Phase / TaskGroup / DiffReport 数据模型
trace.mbt                    事件解析、B/E 配对、阶段拆分、任务聚合
diff.mbt                     compare_reports
render.mbt                   文本 / Markdown / JSON 渲染
load.mbt                     文件加载、report JSON 读入
cmd/main/                    CLI（参数解析、退出码）
fixtures/                    真实录制的脱敏 trace + 说明
trace_wbtest.mbt             解析 / 聚合 / diff 测试
load_wbtest.mbt              文本解码 / 文件加载 / UTF-16 测试（共 18 个测试）
docs/DESIGN.md               设计与取舍
docs/SCHEMA.md               report / diff 的 JSON 字段说明
docs/DEMO.md                 演示与录制说明
scripts/smoke.sh             CLI 门禁 smoke test（CI 会运行）
CHANGELOG.md                 版本记录
```

`moon info` 会更新 `pkg.generated.mbti`（公开接口）。

## 初审自查（对照官方验收标准）

| 标准 | 本仓库对应证据 |
|---|---|
| MoonBit 为主 | 实现和 CLI 全部是 MoonBit：`types.mbt` / `trace.mbt` / `diff.mbt` / `render.mbt` / `load.mbt` / `cmd/main/main.mbt`；没有 Python/JS 运行时脚本 |
| 仓库公开 | https://github.com/zlrnb66/MoonXray 是 public；提交与 Release 可追踪 |
| 能够运行 | 新 clone 后 `moon test --target all` 为 18/18；`moon run cmd/main -- report fixtures/sample-native-build.trace.json --top 4` 的输出与 README 示例逐字一致；CI 在 Linux/macOS/Windows 通过 |
| 工作有效 | 把 `moon build --trace` 的原始 Chrome Trace 变成阶段拆分、最慢 n2 task 组、并发度与可门禁的 diff；带真实录制的 fixture 和 17 秒 demo |
| 开源合规 | Apache-2.0；原创实现；第三方依赖仅 `moonbitlang/x`（Apache-2.0，用于读文件），已在下文注明 |
| AI 可解释 | 见下方「AI 使用与可验证性」 |

## AI 使用与可验证性

按赛事要求披露：代码、测试与文档由 AI 编码助手在维护者的指示下生成与修改；维护者对最终提交负责。

可供复核的技术选择：

- 解析：按 Chrome Trace 的 per-thread stack 规则配对 B/E，`depth` 取弹出后的栈深，事件按 `(ts, 原序号)` 排序。
- 阶段：只用容器（优先 `run_build_rr`）的直接子 span，且必须在容器时间区间内；`unaccounted_us` 是未覆盖的部分。
- 门禁：`delta_us = current - baseline`；`--max-regression-ms/pct` 超过任一个即退出码 1。
- 所有结论都能用仓库内 fixture 重新得到：`moon test --target all`（18 个测试）、`docs/DESIGN.md`（取舍与限制）、`docs/SCHEMA.md`（JSON 字段）、`fixtures/README.md`（数据来源与脱敏）。

## License

Apache-2.0。依赖 [moonbitlang/x](https://github.com/moonbitlang/x) 的 `fs` 包（Apache-2.0）读取文件。

---

MoonXray 是为 2026 年 12 月 MoonBit 线上开源黑客松制作的原创项目。AI 辅助用于实现与文档，功能取舍和验证以本仓库的测试、fixture 和可复现命令为准。
