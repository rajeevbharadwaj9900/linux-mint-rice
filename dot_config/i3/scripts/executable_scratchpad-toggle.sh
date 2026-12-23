#!/usr/bin/env bash
set -u

# Lazy-launch and toggle an i3 scratchpad window by class name.
# On first press: spawns the backing kitty app, waits briefly for i3's
# for_window ... move scratchpad rule to settle, then shows it immediately.
cls="${1:-}"
[[ -n "$cls" ]] || exit 1

command -v i3-msg >/dev/null 2>&1 || exit 0

tree_has_class() {
  i3-msg -t get_tree 2>/dev/null | grep -q "\"class\":\"${cls}\""
}

tree_scratchpad_ready() {
  if command -v python3 >/dev/null 2>&1; then
    i3-msg -t get_tree 2>/dev/null | python3 -c '
import json, sys
target = sys.argv[1]
def walk(n):
    wp = n.get("window_properties") or {}
    if wp.get("class") == target:
        return n.get("scratchpad_state") not in (None, "none")
    for key in ("nodes", "floating_nodes"):
        for c in n.get(key) or ():
            r = walk(c)
            if r is not None:
                return r
    return None
try:
    tree = json.load(sys.stdin)
except Exception:
    sys.exit(1)
sys.exit(0 if walk(tree) else 1)
' "$cls"
  else
    tree_has_class
  fi
}

show_scratchpad() {
  i3-msg "[class=\"^${cls}$\"] scratchpad show" >/dev/null 2>&1
}

if tree_has_class; then
  show_scratchpad
  exit $?
fi

command -v kitty >/dev/null 2>&1 || exit 0

spawn() {
  case "$cls" in
    1-scrtch)
      kitty --class '1-scrtch' >/dev/null 2>&1 &
      ;;
    2-scrtch)
      kitty --class '2-scrtch' >/dev/null 2>&1 &
      ;;
    kitty-monitor)
      if command -v btop >/dev/null 2>&1; then
        kitty --class 'kitty-monitor' --override window_margin_width=0 -e btop >/dev/null 2>&1 &
      elif command -v htop >/dev/null 2>&1; then
        kitty --class 'kitty-monitor' -e htop >/dev/null 2>&1 &
      else
        kitty --class 'kitty-monitor' -e top >/dev/null 2>&1 &
      fi
      ;;
    yazi-scrtch)
      command -v yazi >/dev/null 2>&1 || return 1
      if command -v zsh >/dev/null 2>&1; then
        env LAUNCH_YAZI=1 kitty --class 'yazi-scrtch' >/dev/null 2>&1 &
      else
        kitty --class 'yazi-scrtch' yazi >/dev/null 2>&1 &
      fi
      ;;
    wiremix-scrtch)
      if command -v wiremix >/dev/null 2>&1; then
        kitty --class 'wiremix-scrtch' wiremix >/dev/null 2>&1 &
      elif command -v pulsemixer >/dev/null 2>&1; then
        kitty --class 'wiremix-scrtch' pulsemixer >/dev/null 2>&1 &
      elif command -v alsamixer >/dev/null 2>&1; then
        kitty --class 'wiremix-scrtch' alsamixer >/dev/null 2>&1 &
      else
        return 1
      fi
      ;;
    cliamp-scrtch)
      command -v cliamp >/dev/null 2>&1 || return 1
      kitty --class 'cliamp-scrtch' cliamp >/dev/null 2>&1 &
      ;;
    upgrade)
      [[ -x "$HOME/.local/bin/run-topgrade" ]] || return 1
      env FROM_ROFI=1 kitty --class 'upgrade' --hold "$HOME/.local/bin/run-topgrade" >/dev/null 2>&1 &
      ;;
    bluetui-scrtch)
      command -v bluetui >/dev/null 2>&1 || return 1
      command -v bluetoothctl >/dev/null 2>&1 || return 1
      "$HOME/.config/i3/scripts/bluetui-start.sh" >/dev/null 2>&1 &
      ;;
    *)
      return 1
      ;;
  esac
}

if ! pgrep -u "$UID" -f "kitty --class ${cls}( |\$)" >/dev/null 2>&1; then
  spawn || exit 0
fi

# Wait for i3 to map the window and run `for_window ... move scratchpad`, then show it once.
tries=0
while (( tries < 40 )); do
  if tree_scratchpad_ready; then
    show_scratchpad
    exit 0
  fi
  sleep 0.05
  tries=$((tries + 1))
done
