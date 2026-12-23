#!/usr/bin/env bash
set -u

command -v xrandr >/dev/null 2>&1 || exit 0

HOST_NAME="$(hostname 2>/dev/null || true)"
XRANDR_OUT="$(xrandr --query)"
CONNECTED="$(awk '/ connected/{print $1}' <<< "$XRANDR_OUT")"

if [[ "$HOST_NAME" == "brozi-desktop" ]] && \
   grep -qx "HDMI-0" <<< "$CONNECTED" && \
   grep -qx "HDMI-1" <<< "$CONNECTED" && \
   grep -qx "DP-2" <<< "$CONNECTED"; then
  xrandr \
    --output HDMI-0 --mode 2560x1440 --rate 144.00 --pos 5120x0 --rotate normal \
    --output DP-0 --off --output DP-1 --off \
    --output HDMI-1 --mode 2560x1440 --rate 144.00 --pos 0x0 --rotate normal \
    --output DP-2 --primary --mode 2560x1440 --rate 144.00 --pos 2560x0 --rotate normal \
    --output DP-3 --off
elif [[ "$HOST_NAME" == "gozen" ]]; then
  # Preserve live refresh rates & positions configured by display manager / local.conf
  exit 0
else
  # Generic Debian/Mint setup: only run xrandr --auto when a connected output lacks active geometry
  INACTIVE="$(awk '/ connected/ && $0 !~ /[0-9]+x[0-9]+\+-?[0-9]+\+-?[0-9]+/{print $1}' <<< "$XRANDR_OUT")"
  if [[ -n "$INACTIVE" ]]; then
    xrandr --auto
  fi
fi
