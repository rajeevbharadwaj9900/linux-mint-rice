#!/usr/bin/env bash
set -u

command -v playerctl >/dev/null 2>&1 || exit 0
command -v xset >/dev/null 2>&1 || exit 0

while true; do
  # check if any media player is actively playing
  if playerctl -a status 2>/dev/null | grep -qx "Playing"; then
    xset s reset 2>/dev/null || true
  fi
  # wait 30 seconds before checking again
  sleep 30
done
