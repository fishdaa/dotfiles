# greetd / ReGreet login

## The `greeter` account is not created by the greetd package

Fedora's `greetd` RPM only creates a `greetd` system account for the daemon
itself (`/usr/lib/sysusers.d/greetd.conf`). It does **not** create the
separate `greeter` account that `config/greetd/config.toml` runs the session
as — per greetd's own upstream docs, that account is the packager/admin's
responsibility, not greetd's. `install.sh` creates it explicitly (home
`/var/lib/greeter`, `nologin` shell) before installing greetd's config.

If this step is ever missing or skipped, `greetd.service` fails with
`default session user 'greeter' not found` and restart-loops
(`Restart=always` in the unit). Since `greeter-session.sh` redirects the
session command's own stdout/stderr to `/dev/null`, this produces **no
visible error at all** — just a blank VT with a blinking cursor after
picking a kernel at the GRUB menu. If you ever see that, check
`journalctl -u greetd -b` for this message before assuming it's a graphics
or kernel problem.

## The chain

`greetd` (`config/greetd/config.toml`) runs as VT 1 and launches
`/usr/local/bin/desktop-greeter-session` (from
`config/greetd/greeter-session.sh`) as the `greeter` user. That script:

1. Kicks off `desktop-preload` in the background — best-effort page-cache
   warming for the graphical session, since niri itself cannot start until
   after PAM auth succeeds (no DRM master / logind session yet). See the
   comment at the top of `config/greetd/desktop-preload.sh` for why the file
   list is derived from `/proc/$(pgrep noctalia)/maps` rather than a glob.
2. Exports cursor env vars, then `exec`s `cage -s -m last -- regreet` with
   `/etc/greetd/regreet.toml` and `/etc/greetd/regreet.css`.

`regreet.toml` sets `skip_selection = true` — the bundled ReGreet session
directory only contains the niri entry, so there's nothing to select.

`desktop-greeter-vt.service` runs `chvt 1` after `greetd.service` starts;
without it the greeter can end up on the wrong VT depending on what kernel
messages were printed during boot.

`config/pam.d/greetd` has a non-obvious ordering requirement — read the
comment block in the file before touching it. Getting `pam_selinux.so
close`/`open` out of order manifests as the *password* appearing rejected
when authentication actually succeeded and SELinux killed the session after
the fact (denied `start` on `niri.service` in `xdm_t` domain).

## ReGreet: prebuilt release, source build as fallback

`config/greetd/regreet.version` pins ReGreet to a specific tag *and* commit
(the commit check exists because the tag alone doesn't guarantee a stable
checkout) — it's the single source of truth read by both
`scripts/build-regreet.sh` and `install.sh`.

`install.sh` does **not** build ReGreet on every install. It first tries to
download a prebuilt binary from a GitHub Release asset named
`regreet-f<fedora_version>-<arch>` under tag
`regreet-f<fedora_version>-<arch>-v<version>-<commit8>` (e.g.
`regreet-f44-x86_64-v0.5.0-290e6f8d`). Only if that download fails (no
release published for this Fedora version/arch yet) does it fall back to
`scripts/build-regreet.sh`, which compiles ReGreet from source with two
patches from `config/greetd/` applied on top of pristine sources:

- `regreet-layout.patch`
- `regreet-single-user.patch`

The build always starts from `git checkout --force -- src` before applying
patches, so stale patches from a previous build can't linger. `cargo clean`
only runs when the commit marker file is missing (a fresh commit), not on
every invocation — normal rebuilds reuse the cargo cache.

**The binary is not portable across Fedora versions** — it links against
system glibc/gtk4/gtk4-layer-shell. Whenever `regreet.version`'s `commit`
changes (a patch rebase) or a new Fedora version needs to be supported, run
`scripts/release-regreet.sh` (requires `gh` authenticated with repo scope) to
build and publish/update the matching release asset. Until that's done for a
given Fedora version, `install.sh` transparently falls back to building from
source on that version — nothing breaks, installs on unreleased versions are
just slower.

## Cursor theming reaching the greeter

The greeter runs as its own user before niri's session env vars exist, so the
cursor theme is set independently in **four** places that must all agree:

- `config/greetd/regreet.toml` (`[env]` and `[GTK]` sections)
- `config/greetd/greeter-session.sh` (env vars for `cage`/`regreet` itself)
- `config/greetd/greetd-cursor.conf` (systemd drop-in for `greetd.service`,
  installed to `/etc/systemd/system/greetd.service.d/cursor.conf` — this is
  what makes `XCURSOR_THEME` etc. visible to greetd's own process tree, not
  just the ones the session scripts export)
- `config/niri/session` (the post-login theme, see [`niri.md`](niri.md))

If the cursor looks right after login but wrong on the greeter (or vice
versa), check these four for a mismatch first — see
[`theming.md`](theming.md) for the full theming picture including icons and
GTK/Qt.

## Checks

- `systemctl status greetd.service` — should be `active (running)`; check
  `journalctl -u greetd.service` for regreet/cage failures.
- After changing `regreet.toml` or `regreet.css`, restart greetd to see the
  change: `systemctl restart greetd.service` (this kills the active
  greeter — only do this from a different VT/session, not the one you're
  testing from).
- After changing `greetd-cursor.conf`: `systemctl daemon-reload && systemctl
  restart greetd.service` — drop-ins are not picked up without a
  daemon-reload.
- To rebuild ReGreet after a patch change: rerun
  `scripts/build-regreet.sh <output>` and diff the resulting binary's build
  log for patch-apply failures (a patch that no longer applies fails loudly,
  it does not silently skip).
