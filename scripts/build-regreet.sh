#!/usr/bin/env bash
set -euo pipefail

output=${1:?usage: $0 /path/to/regreet-binary}
version=0.5.0
commit=290e6f8d65b7034c5b63bc950a20bcf8277ebe5f
build_root=${REGREET_BUILD_ROOT:-${TMPDIR:-/tmp}/desktop-regreet-build}
source_dir="$build_root/ReGreet"
ROOT_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)

mkdir -p "$build_root"
if [[ ! -d "$source_dir/.git" ]]; then
    git clone --depth 1 --branch "$version" \
        https://github.com/rharish101/ReGreet.git "$source_dir"
fi

actual_commit=$(git -C "$source_dir" rev-parse HEAD)
if [[ "$actual_commit" != "$commit" ]]; then
    git -C "$source_dir" fetch --depth 1 origin "$commit"
    git -C "$source_dir" checkout --detach "$commit"
    actual_commit=$(git -C "$source_dir" rev-parse HEAD)
fi
[[ "$actual_commit" == "$commit" ]] || {
    echo "ReGreet source commit mismatch: $actual_commit" >&2
    exit 1
}

# Start from pristine sources so stale patches from earlier builds cannot linger.
git -C "$source_dir" checkout --force -- src

for patch in regreet-layout regreet-single-user; do
    git -C "$source_dir" apply "$ROOT_DIR/config/greetd/$patch.patch"
done

# Compile with a private session directory containing only this image.s Niri.
build_marker="$build_root/.session-dirs-$commit"
if [[ ! -e "$build_marker" ]]; then
    cargo clean --manifest-path "$source_dir/Cargo.toml"
fi
SESSION_DIRS=/usr/share/desktop/wayland-sessions \
    cargo build --release --locked --manifest-path "$source_dir/Cargo.toml"
touch "$build_marker"
install -D -m 0755 "$source_dir/target/release/regreet" "$output"
