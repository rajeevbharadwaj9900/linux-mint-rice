#!/usr/bin/env bash
# Paired multi-monitor workspaces for i3 (9 slots x monitors = 18 workspaces).
#
# Slot N maps to workspace N on the primary output and workspace N+9 on the
# secondary output (1..9 -> primary, 10..18 -> secondary).
#
# Usage:
#   workspace-pair.sh go   N   # show slot N on both outputs
#   workspace-pair.sh move N   # move focused window to slot N on its output
set -euo pipefail

mode="${1:-go}"
slot="${2:-1}"

if [[ ! "$slot" =~ ^[1-9]$ ]]; then
  echo "usage: $0 {go|move} {1..9}" >&2
  exit 2
fi

command -v i3-msg >/dev/null 2>&1 || exit 0

# Ordered active outputs: primary first, then the rest ordered left-to-right.
mapfile -t outputs < <(i3-msg -t get_outputs 2>/dev/null | python3 -c '
import json, sys
try:
    outs = json.load(sys.stdin)
except Exception:
    sys.exit(0)
act = [o for o in outs if o.get("active")]
if not act:
    sys.exit(0)
prim = [o for o in act if o.get("primary")]
others = sorted(
    [o for o in act if not o.get("primary")],
    key=lambda o: (o.get("rect", {}).get("x", 0), o.get("name", "")),
)
ordered = prim + [o for o in others if o not in prim]
print("\n".join(o["name"] for o in ordered))
')

primary="${outputs[0]:-}"
secondary="${outputs[1]:-}"

focused_output="$(i3-msg -t get_workspaces 2>/dev/null | python3 -c '
import json, sys
try:
    ws = json.load(sys.stdin)
except Exception:
    sys.exit(0)
print(next((w.get("output", "") for w in ws if w.get("focused")), ""))
' 2>/dev/null || true)"

if [[ "$mode" == "move" ]]; then
  out="${focused_output:-$primary}"
  if [[ -n "$secondary" && "$out" == "$secondary" ]]; then
    i3-msg "move container to workspace number $((slot + 9))" >/dev/null
  else
    i3-msg "move container to workspace number $slot" >/dev/null
  fi
  exit 0
fi

# Single monitor: plain workspace switch.
if [[ -z "$primary" || -z "$secondary" ]]; then
  i3-msg "workspace number $slot" >/dev/null
  exit 0
fi

secondary_slot=$((slot + 9))

# i3 focuses the output of the last workspace command, so switch the
# non-focused output first and finish on the output that already had focus.
if [[ "$focused_output" == "$secondary" ]]; then
  i3-msg "workspace number $slot" >/dev/null
  i3-msg "workspace number $secondary_slot" >/dev/null
else
  i3-msg "workspace number $secondary_slot" >/dev/null
  i3-msg "workspace number $slot" >/dev/null
fi
