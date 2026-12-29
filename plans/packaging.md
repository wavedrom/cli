# Linux & Cross-Platform Packaging Plan

status: planning

## Goal

Distribute native `wavedrom` binaries through Linux package managers (`zypper`, `yum`/`dnf`, `apt`, `pacman`, `apk`) and cross-platform package managers (Homebrew, Winget, Scoop, Nix) with minimal maintenance and zero Zig toolchain lag.

## Naming Decision (Open)

- [ ] Package name: `wavedrom` vs `wavedrom-cli`
- [ ] Installed binary: `/usr/bin/wavedrom-cli` with `/usr/bin/wavedrom` symlink (or vice versa)

## Phase 1: Native Packages in GitHub Releases (`nFPM`)

Use [nFPM](https://nfpm.goreleaser.com/) inside `.github/workflows/release.yml` on `ubuntu-latest` (zero Docker/root needed) to package our static `linux-musl` (`x86_64`, `aarch64`) binaries from a single `nfpm.yaml`:

| Format | Package Managers / Distros |
|---|---|
| `.rpm` | `zypper` (openSUSE), `dnf` (Fedora), `yum` (RHEL / CentOS / Rocky / Alma) |
| `.deb` | `apt` (Debian, Ubuntu, Mint, Pop!_OS) |
| `.apk` | `apk` (Alpine Linux) |
| `.pkg.tar.zst` | `pacman` (Arch Linux, Manjaro) |

Package contents:
* `/usr/bin/wavedrom-cli` (plus optional `/usr/bin/wavedrom` symlink)
* `/usr/share/licenses/wavedrom/LICENSE`
* `/usr/share/man/man1/wavedrom-cli.1.gz` (optional)

Immediate user install from GitHub Releases:
```sh
sudo zypper in wavedrom-*.rpm
sudo dnf install wavedrom-*.rpm
sudo apt install ./wavedrom_*.deb
```

## Phase 2: Hosted Signed Package Repositories

So users can install and auto-upgrade with `zypper in wavedrom`, `dnf install wavedrom`, `yum install wavedrom`, `apt install wavedrom`:

### Candidates

1. **GitHub Pages static repo** (`createrepo_c` + `apt-ftparchive` + GPG signing key in GitHub Secrets) — **recommended**
   * Works natively with `zypper`, `yum`, `dnf`, and `apt`
   * Free, zero external vendor lock-in, 100% automated on every `v*` tag in `release.yml`
   * No Zig toolchain lag (packages our CI-built static binaries)
2. **Cloudsmith** (free OSS tier)
   * Managed CDN + GPG signing + one-liner repo setup scripts for `zypper`/`dnf`/`yum`/`apt`/`apk`
   * Lowest setup effort; external SaaS dependency
3. **openSUSE Build Service (OBS)** / **Fedora Copr**
   * Builds from source inside distro chroots
   * High friction for Zig `0.17.1` (offline builds require vendored deps + Zig version lags in older distro images)

### Repo Setup UX (GitHub Pages example)
* **openSUSE (`zypper`)**:
  ```sh
  sudo zypper addrepo https://wavedrom.github.io/packages/rpm/ wavedrom
  sudo zypper refresh && sudo zypper in wavedrom
  ```
* **Fedora / RHEL (`dnf` / `yum`)**:
  ```sh
  sudo dnf config-manager --add-repo https://wavedrom.github.io/packages/rpm/wavedrom.repo
  sudo dnf install wavedrom
  ```
* **Debian / Ubuntu (`apt`)**:
  Add GPG key + `deb [signed-by=...] https://wavedrom.github.io/packages/deb stable main`, then `sudo apt install wavedrom`.

## Phase 3: Community & Other Ecosystem Managers

* **Homebrew tap** (`wavedrom/homebrew-tap`) — macOS + Linux; formula auto-updated in `release.yml`
* **AUR** (`wavedrom-bin`) — Arch Linux `PKGBUILD` pointing to GitHub Release tarball
* **nixpkgs** — PR to `NixOS/nixpkgs`
* **Scoop / Winget** — Windows package managers pointing to GitHub Release `.zip`
* **npm wrapper** (optional) — `optionalDependencies` per OS/arch so `npm i -g wavedrom-cli` installs the native binary

## Milestones

1. Add `nfpm.yaml` + attach `.rpm`, `.deb`, `.apk`, `.pkg.tar.zst` to `.github/workflows/release.yml`
2. Set up GPG signing + static RPM/APT repo (GitHub Pages or Cloudsmith)
3. Add `wavedrom/homebrew-tap` auto-update + AUR `wavedrom-bin` + Winget/Scoop manifests
