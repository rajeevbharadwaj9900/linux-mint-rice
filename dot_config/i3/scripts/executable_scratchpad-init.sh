#!/usr/bin/env bash
set -u

# Scratchpads are now spawned lazily on keybind press via scratchpad-toggle.sh
# (and open-monitor.sh for kitty-monitor) to avoid wasting ~460 MB RAM and
# idle btop/nvtop CPU polling at login.
exit 0
