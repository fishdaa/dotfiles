# niri window manager

## Files

- `config/niri/config.kdl` -> `/etc/niri/config.kdl` (system-wide, KDL format).
- `config/niri/session` -> `/usr/local/bin/niri-session` (shell launcher,
  see below).
- `config/niri/desktop-workspace-cycle.py` -> `/usr/local/bin/desktop-workspace-cycle`.
- `config/wayland-sessions/niri.desktop` -> `/usr/share/wayland-sessions/niri.desktop`
  (the entry ReGreet lists as a login session).

## The `$XDG_CONFIG_HOME/niri/config.kdl` trap

niri prefers a per-user `~/.config/niri/config.kdl` over `/etc/niri/config.kdl`
if one exists, and will silently use it instead — no error, no log line
pointing at the shadowing file. niri can auto-generate that file on a user's
first launch before `install.sh` has run. `install.sh` removes
`$target_home/.config/niri/config.kdl` after installing the system config so
`/etc/niri/config.kdl` stays authoritative. If niri config changes don't seem
to take effect on a host, check for a stray `~/.config/niri/config.kdl` first
— this is the most likely cause.

## The session launcher (`config/niri/session`)

This is not niri's own binary — it's a wrapper installed as `niri-session`
that:

1. Exports desktop environment variables (cursor theme/size, Qt platform
   theme, icon theme) and mirrors them into `gsettings` for GTK apps that read
   settings that way instead of environment variables.
2. Hands off to Fedora's packaged niri session launcher
   (`/usr/bin/niri-session`), which is required for correct logind/DRM device
   ownership — do not `exec niri` directly here.
3. Logs to `$XDG_STATE_HOME/desktop/niri-session.log` so a failed login is
   debuggable without cluttering the greeter's own terminal.

The cursor theme name here must match `config/greetd/regreet.toml`,
`config/greetd/greeter-session.sh`, and `config/greetd/greetd-cursor.conf` —
see [`theming.md`](theming.md).

## Startup and behavior (`config.kdl`)

- `spawn-at-startup` launches `swaybg` (wallpaper), `noctalia -d` (the
  shell/bar), the noctalia lockscreen helper, and `swayidle` (idle lock).
  `swayidle` tries `noctalia msg session lock` first and falls back to
  `swaylock` — same fallback pattern used by the `Super+L` bind — so the
  locked session looks the same whether or not noctalia is running.
- `layout { background-color "#1e1e2e" }` matches noctalia's wallpaper
  `fill_color` (see [`theming.md`](theming.md)) so the very first compositor
  frame after login doesn't flash a different color before swaybg starts.
- `window-rule` blocks are workarounds for specific apps (Steam toast
  notification placement, apps that don't respect
  `default-column-width` when "maximized") — read the comment above each one
  before touching it, they exist because of observed bugs, not preference.
- `desktop-workspace-cycle` (Super+Page_Up/Page_Down) exists because niri's
  built-in `focus-workspace-down/up` stop at the ends of a monitor's
  workspace list instead of wrapping; there's no built-in wrapping variant
  for workspaces the way there is for columns.

## Checks

- Validate the KDL syntax without touching a running compositor:
  `niri validate -c config/niri/config.kdl` (run on a host with niri
  installed).
- After editing `config.kdl` on a live host, reload with `niri msg
  action load-config-file` or log out/in — niri does not hot-reload on save.
- After editing `config/niri/session`, a full logout/login is required since
  it only runs once at session start.
