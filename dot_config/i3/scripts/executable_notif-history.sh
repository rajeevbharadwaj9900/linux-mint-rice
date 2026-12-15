#!/usr/bin/env bash
# Browse dunst's notification history in rofi.
set -euo pipefail

theme=""
state_style="${XDG_CONFIG_HOME:-$HOME/.config}/ui-theme/rofi-launcher"
if [[ -r "$state_style" ]]; then
  cand="$HOME/.config/rofi/launchers/$(tr -d '[:space:]' < "$state_style")"
  [[ -f "$cand" ]] && theme="$cand"
fi
if [[ -z "$theme" && -f "$HOME/.config/rofi/launchers/type-1/style-6.rasi" ]]; then
  theme="$HOME/.config/rofi/launchers/type-1/style-6.rasi"
fi
if [[ -z "$theme" ]]; then
  theme="$(find "$HOME/.config/rofi/launchers" -maxdepth 2 -type f -name 'style-*.rasi' 2>/dev/null | sort -V | head -n1 || true)"
fi
theme_args=()
[[ -n "$theme" ]] && theme_args=(-theme "$theme")
command -v dunstctl >/dev/null 2>&1 || { notify-send -a dunst "Notifications" "dunstctl not available"; exit 0; }
command -v jq >/dev/null 2>&1 || { notify-send -a dunst "Notifications" "Install jq to view history"; exit 0; }

raw="$(dunstctl history 2>/dev/null || true)"
[[ -n "$raw" ]] || { notify-send -a dunst "Notifications" "History is empty"; exit 0; }

list="$(printf '%s' "$raw" | jq -r '
  (.data[0] // [])[] | "\(.appname.data // "?"): \(.summary.data // "") — \(.body.data // "")"
  | gsub("\\s+"; " ") | .[0:140]' 2>/dev/null || true)"

[[ -n "$list" ]] || { notify-send -a dunst "Notifications" "History is empty"; exit 0; }

printf '%s\n' "$list" | rofi -dmenu -i -p "  Notifications" "${theme_args[@]}" \
  -theme-str 'window {width: 740px;} listview {lines: 12;}' >/dev/null || true
