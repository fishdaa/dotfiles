# Validation and host-sync checks

This repo has no test suite — validation means confirming the tracked files
actually match what `install.sh` would produce on a real host, and that the
services relying on them come up. There are two directions this can drift:

- **Repo ahead of host**: you edited `config/` but haven't pushed the change
  to the live host you're iterating on.
- **Host ahead of repo**: someone (or a previous session) changed something
  live — e.g. added a systemd drop-in by hand — without capturing it back
  into `config/` and adding the matching `install.sh` line.

Both have happened in this repo. Check for both.

## Building the source -> destination map

`install.sh`'s `install -D` / `install_user_config` calls are the only
authoritative map from `config/*` to host paths. Extract it directly rather
than assuming a naming convention (some paths rename, e.g.
`config/greetd/greeter-session.sh` -> `/usr/local/bin/desktop-greeter-session`):

```bash
grep -nE '^\s*(install|ln|cp|mkdir)\s+-' install.sh
```

Read each line's source and destination by hand — `install -D -m <mode> SRC
DST`. Per-user files go through the `install_user_config` helper (source,
then a path relative to `$target_home`).

## Diffing repo against a live host

Once you have the map, diff every pair. On the host itself:

```bash
diff -u <repo>/config/niri/session /usr/local/bin/niri-session
```

Do this for every mapped file, not just the ones you think you changed —
drift in files you didn't touch is exactly what catches an untracked manual
host edit. A missing destination file is also a finding (something
`install.sh` should have created but hasn't been run since being added).

Files installed to `$target_home/...` are owned by the target user and
`0644`; system files under `/etc`, `/usr/local/bin`, `/usr/lib/systemd` are
root-owned and typically need `sudo` to update directly.

## After syncing a file to a live host

Some files take effect immediately, some need a service restart, some need a
full re-login — see the per-topic docs for specifics:

- niri config/session changes: [`niri.md`](niri.md#checks)
- greetd/regreet changes: [`greetd-regreet.md`](greetd-regreet.md#checks)
- theming changes: [`theming.md`](theming.md#checks)

## Before committing a new file under `config/`

A new file with no `install.sh` line is invisible to a fresh install — it
will exist in the repo and (if you tested it) on your dev host, but nowhere
else. Before committing:

1. Confirm there's an `install -D` (or `install_user_config`) line for it.
2. Confirm the destination path matches what you actually tested on the live
   host — copy-paste drift here (testing against one path, wiring up another
   in `install.sh`) is easy to miss since both look plausible.
3. If it's a systemd unit or drop-in, confirm whether `install.sh` needs a
   `systemctl daemon-reload` near it, or whether it's covered by one of the
   `systemctl enable` calls at the end of the script running on a fresh boot
   where nothing is loaded yet (no reload needed in that case — only add one
   if the file can land on an *already-running* system as part of normal
   iteration).

## Package list

`packages.txt` is a flat list installed in one `dnf install` call — if a new
`config/` file needs a runtime dependency (a binary it execs, a library it
links against) that isn't already pulled in transitively, add it here rather
than assuming it happens to be present.
