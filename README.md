# dotfiles

Provisions the niri + noctalia desktop on top of a stock Fedora Minimal
install. No custom ISO, no `livemedia-creator`, no kickstart `%post` — install
Fedora Minimal normally, create a user, then run:

```bash
curl -fsSL https://raw.githubusercontent.com/fishdaa/dotfiles/main/install.sh | sudo bash
```

`install.sh` installs the required packages, builds ReGreet from source,
lays down configuration for niri, Noctalia, greetd/ReGreet, swaylock,
Alacritty, Qt/GTK theming, and enables the relevant services. It is
idempotent — re-run it after pulling config changes.

It targets `$SUDO_USER` (or `TARGET_USER=<name>` if run some other way) for
per-user configuration; system-wide configuration applies regardless.
