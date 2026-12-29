# WaveDrom CLI (Native)

status: m4-release-ready

## Constraints & Preferences

* **No Rust** — pure Zig + C toolchain (`zig build` only)
* **Prefer C over C++** — favor pure-C libraries; accept minimal C++ only when no viable C renderer covers WaveDrom SVG features
* **esbuild** — build-time JS bundler for `wavedrom` + skins + `onml`
* **JS sandbox input** — evaluate input directly in QuickJS-ng (no `json5` parser needed; WaveDrom sources are general JS)

## Goals

* Single static native binary for Windows, Linux, and macOS (`x86_64`, `aarch64`)
* Zero runtime dependencies (no Node.js, no system fontconfig, no Inkscape/Cairo)
* Drop-in CLI compatibility with current Node.js `wavedrom-cli`
* Fast startup (single-digit ms) and deterministic output across platforms

## Architecture

```
input (file / stdin)
  │
  ▼
Zig CLI main (arg parsing, I/O, batch orchestration)
  │
  ▼
Embedded QuickJS-ng VM
  ├─ Pre-bundled JS (or QuickJS bytecode via @embedFile):
  │    wavedrom + skins (default, narrow, lowkey, dark) + onml
  ├─ Sandboxed JS eval of input source (no std/os bindings, mem + timeout limits)
  └─ Output: SVG string
  │
  ├──► SVG output (-s <file> or stdout)
  │
  └──► SVG → PNG rasterizer (-p <file>)
         ├─ Embedded C/C++ SVG renderer (TBD, see below)
         ├─ Embedded sans-serif TTF font (deterministic text rendering)
         └─ PNG encoder (stb_image_write / libspng)
```

## Components

### 1. Zig Main
* CLI parsing, stdin (`-`) and file I/O, parent directory creation
* `build.zig` + `build.zig.zon` managing all C/C++ deps and cross-compilation
* Single `zig build` matrix targeting:
  * `x86_64-linux-musl`, `aarch64-linux-musl`
  * `x86_64-macos`, `aarch64-macos`
  * `x86_64-windows-gnu`, `aarch64-windows-gnu`

### 2. Embedded QuickJS-ng
* Embed `quickjs-ng` (pure C) compiled via Zig C toolchain
* Build-time bundle via `esbuild` combining `wavedrom`, skins, `onml` (no `json5` needed)
* Evaluate input source directly in QuickJS-ng sandbox:
  * No `std`/`os` modules exposed (no FS/network/env access)
  * Enforce `JS_SetMemoryLimit` and `JS_SetInterruptHandler` (timeout against infinite loops)
  * Wrap expression input `(<src>)` so bare `{ signal: [...] }` object literals parse as expressions
* Option A: `@embedFile` minified JS source (simpler build)
* Option B: Precompile to QuickJS bytecode at build time (faster startup)
* Reuse single VM context (or fresh context per input) for batch rendering

### 3. SVG → PNG Library Evaluation
WaveDrom SVGs depend on `<defs>`/`<use>`, CSS `<style>` classes, `<text>`/`<tspan>`, `<marker>` (edge arrows), and `<path>` transforms.

Constraint: **no Rust**, **prefer pure C** (C++ only if C options lack required SVG features).

Candidates:
* **PlutoSVG** + **PlutoVG** (pure C, MIT) — check first (preferred language)
  * Pure C, tiny, built on PlutoVG (`stb_truetype`)
  * Risk: designed primarily for OpenType-SVG glyphs — verify whether `<text>`, CSS `<style>`, and `<marker>` are supported
* **LunaSVG v3** + **PlutoVG** (C++17 over pure-C PlutoVG, MIT) — **top pragmatic fallback**
  * Same author as PlutoSVG/PlutoVG; compiles cleanly with `zig c++`
  * Supports `<style>`, `<use>`, `<text>`/`<tspan>`, `<marker>`
  * Uses `stb_truetype` (no FreeType/fontconfig needed)
  * Expose thin C ABI wrapper to Zig
* **ThorVG** (C++14, MIT) — secondary fallback
  * Zero external deps, TTF support, builds with `zig c++`
  * Verify CSS class and `<marker>` support on WaveDrom output
* ~~NanoSVG~~ — rejected (pure C, but no `<text>` support)
* ~~resvg / librsvg~~ — rejected (Rust / heavy deps)

