[![NPM version](https://img.shields.io/npm/v/wavedrom-cli.svg)](https://www.npmjs.com/package/wavedrom-cli)
[![Native](https://github.com/wavedrom/cli/actions/workflows/native.yml/badge.svg)](https://github.com/wavedrom/cli/actions/workflows/native.yml)
[![Release](https://github.com/wavedrom/cli/actions/workflows/release.yml/badge.svg)](https://github.com/wavedrom/cli/actions/workflows/release.yml)

# wavedrom-cli

WaveDrom command-line interface — single static native binary (Linux, macOS, Windows) with zero runtime dependencies.

## Install

### Prebuilt Binary (Recommended)

Download archive for your platform from [GitHub Releases](https://github.com/wavedrom/cli/releases):

* Linux (`x86_64`, `aarch64`): `wavedrom-cli-vX.Y.Z-<arch>-linux.tar.gz`
* macOS (`x86_64`, `aarch64`): `wavedrom-cli-vX.Y.Z-<arch>-macos.tar.gz`
* Windows (`x86_64`, `aarch64`): `wavedrom-cli-vX.Y.Z-<arch>-windows.zip`

Extract and place `wavedrom-cli` (or `wavedrom-cli.exe`) on your `PATH`.

### Build from Source

Requires [Zig](https://ziglang.org/) `0.17.1+`:

```sh
zig build -Doptimize=ReleaseSmall
./zig-out/bin/wavedrom-cli --version
```

### Legacy Node.js Package (v3)

```sh
npm i wavedrom-cli -g
```

## Usage

### Export SVG

```sh
wavedrom-cli -i mywave.js -s mywave.svg
```

### Export PNG

```sh
wavedrom-cli -i mywave.js -p mywave.png
```

HiDPI PNG with white background:

```sh
wavedrom-cli -i mywave.js -p mywave.png --scale 2 --bg white
```

### Read from stdin / Write to stdout

```sh
echo "{ signal: [{ name: 'clk', wave: 'p....' }] }" | wavedrom-cli -i - > mywave.svg
```

### Export with Inkscape

[Inkscape](https://inkscape.org) can convert SVG output to PDF, PS, EPS, EMF, WMF, etc.:

```sh
wavedrom-cli -i mywave.js | inkscape -p --export-filename=mywave.pdf
```

## Options

```
  -i, --input <path>   path to the source (use '-' for stdin) [required]
  -s, --svg <path>     path to the generated SVG
  -p, --png <path>     path to the generated PNG
      --skin <path>    path to a custom WaveDrom skin JS file
      --scale <float>  PNG scale factor (default: 1.0)
      --bg <color>     PNG background: transparent, white, black, #RRGGBB, #RRGGBBAA
  -V, --version        Show version number
  -h, --help           Show help
```

## License

MIT [LICENSE](./LICENSE).
