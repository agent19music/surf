# Arch Linux package

Builds Deta Surf from this checkout and installs it as `deta-surf`. The name avoids
clashing with `surf`, the suckless browser in the Arch repos.

| File | Purpose |
| --- | --- |
| `PKGBUILD` | Builds with `yarn build` + `electron-builder --linux dir` (`LINUX_TARGETS=dir`) and installs to `/opt/deta-surf` |
| `deta-surf` | `/usr/bin` launcher with Wayland flags; reads `~/.config/deta-surf-flags.conf` if present |
| `deta-surf.desktop` | Desktop entry |

## Build and install

Needs Node >= 22.18, Yarn 1 and a Rust toolchain (plus `base-devel`, `clang`, `pkgconf`).

```bash
cd packaging/arch
makepkg -si
```

`pkgver` defaults to the version in `app/package.json`. Override it with
`SURF_PKGVER=1.4.7 makepkg -si`.

## Wayland

The launcher starts Surf with:

```
--ozone-platform-hint=auto --enable-features=WaylandWindowDecorations --enable-wayland-ime --wayland-text-input-version=3
```

To use different flags, put one flag per line in `~/.config/deta-surf-flags.conf`.
That file replaces the defaults entirely.

Launch with `deta-surf` or from the Surf desktop entry.
