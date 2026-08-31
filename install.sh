#!/usr/bin/env bash
# Provision the niri/noctalia desktop on top of a stock Fedora Minimal
# install. Run as root on the target machine after a normal, unmodified
# Anaconda install:
#
#   curl -fsSL https://raw.githubusercontent.com/fishdaa/dotfiles/main/install.sh | sudo bash
#
# Idempotent: safe to re-run after pulling config changes.
set -euo pipefail

if [[ $EUID -ne 0 ]]; then
    echo "Run as root, for example: sudo $0" >&2
    exit 1
fi

# Every temp path this script creates is queued here and removed by a single
# EXIT trap; a second `trap ... EXIT` would silently replace the first
# instead of running both.
cleanup_paths=()
cleanup() { rm -rf "${cleanup_paths[@]}"; }
trap cleanup EXIT

# A bootstrap re-exec (below) leaves its temp checkout dir here so this
# invocation, now running as a real file, can clean it up on exit.
if [[ -n "${DOTFILES_BOOTSTRAP_DIR:-}" ]]; then
    cleanup_paths+=("$DOTFILES_BOOTSTRAP_DIR")
fi

# When piped straight into bash (the documented `curl | sudo bash` usage),
# the script is read from stdin: there is no source file for BASH_SOURCE[0]
# to point at, and no local config/ tree to install from either. Bootstrap a
# full checkout into a temp dir, then re-exec from that real file instead of
# continuing to execute from stdin: bash reads a piped script off stdin
# lazily as it runs, so any later command that also reads stdin for its own
# input (e.g. a package manager prompt) would otherwise consume the
# remaining unread script text, corrupting execution with a bogus "syntax
# error near unexpected token" partway through. Re-execing a real file, with
# stdin detached, removes the whole class of bug rather than chasing each
# offending command individually.
if [[ -n "${BASH_SOURCE[0]:-}" && -f "${BASH_SOURCE[0]}" ]]; then
    ROOT_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
else
    bootstrap_dir=$(mktemp -d)
    curl -fsSL https://github.com/fishdaa/dotfiles/archive/refs/heads/main.tar.gz \
        | tar -xz -C "$bootstrap_dir"
    exec env DOTFILES_BOOTSTRAP_DIR="$bootstrap_dir" \
        bash "$bootstrap_dir/dotfiles-main/install.sh" < /dev/null
fi
TARGET_USER=${TARGET_USER:-${SUDO_USER:-}}

if [[ -z "$TARGET_USER" ]]; then
    echo "Could not determine the target user; set TARGET_USER=<name>" >&2
    exit 1
fi
target_home=$(getent passwd "$TARGET_USER" | cut -d: -f6)
[[ -n "$target_home" && -d "$target_home" ]] || {
    echo "No home directory found for $TARGET_USER" >&2
    exit 1
}
fedora_version=$(rpm -E %fedora)
arch=$(uname -m)

echo "==> Installing packages"
dnf -y install $(grep -v '^#' "$ROOT_DIR/packages.txt")

echo "==> Installing ReGreet"
source "$ROOT_DIR/config/greetd/regreet.version"
regreet_binary=$(mktemp)
cleanup_paths+=("$regreet_binary")
regreet_release_url="https://github.com/fishdaa/dotfiles/releases/download/regreet-f${fedora_version}-${arch}-v${version}-${commit:0:8}/regreet-f${fedora_version}-${arch}"
if curl -fsSL "$regreet_release_url" -o "$regreet_binary"; then
    echo "    using prebuilt release for Fedora ${fedora_version} ${arch}"
    chmod 0755 "$regreet_binary"
else
    echo "    no matching prebuilt release; building from source"
    "$ROOT_DIR/scripts/build-regreet.sh" "$regreet_binary"
fi
install -D -m 0755 "$regreet_binary" /usr/local/bin/regreet

echo "==> Creating the greetd greeter session user"
# Fedora's greetd package only creates a "greetd" system account for the
# daemon itself, not the separate "greeter" account config/greetd/config.toml
# runs the session as; per greetd's own docs, that account is the packager's
# responsibility to create, not greetd's. Without it greetd.service fails
# with "default session user 'greeter' not found" and just restart-loops
# (Restart=always), leaving a blank VT with no visible error since
# greeter-session.sh redirects the session command's output to /dev/null.
if id greeter >/dev/null 2>&1; then
    current_greeter_home=$(getent passwd greeter | cut -d: -f6)
    if [[ "$current_greeter_home" != "/var/lib/greeter" ]]; then
        usermod -d /var/lib/greeter greeter
    fi
