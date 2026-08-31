# Kernel and Secure Boot

`install.sh` installs the CachyOS kernel (from the `bieszczaders/kernel-cachyos`
COPR) as a performance-oriented alternative to Fedora's stock kernel, but
**only when Secure Boot is off**.

## Why it's gated

The CachyOS COPR kernel is not signed with a key your firmware trusts under
Secure Boot — enrolling its signing key requires `mokutil --import` followed
by an interactive confirmation at a firmware-level "MOK Manager" blue screen
on the next reboot, which cannot be automated from a provisioning script.

`kernel-install`/`grubby` make the newest installed kernel the default boot
entry automatically. Installing an unsigned kernel under Secure Boot would
therefore make the very next boot try (and fail) to load it: shim rejects it
(`bad shim signature`), and GRUB aborts before reaching the initrd stage
(`grub_cmd_initrd: you need to load the kernel first`) instead of falling
back to the still-signed Fedora kernel. This actually happened — a version
of `install.sh` without the check left a Secure-Boot host stuck on an
unbootable default entry after first install.

## The check

```bash
if [[ "$(mokutil --sb-state 2>/dev/null)" == *"enabled"* ]]; then
    # skip kernel-cachyos
```

`mokutil` is a hard dependency of `shim-x64`, which every UEFI Fedora install
carries regardless of whether Secure Boot is actually toggled on, so this is
safe to rely on without adding it to `packages.txt`.

If `kernel-cachyos` is already installed and Secure Boot is enabled (i.e. a
machine hit this bug before the check existed, or Secure Boot was turned on
after a prior install), `install.sh` removes it and resets the default boot
kernel via `grubby --set-default` back to the newest installed Fedora
kernel — re-running the installer is expected to repair that state, not just
avoid it going forward.

## If you actually want the CachyOS kernel under Secure Boot

Not automated here — it needs manual, one-time MOK enrollment:
1. Install `kernel-cachyos` and its signing cert via the COPR repo.
2. `mokutil --import <path-to-copr-signing-cert>`, set a one-time password
   when prompted.
3. Reboot; at the blue "MOK Manager" screen, choose "Enroll MOK", enter the
   password, confirm.
4. Only after that will `bad shim signature` stop appearing for that kernel.

Whether to add this as an opt-in flag to `install.sh` (still requiring the
user to complete step 3 by hand) hasn't been decided — as of now the
installer just stays on the safe, fully-automated path.
