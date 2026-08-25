#!/usr/bin/env python3
"""Cycle the focused monitor's workspaces, wrapping last -> first / first -> last.

niri's own focus-workspace-down/up stop at the ends of the focused monitor's
workspace list instead of wrapping, and niri has no built-in wrap variant for
workspaces (unlike focus-column-right-or-first/left-or-last for columns).
Each monitor keeps its own independent cycle, matching niri's per-monitor
workspace model.
"""
import json
import subprocess
import sys


def niri_msg(*args):
    return subprocess.run(
        ["niri", "msg", "--json", *args], capture_output=True, check=True, text=True
    ).stdout


def main():
    direction = sys.argv[1] if len(sys.argv) > 1 else "down"
    if direction not in ("up", "down"):
        sys.exit(f"usage: {sys.argv[0]} up|down")

    workspaces = json.loads(niri_msg("workspaces"))
    focused = next(w for w in workspaces if w["is_focused"])
    on_output = sorted(
        (w for w in workspaces if w["output"] == focused["output"]),
        key=lambda w: w["idx"],
    )
    current = next(i for i, w in enumerate(on_output) if w["id"] == focused["id"])
    step = 1 if direction == "down" else -1
    target = on_output[(current + step) % len(on_output)]

    # focus-workspace's reference is an index on the currently focused
    # monitor, not the stable workspace id — safe here since this only ever
    # cycles within the monitor that is already focused.
    subprocess.run(
        ["niri", "msg", "action", "focus-workspace", str(target["idx"])], check=True
    )


if __name__ == "__main__":
    main()
