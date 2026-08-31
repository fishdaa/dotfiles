# Theming

Everything targets Catppuccin Mocha, dark, with Papirus-Dark icons and
Bibata-Modern-Classic cursors. There is no single theme switcher — each
toolkit/app family reads its colors from a different place, and they all have
to be kept in sync by hand.

## Surfaces and their config

| Surface | File | Notes |
|---|---|---|
| noctalia (shell/bar/lock) | `config/noctalia/config.toml` | `[theme] builtin = "Catppuccin"`. User changes made in the Noctalia Settings UI land in `~/.local/state/noctalia/settings.toml` and override this file — this file is only the first-run default. |
| GTK 3/4 apps | `config/gtk/gtk.css` | Installed identically to both `~/.config/gtk-3.0/gtk.css` and `~/.config/gtk-4.0/gtk.css` (same file, two destinations). Manual Catppuccin accents, not a full GTK theme — GTK's own theme stays `Adwaita:dark`/`Adwaita` (see `GTK_THEME` in `config/niri/session`). |
| Qt/KDE Frameworks apps | `config/qt6ct/colors/Catppuccin-Mocha.conf`, `config/qt6ct/qt6ct.conf`, `config/kde/kdeglobals-settings` | See below — this is the trickiest one. |
| Cursor | `config/greetd/regreet.toml`, `config/greetd/greeter-session.sh`, `config/greetd/greetd-cursor.conf`, `config/niri/session` | Set independently in 4 places; see [`greetd-regreet.md`](greetd-regreet.md#cursor-theming-reaching-the-greeter). |
| Icons | `qt6ct.conf`, `kdeglobals-settings`, `config/niri/session` (gsettings), `regreet.toml` | `Papirus-Dark` everywhere. |
| Wallpaper | `config/wallpapers/*`, `config/wallpaper.svg` (login background) | `install.sh` copies every file under `config/wallpapers/` to `/usr/share/backgrounds/desktop/`; noctalia's `directory`/`directory_dark` point at that same folder. |

## Qt/KDE: two config layers, one trap

Plain Qt apps (via `qt6ct` platform theme) and KDE Frameworks apps
(Dolphin, etc.) do **not** read the same settings, even though both are
"Qt":

- Plain Qt apps read `qt6ct.conf` (`QT_QPA_PLATFORMTHEME=qt6ct` is set in
  `config/niri/session`), which points `color_scheme_path` at
  `Catppuccin-Mocha.conf`.
- KDE Frameworks apps instantiate `KColorSchemeManager` at startup, which
  reads `ColorScheme=CatppuccinMocha` from `/etc/xdg/kdeglobals`
  (`[UiSettings]` in `kdeglobals-settings`) — a *different* key pointing at
  the *base name* of a `.colors` file in `/usr/share/color-schemes`, not a
  path and not the scheme's display name. Get this wrong (or omit it) and
  KDE Frameworks apps silently ignore every other color setting and render
  in the compiled-in light Breeze palette instead of erroring.

`/etc/xdg/kdeglobals` itself is not a tracked file — `install.sh` builds it
by concatenating `config/kde/CatppuccinMocha.colors` (the actual palette,
also installed standalone to `/usr/share/color-schemes/`) with
`config/kde/kdeglobals-settings` (everything else). Edit the two source files
under `config/kde/`, never the generated `/etc/xdg/kdeglobals` on a host.

## Color consistency notes

- `layout { background-color "#1e1e2e" }` in `config/niri/config.kdl` and
  `fill_color = "#1e1e2e"` in noctalia's `[wallpaper]` section are
  deliberately the same value — one paints the compositor's base layer, the
  other fills any uncovered/cropped area around the wallpaper. If they drift
  apart you'll see a visible seam or flash between them during startup and
  wallpaper transitions.
- `#1e1e2e` is Catppuccin Mocha's `base` color — if you're changing the
  palette, that's the value both of the above need to track.

## Checks

- After changing `gtk.css`: no restart needed for most apps, GTK reloads CSS
  live; if an already-running app doesn't pick it up, restart it.
- After changing `qt6ct.conf` or the Catppuccin `.conf`: restart the Qt app
  (`qt6ct` itself has a live preview via `qt6ct` command if installed).
- After changing `kdeglobals-settings` or `CatppuccinMocha.colors`: rebuild
  `/etc/xdg/kdeglobals` the same way `install.sh` does (`cat` the two files
  together) and restart the KDE Frameworks app — there's no hot reload.
- To spot-check which surfaces are actually in sync with the repo on a live
  host, see [`validation.md`](validation.md).
