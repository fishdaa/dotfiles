#!/usr/bin/env bash
# Build ReGreet from source once and publish it as a GitHub Release asset so
# install.sh can download a prebuilt binary instead of compiling on every
# target host. Run this manually (or from CI) whenever config/greetd/*.patch
# or config/greetd/regreet.version changes; install.sh falls back to
# building from source itself if no matching release asset exists.
#
# Requires: gh (authenticated with repo scope), cargo/rustc, the ReGreet
# build dependencies in packages.txt.
#
# The release is scoped to the Fedora version and architecture it was built
# on/for, since the binary links against system glibc/gtk4/gtk4-layer-shell
# and is not portable across Fedora releases.
set -euo pipefail

fedora_version=${FEDORA_VERSION:-$(rpm -E %fedora)}
arch=$(uname -m)
ROOT_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
source "$ROOT_DIR/config/greetd/regreet.version"

tag="regreet-f${fedora_version}-${arch}-v${version}-${commit:0:8}"
asset_name="regreet-f${fedora_version}-${arch}"

build_dir=$(mktemp -d)
trap 'rm -rf "$build_dir"' EXIT
# `gh release upload path#label` only sets the display label shown on the
# release page — the actual download filename in the asset URL is the
# basename of `path` itself. The asset must be named on disk, not via #label.
asset_path="$build_dir/$asset_name"
echo "==> Building ReGreet ${version} (${commit:0:8}) for Fedora ${fedora_version} ${arch}"
"$ROOT_DIR/scripts/build-regreet.sh" "$asset_path"

echo "==> Publishing $tag ($asset_name)"
if gh release view "$tag" --repo fishdaa/dotfiles >/dev/null 2>&1; then
    gh release upload "$tag" "$asset_path" --repo fishdaa/dotfiles --clobber
else
    gh release create "$tag" "$asset_path" \
        --repo fishdaa/dotfiles \
        --title "ReGreet ${version} (${commit:0:8}) — Fedora ${fedora_version} ${arch}" \
        --notes "Prebuilt regreet binary for install.sh. Built from rharish101/ReGreet@${commit} with config/greetd/*.patch applied."
fi