else
    useradd --system --no-create-home --home-dir /var/lib/greeter --shell /sbin/nologin greeter
fi
mkdir -p /var/lib/greeter
chown greeter:greeter /var/lib/greeter
chmod 0750 /var/lib/greeter

echo "==> Installing system configuration"
mkdir -p /etc/greetd /etc/desktop /etc/niri /etc/pam.d /usr/local/bin \
    /usr/lib/systemd/system /usr/share/wayland-sessions \
    /etc/xdg/qt6ct/colors /usr/share/color-schemes /usr/share/backgrounds/desktop

install -D -m 0644 "$ROOT_DIR/config/greetd/config.toml" /etc/greetd/config.toml
install -D -m 0644 "$ROOT_DIR/config/greetd/regreet.toml" /etc/greetd/regreet.toml
install -D -m 0644 "$ROOT_DIR/config/greetd/regreet.css" /etc/greetd/regreet.css
install -D -m 0755 "$ROOT_DIR/config/greetd/greeter-session.sh" /usr/local/bin/desktop-greeter-session
install -D -m 0755 "$ROOT_DIR/config/greetd/desktop-preload.sh" /usr/local/bin/desktop-preload
install -D -m 0644 "$ROOT_DIR/config/greetd/greetd-cursor.conf" /etc/systemd/system/greetd.service.d/cursor.conf
install -D -m 0644 "$ROOT_DIR/config/wayland-sessions/niri.desktop" /usr/share/wayland-sessions/niri.desktop
rm -f /usr/share/wayland-sessions/sway.desktop
install -D -m 0755 "$ROOT_DIR/config/niri/session" /usr/local/bin/niri-session
install -D -m 0644 "$ROOT_DIR/config/niri/config.kdl" /etc/niri/config.kdl
install -D -m 0755 "$ROOT_DIR/config/niri/desktop-workspace-cycle.py" /usr/local/bin/desktop-workspace-cycle
# niri prefers $XDG_CONFIG_HOME/niri/config.kdl over /etc/niri/config.kdl and
# will silently shadow this install if one exists (e.g. auto-generated on a
# prior first launch), so remove it to keep /etc/niri/config.kdl authoritative.
rm -f "$target_home/.config/niri/config.kdl"
install -D -m 0755 "$ROOT_DIR/config/noctalia/desktop-noctalia-lockscreen.py" /usr/local/bin/desktop-noctalia-lockscreen
install -D -m 0644 "$ROOT_DIR/config/swaylock/config" /etc/desktop/swaylock.conf
install -D -m 0644 "$ROOT_DIR/config/pam.d/swaylock" /etc/pam.d/swaylock
install -D -m 0644 "$ROOT_DIR/config/pam.d/greetd" /etc/pam.d/greetd
install -D -m 0644 "$ROOT_DIR/config/systemd/desktop-swapfile.service" /usr/lib/systemd/system/desktop-swapfile.service
install -D -m 0755 "$ROOT_DIR/config/systemd/desktop-swapfile.sh" /usr/local/bin/desktop-swapfile
install -D -m 0644 "$ROOT_DIR/config/systemd/desktop-greeter-vt.service" /usr/lib/systemd/system/desktop-greeter-vt.service

install -D -m 0644 "$ROOT_DIR/config/qt6ct/colors/Catppuccin-Mocha.conf" /etc/xdg/qt6ct/colors/Catppuccin-Mocha.conf
install -D -m 0644 "$ROOT_DIR/config/kde/CatppuccinMocha.colors" /usr/share/color-schemes/CatppuccinMocha.colors
cat "$ROOT_DIR/config/kde/CatppuccinMocha.colors" "$ROOT_DIR/config/kde/kdeglobals-settings" > /etc/xdg/kdeglobals
chmod 0644 /etc/xdg/kdeglobals

