// Learn more about moon.mod configuration:
// https://docs.moonbitlang.com/en/latest/toolchain/moon/module.html
//
// To add a dependency, run this command in your terminal:
//   moon add moonbitlang/x
//
// Or manually declare it in `import`, for example:
// import {
//   "moonbitlang/x@0.4.6",
// }

name = "zlrnb66/moonxray"

version = "0.1.1"

readme = "README.md"

repository = "https://github.com/zlrnb66/MoonXray"

license = "Apache-2.0"

keywords = [ "moonbit", "build", "trace", "profiler", "developer-tools", "cli" ]

preferred_target = "native"

description = "MoonXray: see where your MoonBit build time goes. A MoonBit build trace analyzer and CI regression gate."

import {
  "moonbitlang/x@0.5.10",
}
