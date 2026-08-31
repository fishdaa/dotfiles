#!/bin/sh
# Warm the desktop's page cache in the background while the greeter waits for
# a password, so the session starts from memory instead of disk. Best-effort:
# it must never delay or fail the greeter.
/usr/local/bin/desktop-preload >/dev/null 2>&1 &

export XCURSOR_THEME=Bibata-Modern-Classic
export XCURSOR_SIZE=24
export XCURSOR_PATH=/usr/share/icons:/usr/local/share/icons
export WLR_XCURSOR_THEME=Bibata-Modern-Classic
export WLR_XCURSOR_SIZE=24

exec dbus-run-session cage -s -m last -- regreet \
  --config /etc/greetd/regreet.toml \
  --style /etc/greetd/regreet.css \
  >/dev/null 2>&1