install -D -m 0644 "$ROOT_DIR/config/wallpaper.svg" /usr/share/backgrounds/desktop.svg
for wp in "$ROOT_DIR"/config/wallpapers/*; do
    install -D -m 0644 "$wp" "/usr/share/backgrounds/desktop/$(basename "$wp")"
done

echo "==> Installing user configuration for $TARGET_USER ($target_home)"
user_gid=$(id -g "$TARGET_USER")
install_user_config() {
    local src=$1 dest=$2
    install -D -m 0644 "$src" "$target_home/$dest"
    chown "$TARGET_USER:$user_gid" "$target_home/$dest"
}
install_user_config "$ROOT_DIR/config/noctalia/config.toml" .config/noctalia/config.toml
install_user_config "$ROOT_DIR/config/alacritty/alacritty.toml" .config/alacritty/alacritty.toml
install_user_config "$ROOT_DIR/config/qt6ct/qt6ct.conf" .config/qt6ct/qt6ct.conf
install_user_config "$ROOT_DIR/config/qt6ct/colors/Catppuccin-Mocha.conf" .config/qt6ct/colors/Catppuccin-Mocha.conf
install_user_config "$ROOT_DIR/config/gtk/gtk.css" .config/gtk-3.0/gtk.css
install_user_config "$ROOT_DIR/config/gtk/gtk.css" .config/gtk-4.0/gtk.css
install -D -m 0644 /dev/null "$target_home/.local/state/noctalia/.setup-complete"
chown "$TARGET_USER:$user_gid" "$target_home/.local/state/noctalia/.setup-complete"
# `install -D` above creates any missing parent directories (.config,
# .config/noctalia, .local/state/noctalia, ...) as root, since this script
# runs as root; chowning the leaf files was not enough to make the target
# user's config trees writable by that user. xdg-user-dirs-update below runs
# as $TARGET_USER and fails to save user-dirs.dirs into a root-owned
# .config without this.
chown -R "$TARGET_USER:$user_gid" "$target_home/.config" "$target_home/.local"
runuser -u "$TARGET_USER" -- env HOME="$target_home" XDG_CONFIG_HOME="$target_home/.config" \
    LC_ALL=en_US.UTF-8 xdg-user-dirs-update

# The CachyOS COPR kernel is not signed for Secure Boot (no MOK enrollment,
# which needs an interactive confirmation at a firmware-level blue screen
# this script cannot automate). Installing it under Secure Boot leaves it as
# the new default boot entry (kernel-install picks the newest kernel), and
# the very first boot then fails hard: shim rejects it ("bad shim
# signature") and GRUB aborts before even reaching the initrd stage
# ("grub_cmd_initrd: you need to load the kernel first") instead of falling
# back to the still-signed Fedora kernel. Skip it entirely when Secure Boot
# is on rather than leave the machine unbootable by default.
if [[ "$(mokutil --sb-state 2>/dev/null)" == *"enabled"* ]]; then
    echo "==> Secure Boot is enabled; skipping the CachyOS kernel (unsigned, would leave the system unable to boot by default). Fedora's signed kernel remains the only kernel installed."
    # A previous run (before this check existed) may have already installed
    # it and left it as the default boot entry; remove it so re-running
    # install.sh repairs a machine already stuck on an unbootable default.
    if rpm -q kernel-cachyos >/dev/null 2>&1; then
        echo "    removing already-installed kernel-cachyos and resetting the default boot kernel"
        dnf -y remove 'kernel-cachyos*' || true
        rm -f /etc/yum.repos.d/kernel-cachyos.repo
        latest_fedora_kernel=$(rpm -q kernel --qf '%{version}-%{release}.%{arch}\n' | sort -V | tail -1)
        grubby --set-default "/boot/vmlinuz-${latest_fedora_kernel}" || true
    fi
else
    echo "==> Installing CachyOS kernel (Fedora kernel stays installed as fallback)"
    curl -fsSL "https://copr.fedorainfracloud.org/coprs/bieszczaders/kernel-cachyos/repo/fedora-${fedora_version}/bieszczaders-kernel-cachyos-fedora-${fedora_version}.repo" \
        -o /etc/yum.repos.d/kernel-cachyos.repo || true
    dnf -y install kernel-cachyos || echo "CachyOS kernel unavailable; Fedora kernel remains the boot kernel"
fi

echo "==> Installing Google Chrome"
cat > /etc/yum.repos.d/google-chrome.repo <<'REPO'
[google-chrome]
name=google-chrome
baseurl=https://dl.google.com/linux/chrome/rpm/stable/x86_64
enabled=1
gpgcheck=1
gpgkey=https://dl.google.com/linux/linux_signing_key.pub
REPO
dnf -y install google-chrome-stable || echo "Google Chrome install failed"

mkdir -p /etc/opt/chrome/policies/managed
cat > /etc/opt/chrome/policies/managed/catppuccin-theme.json <<'CHROMEPOLICY'
{
    "ExtensionInstallForcelist": [
        "bkkmolkhemgaeaeggcmfbghljjjoofoh;https://clients2.google.com/service/update2/crx"
    ]
}
CHROMEPOLICY

echo "==> Installing VS Code"
rpm --import https://packages.microsoft.com/keys/microsoft.asc
cat > /etc/yum.repos.d/vscode.repo <<'REPO'
[code]
name=Visual Studio Code
baseurl=https://packages.microsoft.com/yumrepos/vscode
enabled=1
gpgcheck=1
gpgkey=https://packages.microsoft.com/keys/microsoft.asc
REPO
dnf -y install code || echo "VS Code install failed"

echo "==> Installing Docker CE"
curl -fsSL https://download.docker.com/linux/fedora/docker-ce.repo \
    -o /etc/yum.repos.d/docker-ce.repo
dnf -y install docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin || \
    echo "Docker CE install failed"
systemctl enable docker.service
if ! id -nG "$TARGET_USER" | grep -qw docker; then
    usermod -aG docker "$TARGET_USER"
fi

echo "==> Installing fnm (Node.js version manager) for $TARGET_USER"
curl -fsSL "https://github.com/Schniz/fnm/releases/download/v1.39.0/fnm-linux.zip" \
    -o /tmp/fnm-linux.zip
unzip -q -o /tmp/fnm-linux.zip -d /usr/local/bin
chmod 0755 /usr/local/bin/fnm
rm -f /tmp/fnm-linux.zip
if ! grep -q 'fnm env' "$target_home/.bashrc" 2>/dev/null; then
    cat >> "$target_home/.bashrc" <<'FNMRC'

# fnm (Node.js version manager)
export FNM_DIR="$HOME/.local/share/fnm"
eval "$(/usr/local/bin/fnm env --use-on-cd --shell bash)"
FNMRC
    chown "$TARGET_USER:$user_gid" "$target_home/.bashrc"
fi
runuser -u "$TARGET_USER" -- env FNM_DIR="$target_home/.local/share/fnm" /usr/local/bin/fnm install 24 || \
    echo "fnm Node 24 install failed; $TARGET_USER can run 'fnm install 24' later"
runuser -u "$TARGET_USER" -- env FNM_DIR="$target_home/.local/share/fnm" /usr/local/bin/fnm default 24 || true

echo "==> Installing satty (screenshot annotation)"
satty_tmp=$(mktemp -d)
curl -fsSL "https://github.com/gabm/Satty/releases/download/v0.22.0/satty-x86_64-unknown-linux-gnu.tar.gz" \
    -o "$satty_tmp/satty.tar.gz"
tar -xzf "$satty_tmp/satty.tar.gz" -C "$satty_tmp"
install -m 0755 "$satty_tmp/satty" /usr/local/bin/satty
install -m 0644 "$satty_tmp/satty.desktop" /usr/share/applications/satty.desktop
install -D -m 0644 "$satty_tmp/assets/satty.svg" /usr/share/icons/hicolor/scalable/apps/satty.svg
rm -rf "$satty_tmp"

echo "==> Installing GTK theme and cursor theme"
theme_tmp=$(mktemp -d)
curl -fsSL "https://github.com/catppuccin/gtk/releases/download/v1.0.0-rc1/catppuccin-mocha-blue-standard+default.zip" \
    -o "$theme_tmp/catppuccin-gtk.zip"
unzip -q -o "$theme_tmp/catppuccin-gtk.zip" -d /usr/share/themes
curl -fsSL "https://github.com/ful1e5/Bibata_Cursor/releases/download/v2.0.6/Bibata-Modern-Classic.tar.xz" \
    -o "$theme_tmp/bibata.tar.xz"
mkdir -p /usr/share/icons
tar -xJf "$theme_tmp/bibata.tar.xz" -C /usr/share/icons
rm -rf "$theme_tmp"
gtk-update-icon-cache -f -t /usr/share/icons/Papirus-Dark || true

echo "==> Installing Gear Lever (AppImage support, via Flatpak)"
flatpak remote-add --if-not-exists flathub https://dl.flathub.org/repo/flathub.flatpakrepo
flatpak install -y flathub it.mijorus.gearlever || echo "Gear Lever install deferred until first boot"

echo "==> Enabling services"
systemctl enable greetd.service
systemctl enable desktop-greeter-vt.service
systemctl enable desktop-swapfile.service
systemctl enable cups.service cups-browsed.service avahi-daemon.service ipp-usb.service
systemctl set-default graphical.target

echo "==> Desktop provisioning complete for $TARGET_USER"
echo "Reboot to reach the greeter."
