#!/usr/bin/env bash
set -u

# Lazy-launch and toggle the kitty-monitor scratchpad via scratchpad-toggle.sh.
exec "$HOME/.config/i3/scripts/scratchpad-toggle.sh" kitty-monitor
