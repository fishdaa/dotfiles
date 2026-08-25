#!/bin/sh
# Warm the page cache for the graphical session while the greeter waits for a
# password.
#
# The compositor itself cannot be started before authentication: Niri needs DRM
# master and the user's logind session, neither of which exists until PAM
# succeeds (see docs/decisions/0002-single-niri-session.md). What can be moved
# off the login path is the disk I/O. Everything below is world-readable, so
# the unprivileged `greeter` user can fault it in; after login the same pages
# are already resident and exec becomes memory-speed.
#
# The file set is derived from what a running session actually maps
# (`/proc/$(pgrep -x noctalia)/maps`), not from a broad glob:
#
#   - Noctalia links Qt statically, so /usr/lib64/libQt6* is never mapped and
#     warming it would waste hundreds of megabytes.
#   - libLLVM and libgallium dominate the session's mapped bytes, but the
#     greeter's own GL stack has already faulted them in by this point.
#
# Best-effort throughout: a missing binary, an unreadable file, or a
# low-memory host simply skips the warm-up. It must never delay the greeter.

set -u

# Never warm more than this, whatever the file set resolves to.
max_warm_kb=262144
# Leave an order of magnitude of headroom so warming cannot push a small
# machine into reclaim.
min_available_kb=1572864

available_kb=$(awk '/^MemAvailable:/ {print $2}' /proc/meminfo 2>/dev/null || echo 0)
[ "$available_kb" -ge "$min_available_kb" ] || exit 0

# Never compete with the greeter for CPU or disk.
renice 19 -p $$ >/dev/null 2>&1 || true
command -v ionice >/dev/null 2>&1 && ionice -c 3 -p $$ >/dev/null 2>&1

list=$(mktemp) || exit 0
trap 'rm -f "$list"' EXIT

# Resolve symlinks so a library is not warmed once per alias.
add() {
    [ -f "$1" ] && [ -r "$1" ] || return 0
    readlink -f "$1" >>"$list" 2>/dev/null
}

# Ordered by what the user waits on: compositor first, then the shell.
for binary in niri noctalia swaybg; do
    path=$(command -v "$binary" 2>/dev/null) || continue
    add "$path"
    ldd "$path" 2>/dev/null | awk '$3 ~ /^\// {print $3}' | while IFS= read -r lib; do
        add "$lib"
    done
done

# Noctalia's QML sources and assets, read at every start.
if [ -d /usr/share/noctalia ]; then
    find /usr/share/noctalia -type f -readable -print >>"$list" 2>/dev/null
fi

# ICU is dlopened for text shaping, so ldd does not report it. Warm only the
# three modules the shell maps, not the whole libicu* family.
for lib in /usr/lib64/libicudata.so.* /usr/lib64/libicui18n.so.* \
           /usr/lib64/libicuuc.so.*; do
    add "$lib"
done

add /usr/share/backgrounds/desktop/midnight-arcs.png

# Fault the pages in, stopping at the budget. Reading is enough; the kernel
# keeps the pages until something reclaims them.
warmed_kb=0
sort -u "$list" | while IFS= read -r file; do
    size_kb=$(( ( $(stat -Lc %s "$file" 2>/dev/null || echo 0) + 1023 ) / 1024 ))
    warmed_kb=$(( warmed_kb + size_kb ))
    [ "$warmed_kb" -le "$max_warm_kb" ] || break
    dd if="$file" of=/dev/null bs=1M status=none 2>/dev/null || true
done
