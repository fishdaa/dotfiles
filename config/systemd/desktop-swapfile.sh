#!/usr/bin/env bash
# Create (if missing) and activate a fixed-size disk swap file as a fallback
# behind zram. zram-generator-defaults already covers fast, RAM-backed swap
# (min(RAM, 8GB), high priority); this file only gets used if zram's
# compressed capacity is actually exhausted under real memory pressure,
# instead of the kernel going straight to OOM-killing something.
#
# A plain /etc/fstab entry cannot do this: Anaconda regenerates fstab from
# its own storage model during a real install and would not know about a
# swap file this Kickstart created in the build VM, so this runs as its own
# idempotent systemd service on the installed system instead.
set -euo pipefail

SWAPFILE=/swapfile
SIZE_MB=4096
PRIORITY=10

if swapon --show=NAME --noheadings | grep -qx "$SWAPFILE"; then
    exit 0
fi

if [[ ! -f "$SWAPFILE" ]]; then
    dd if=/dev/zero of="$SWAPFILE" bs=1M count="$SIZE_MB" status=none
    chmod 600 "$SWAPFILE"
    mkswap "$SWAPFILE" >/dev/null
fi

swapon --priority "$PRIORITY" "$SWAPFILE"