### 4. Embedded Fonts (for PNG)
* WaveDrom SVGs reference `Helvetica` / `sans-serif`
* Embed a metric-compatible permissive font (e.g., Liberation Sans or Noto Sans subset) via `@embedFile`
* Guarantees identical PNG rendering across OSes and headless CI/Docker environments

## CLI Interface

### v3 Compatible Flags
```
  -i, --input <path>   Input JS/WaveDrom file, or '-' for stdin (required)
  -s, --svg <path>     Output SVG file path
  -p, --png <path>     Output PNG file path
      --version        Show version
      --help           Show help
```
Default: if neither `-s` nor `-p` is set, print SVG to stdout.

### Planned Enhancements
* `--scale <float>` — PNG scale factor / HiDPI rendering (default `1.0`)
* `--bg <color>` — PNG background color (e.g. `white`, `transparent`)
* `--skin <path>` — Load custom WaveDrom skin file
* Batch mode — Render multiple input files in a single VM invocation

## Distribution

* GitHub Releases with prebuilt binaries + checksums
* Optional npm wrapper package (`optionalDependencies` per OS/arch, like `esbuild`) so `npm i -g wavedrom-cli` continues working seamlessly
* Homebrew / Scoop / Winget (later)

## Open Questions

- [x] Does pure-C **PlutoSVG** cover WaveDrom's `<text>`/`<style>`/`<marker>`, or do we need **LunaSVG v3** (C++17 over C PlutoVG)? → **Checked:** PlutoSVG has no `<text>`/`<tspan>`/`<style>` element/`<marker>`. **LunaSVG v3.5.0** (bundles pure-C PlutoVG + `stb_truetype` + `stb_image_write`) chosen.
- [x] Does chosen SVG renderer pass all `test/src/*.js` WaveDrom diagrams accurately (especially `<marker>` arrows, `<tspan>` sub/superscripts, CSS colors)? → **Yes**, visually verified all `step1`–`step7` + edge arrows (`<marker>`), `head`/`foot`, ticks, rotated group labels.
- [ ] Which font gives closest match to Helvetica metrics with smallest binary size (currently embedded full `LiberationSans-Regular.ttf` 402 KB — can subset to Latin+symbols ~40 KB)?
- [ ] Should `wavedrom` JS bundle be checked in or generated during build?
- [x] Sandbox eval semantics: handle bare object literal `{ signal: [...] }`, multi-statement JS, and `module.exports = ...` in `js/entry.js`.
- [x] PNG encoder choice: `stb_image_write` (bundled in PlutoVG) — works out of the box, zero extra deps.

## Milestones

1. **Spike: Zig + QuickJS-ng → SVG** ✅
   * `build.zig` + `build.zig.zon` compiling QuickJS-ng v0.19.0 (`dtoa.c`, `libregexp.c`, `libunicode.c`, `quickjs.c`)
   * Embedded `esbuild` bundle (`wavedrom` + `onml` + all 6 skins)
   * Sandboxed JS eval (no `std`/`os`, 64MB mem limit, 2MB stack, tick timeout)
   * Passed all 7 `test/src/step*.js` byte-for-byte vs Node CLI; cross-compiled `linux-musl`, `windows-gnu`, `aarch64-macos` (~1.3MB `ReleaseSmall`)
2. **Spike: SVG → PNG** ✅
   * Checked PlutoSVG (no `<text>`/`<style>`/`<marker>`); integrated **LunaSVG v3.5.0** (bundles pure-C PlutoVG + `stb_truetype` + `stb_image_write`) via thin C ABI (`src/svg_png.cpp`)
   * Embedded `LiberationSans-Regular.ttf` via `@embedFile`
   * Added `-p`/`--png`, `--scale`, `--bg` flags
   * Visually verified `test/src/step1`–`step7` + edge arrows/markers/head/foot
   * Cross-compiled full SVG+PNG binary: `linux-musl` (2.4 MB), `windows-gnu` (2.6 MB), `aarch64-macos` (2.3 MB)
3. **CLI Polish & Cross-Compile** ✅
   * Full flag parity (`-i`, `-s`, `-p`, `-` stdin, stdout default, `-V`/`--version`, `-h`/`--help`) + `--skin`, `--scale`, `--bg`
   * Sandbox eval supports bare object literals, multi-statement JS, and `module.exports`
   * `zig build test` unit + integration tests (color parsing, SVG render, `module.exports`, timeout, PNG magic bytes)
   * `.github/workflows/native.yml` testing Linux/macOS/Windows + cross-compiling all 6 targets (`x86_64`/`aarch64` × `linux-musl`/`macos`/`windows-gnu`) — all 6 verified locally
