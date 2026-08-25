#!/usr/bin/env python3
"""Materialise the default Noctalia lock-screen layout.

Noctalia stores lock-screen widgets per output, keyed by the connector name
(``lockscreen-login-box@eDP-1``), with absolute pixel geometry. Those keys
cannot be shipped in the preset because the connector names and the
resolution are only known on the running machine, so this helper writes them
on first login instead.

It runs once per user: after the stamp file exists, the lock screen belongs to
the user and Noctalia's own editor output is left alone.
"""

import json
import os
import re
import subprocess
import sys
import time

HOME = os.path.expanduser("~")
SETTINGS = os.path.join(HOME, ".local/state/noctalia/settings.toml")
STAMP = os.path.join(HOME, ".local/state/desktop/noctalia-lockscreen.stamp")

# Fractions of the output's logical size, so the layout holds on any monitor.
TIME_BOX = (0.32, 0.18)
TIME_CENTER = (0.50, 0.30)
DATE_BOX = (0.28, 0.045)
DATE_CENTER = (0.50, 0.41)
LOGIN_BOX = (0.43, 0.20)
LOGIN_CENTER = (0.50, 0.64)

TIME_FORMAT = "{:%H:%M}"
DATE_FORMAT = "{:%A, %B %-d}"
FONT = "Fira Code"


def niri_outputs(attempts=10, delay=1.0):
    """Return {name: (logical_width, logical_height)} once niri answers."""
    env = dict(os.environ)
    if "NIRI_SOCKET" not in env:
        runtime = env.get("XDG_RUNTIME_DIR", "/run/user/%d" % os.getuid())
        display = env.get("WAYLAND_DISPLAY", "wayland-1")
        try:
            socks = sorted(
                os.path.join(runtime, name)
                for name in os.listdir(runtime)
                if name.startswith("niri.%s." % display) and name.endswith(".sock")
            )
        except OSError:
            socks = []
        if socks:
            env["NIRI_SOCKET"] = socks[-1]

    for attempt in range(attempts):
        try:
            raw = subprocess.run(
                ["niri", "msg", "--json", "outputs"],
                capture_output=True, text=True, check=True, env=env,
            ).stdout
        except (OSError, subprocess.CalledProcessError):
            time.sleep(delay)
            continue
        found = {}
        for name, info in json.loads(raw).items():
            logical = info.get("logical") or {}
            width = logical.get("width")
            height = logical.get("height")
            if width and height:
                found[name] = (float(width), float(height))
        if found:
            return found
        time.sleep(delay)
    return {}


def widget(key, wtype, output, size, box, center, settings):
    width, height = size
    body = [
        '    [lockscreen_widgets.widget."%s"]' % key,
        "    box_height = %.1f" % (height * box[1]),
        "    box_width = %.1f" % (width * box[0]),
        "    cx = %.1f" % (width * center[0]),
        "    cy = %.1f" % (height * center[1]),
        "    enabled = true",
        '    output = "%s"' % output,
        "    placement_height = %.1f" % height,
        "    placement_width = %.1f" % width,
        "    rotation = 0.0",
        '    type = "%s"' % wtype,
        "",
        '        [lockscreen_widgets.widget."%s".settings]' % key,
    ]
    body += ["        %s" % line for line in settings]
    body.append("")
    return "\n".join(body)


def build_section(outputs):
    order = []
    blocks = []
    for index, (output, size) in enumerate(sorted(outputs.items()), start=1):
        time_key = "lockscreen-widget-%016x@%s" % (index * 2 - 1, output)
        date_key = "lockscreen-widget-%016x@%s" % (index * 2, output)
        login_key = "lockscreen-login-box@%s" % output
        order += [time_key, date_key, login_key]

        blocks.append(widget(
            login_key, "login_box", output, size, LOGIN_BOX, LOGIN_CENTER,
            [
                'background_color = "surface_variant"',
                "background_opacity = 0.88",
                "background_radius = 20.0",
                "center_password_text = false",
                "input_opacity = 1.0",
                # A pill password field; Noctalia clamps button rounding.
                "input_radius = 22.0",
                'layout = "regular"',
                "show_caps_lock = true",
                "show_keyboard_layout = true",
                "show_login_button = true",
                "show_media = true",
                "show_session_buttons = true",
                # The greeter-style layout speaks for itself.
                "show_unlock_hint = false",
                "show_weather = true",
            ],
        ))
        blocks.append(widget(
            time_key, "clock", output, size, TIME_BOX, TIME_CENTER,
            [
                "background_opacity = 0.0",
                'font_family = "%s"' % FONT,
                'format = "%s"' % TIME_FORMAT,
            ],
        ))
        blocks.append(widget(
            date_key, "clock", output, size, DATE_BOX, DATE_CENTER,
            [
                "background_opacity = 0.0",
                'font_family = "%s"' % FONT,
                'format = "%s"' % DATE_FORMAT,
            ],
        ))

    header = [
        "[lockscreen_widgets]",
        "enabled = true",
        "schema_version = 2",
        "widget_order = [ %s ]" % ", ".join('"%s"' % key for key in order),
        "",
        "    [lockscreen_widgets.grid]",
        "    cell_size = 16",
        "    major_interval = 4",
        "    visible = false",
        "",
    ]
    return "\n".join(header) + "\n".join(blocks)


def strip_section(text, name):
    """Drop a top-level table and everything nested under it."""
    out = []
    skipping = False
    for line in text.splitlines():
        if re.match(r"^\[", line):
            skipping = line.strip().startswith("[%s]" % name) or line.strip().startswith(
                "[%s." % name
            )
        elif skipping and re.match(r"^\s*\[", line):
            stripped = line.strip()
            skipping = stripped.startswith("[%s." % name)
            if not skipping:
                out.append(line)
                continue
        if not skipping:
            out.append(line)
    return "\n".join(out).rstrip("\n")


def main():
    force = "--force" in sys.argv[1:]
    if os.path.exists(STAMP) and not force:
        return 0

    outputs = niri_outputs()
    if not outputs:
        print("desktop-noctalia-lockscreen: no niri outputs; leaving settings alone",
              file=sys.stderr)
        return 1

    existing = ""
    if os.path.exists(SETTINGS):
        with open(SETTINGS) as handle:
            existing = handle.read()
    if "config_version" not in existing:
        existing = "config_version = 13\n" + existing

    kept = strip_section(existing, "lockscreen_widgets")
    merged = kept.rstrip("\n") + "\n\n" + build_section(outputs)

    os.makedirs(os.path.dirname(SETTINGS), exist_ok=True)
    with open(SETTINGS, "w") as handle:
        handle.write(merged)

    os.makedirs(os.path.dirname(STAMP), exist_ok=True)
    with open(STAMP, "w") as handle:
        handle.write("written for: %s\n" % " ".join(sorted(outputs)))

    subprocess.run(["noctalia", "msg", "config-reload"], check=False,
                   stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    return 0


if __name__ == "__main__":
    sys.exit(main())
