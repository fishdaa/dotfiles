# greetd / ReGreet login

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

## ReGreet build (`scripts/build-regreet.sh`)

ReGreet is built from source, pinned to a specific tag *and* commit
(`version`/`commit` in the script — the commit check exists because the tag
alone doesn't guarantee a stable checkout). Two patches from
`config/greetd/` are applied on top of pristine sources every build:

- `regreet-layout.patch`
- `regreet-single-user.patch`

The build always starts from `git checkout --force -- src` before applying
patches, so stale patches from a previous build can't linger. `cargo clean`
only runs when the commit marker file is missing (a fresh commit), not on
every invocation — normal rebuilds reuse the cargo cache.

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