4. **Release & Packaging**
   * ✅ GitHub Releases workflow (`.github/workflows/release.yml`): triggered on `v*` tag or manual dispatch, runs `zig build test`, builds 6 targets (`x86_64`/`aarch64` × `linux`/`macos`/`windows`) with `-Dversion`, packages `.tar.gz`/`.zip` + `SHA256SUMS.txt`, publishes via `softprops/action-gh-release@v2`
   * [ ] Linux & cross-platform packaging (see `plans/packaging.md`)
   * [ ] Optional npm binary wrapper

## Findings

### Toolchain & Versions
* **Zig `0.17.1`**: uses `pub fn main(init: std.process.Init) !void` with `std.Io`, `init.minimal.args.toSlice`, and `run_cmd.addPassthruArgs()`. `@cImport` was removed — direct `extern fn` declarations against thin C headers (`src/qjs_bridge.h`, `src/svg_png.h`) are cleaner and avoid macro/bitfield translation issues.
* **QuickJS-ng `v0.19.0`**: core VM requires only 4 C files (`dtoa.c`, `libregexp.c`, `libunicode.c`, `quickjs.c`). Omitting `quickjs-libc.c` provides a clean sandbox with zero `std`/`os` modules. Note: `JSInterruptHandler` signature in v0.19.0 takes `(JSContext *, void *)`.
* **WaveDrom `3.11.1` + ONML `2.5.0` + esbuild `0.28.2`**: minified IIFE bundle including all 6 built-in skins (`default`, `narrow`, `narrower`, `narrowerer`, `lowkey`, `dark`) is **347 KB** and builds in ~11 ms.
* **No `json5` needed**: WaveDrom inputs are general JS; evaluating directly in QuickJS-ng supports bare object literals `{ signal: [...] }`, multi-statement JS, and `module.exports = ...` with 64 MB memory limit, 2 MB stack limit, and tick-based interrupt timeout against infinite loops.

### SVG → PNG Library Findings
* **PlutoSVG (`v0.0.8`, pure C)**: rejected — designed for OpenType-SVG glyphs; lacks `<text>`, `<tspan>`, `<style>` elements, and `<marker>`.
* **NanoSVG (pure C)**: rejected — no `<text>` support.
* **Cairo / librsvg**: rejected — Cairo is 2D-only (not an SVG parser), pulls Pixman/FreeType/Fontconfig/libpng/zlib + OS font backends (LGPL 2.1/MPL), and `librsvg` adds Rust + GLib/Pango/HarfBuzz (10–25 MB+).
* **LunaSVG (`v3.5.0`, C++17) + bundled PlutoVG (pure C)**: chosen — MIT, zero external deps, compiles cleanly with `zig build` across all targets. PlutoVG is modeled on Cairo's 2D API and bundles `stb_truetype` + `stb_image_write` (no separate FreeType/Fontconfig/libpng needed). Visually verified on `test/src/step1`–`step7` plus edge arrows (`<marker>`), `head`/`foot`, ticks, hatched `x`, and rotated group labels.

### Font & Binary Size Findings
* Embedding `LiberationSans-Regular.ttf` (402 KB, SIL OFL, Helvetica metric-compatible) via `@embedFile` + `lunasvg_add_font_face_from_data` guarantees deterministic PNG output with zero system font dependency.
* Full native binary (`ReleaseSmall`, stripped, SVG + PNG + QuickJS-ng + all 6 skins + font):
  * `x86_64-linux-musl` (static ELF): **2.4 MB**
  * `aarch64-linux-musl` (static ELF): builds cleanly
  * `x86_64-macos` / `aarch64-macos` (Mach-O): **2.3 MB**
  * `x86_64-windows-gnu` / `aarch64-windows-gnu` (PE32+ `.exe`): **2.6 MB**
* SVG-only spike was **1.3 MB**; full SVG+PNG adds ~1.0 MB (including 402 KB font).
* End-to-end runtime (`ReleaseFast`): ~39 ms (dominated by parsing 347 KB JS bundle at startup; precompiling to QuickJS bytecode + Latin font subsetting can further reduce both startup time and binary size).

