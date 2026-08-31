# dotfiles agent guidance

This repo provisions a niri + noctalia desktop on top of a stock Fedora
Minimal install. `install.sh` is the only entry point: it installs packages,
builds ReGreet from source, and lays down every file under `config/` to its
target location on the host. There is no package manager for this repo's own
output — `install.sh`'s `install -D` calls are the single source of truth for
where each file goes. When adding a new file under `config/`, always add a
matching `install` line, or it will never reach a real system.

Use the other guides by task:

- [`niri.md`](niri.md): compositor config layout, the session launcher script,
  and the workspace-cycle helper.
- [`greetd-regreet.md`](greetd-regreet.md): the login/greeter stack, the
  ReGreet build and its patches, and how cursor theming reaches the greeter.
- [`theming.md`](theming.md): noctalia, GTK, Qt6ct, KDE color schemes, and
  cursor/icon theme wiring across every surface that needs it.
- [`boot-kernel.md`](boot-kernel.md): the CachyOS kernel and why it's gated
  on Secure Boot state.
- [`validation.md`](validation.md): how to check the repo actually matches a
  running host, and what to test after changing something.

## Naming convention

Nothing in this repo references a product name. Installed binaries, scripts,
and systemd units use a generic `desktop-*` prefix (`desktop-greeter-session`,
`desktop-preload`, `desktop-swapfile`, `desktop-workspace-cycle`,
`desktop-noctalia-lockscreen`, `desktop-greeter-vt.service`). Keep new files
consistent with that — no branded names or paths.

## Fast iteration

This repo is normally developed against a running host/VM rather than
reprovisioned from scratch on every change (a full `install.sh` run is slow
and mostly idempotent no-ops). The common loop is: edit a file under
`config/`, then push just that file to its live destination (see
[`validation.md`](validation.md) for how to find the destination and confirm
it applied), instead of rerunning the whole installer. Only rerun the full
installer when validating the fresh-install path itself.
