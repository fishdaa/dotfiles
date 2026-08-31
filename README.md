# dotfiles

Provisions a niri + noctalia desktop, plus a development workstation on top,
on a stock Fedora Minimal install. No custom ISO, no `livemedia-creator`, no
kickstart `%post` — install Fedora Minimal normally, create a user, then run:

```bash
curl -fsSL https://raw.githubusercontent.com/fishdaa/dotfiles/main/install.sh | sudo bash
```

`install.sh` is the only entry point and is idempotent — safe to re-run after
pulling config changes. It targets `$SUDO_USER` (or `TARGET_USER=<name>` if
run some other way) for per-user configuration; system-wide configuration
applies regardless.

## What it sets up

- **Desktop**: niri (Wayland compositor) with custom keybindings and window
  rules, Noctalia (shell/bar/launcher/lock), swaybg wallpapers, swayidle.
- **Login**: greetd + ReGreet, with a single niri session (no session
  picker). ReGreet is downloaded as a prebuilt binary matching the target
  Fedora version/arch when available, falling back to a from-source build
  otherwise — see `config/greetd/regreet.version` and
  `scripts/release-regreet.sh`.
- **Theming**: Catppuccin Mocha everywhere — GTK, Qt (via qt6ct), KDE
  Frameworks apps, GTK icon theme (Papirus-Dark), Bibata-Modern-Classic
  cursors.
- **Kernel**: the CachyOS kernel, only when Secure Boot is off (it's
  unsigned; Fedora's signed kernel is always kept installed and is the only
  one installed at all when Secure Boot is on).
- **Apps and dev tooling**: Google Chrome, VS Code, Docker CE, fnm (Node.js
  version manager, defaults to Node 24), satty (screenshot annotation), Gear
  Lever (AppImage support via Flatpak), CUPS printing.

## Documentation

See [`AGENTS.md`](AGENTS.md) for how the pieces fit together (niri config
layout and its `~/.config` shadowing trap, the greetd/ReGreet login chain,
the full theming map across toolkits, and how to check a live host actually
matches this repo).
