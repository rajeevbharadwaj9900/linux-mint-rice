#!/usr/bin/env bash
# KDE-style synced virtual desktops for i3 (slots 1..9 across ALL monitors).
#
# Active outputs are ordered with primary first, then by (rect.x, rect.y, name).
# Output index idx maps slot N (1..9) to i3 workspace number 100*idx + N and
# name "<num>:<N>":
#   idx = 0 (primary):   1:1 .. 9:9
#   idx = 1 (secondary): 101:1 .. 109:9
#   idx = 2 (tertiary):  201:1 .. 209:9
#
# Usage:
#   workspace-pair.sh go   {1..9}   # switch all active outputs to slot N
#   workspace-pair.sh move {1..9}   # move focused window to slot N on its output
#   workspace-pair.sh prev          # switch all outputs to previous slot (wraps 1->9)
#   workspace-pair.sh next          # switch all outputs to next slot (wraps 9->1)
set -euo pipefail

usage() {
  echo "usage: $0 {go|move} {1..9} | $0 {prev|next}" >&2
  exit 2
}

mode="${1:-}"
slot="${2:-}"

case "$mode" in
  go|move)
    [[ $# -eq 2 && "$slot" =~ ^[1-9]$ ]] || usage
    ;;
  prev|next)
    [[ $# -eq 1 ]] || usage
    ;;
  *)
    usage
    ;;
esac

command -v i3-msg >/dev/null 2>&1 || exit 0

if ! command -v python3 >/dev/null 2>&1; then
  case "$mode" in
    go) exec i3-msg -- "workspace --no-auto-back-and-forth \"${slot}:${slot}\"" >/dev/null ;;
    move) exec i3-msg -- "move container to workspace \"${slot}:${slot}\"" >/dev/null ;;
    prev) exec i3-msg -- "workspace --no-auto-back-and-forth prev_on_output" >/dev/null ;;
    next) exec i3-msg -- "workspace --no-auto-back-and-forth next_on_output" >/dev/null ;;
  esac
fi

exec python3 - "$mode" "$slot" <<'PY'
import json
import subprocess
import sys

mode = sys.argv[1]
slot = int(sys.argv[2]) if sys.argv[2] else 0


def i3_query(msg_type: str):
    try:
        proc = subprocess.run(
            ["i3-msg", "-t", msg_type],
            capture_output=True,
            text=True,
            check=False,
        )
    except OSError:
        return []
    if proc.returncode != 0 or not proc.stdout.strip():
        return []
    try:
        data = json.loads(proc.stdout)
    except (ValueError, TypeError):
        return []
    return data if isinstance(data, list) else []


def i3_quote(value: str) -> str:
    return '"' + value.replace("\\", "\\\\").replace('"', '\\"') + '"'


def output_sort_key(out: dict):
    rect = out.get("rect")
    if not isinstance(rect, dict):
        rect = {}
    x = rect.get("x", 0)
    y = rect.get("y", 0)
    if not isinstance(x, (int, float)):
        x = 0
    if not isinstance(y, (int, float)):
        y = 0
    return (0 if out.get("primary") is True else 1, x, y, out["name"])


def run_cmd(cmd: str) -> int:
    proc = subprocess.run(
        ["i3-msg", "--", cmd],
        stdout=subprocess.DEVNULL,
        check=False,
    )
    return proc.returncode


outs = i3_query("get_outputs")
workspaces = i3_query("get_workspaces")

active_outs = [
    o for o in outs
    if isinstance(o, dict) and o.get("active") is True and isinstance(o.get("name"), str) and o["name"]
]
ordered = sorted(active_outs, key=output_sort_key)
output_idx = {o["name"]: idx for idx, o in enumerate(ordered)}

ws_by_num: dict[int, dict] = {}
focused_output = ""
focused_ws_num: int | None = None
for w in workspaces:
    if not isinstance(w, dict):
        continue
    num = w.get("num")
    if isinstance(num, int) and num > 0:
        if num not in ws_by_num or w.get("focused") is True:
            ws_by_num[num] = w
    if w.get("focused") is True:
        if isinstance(w.get("output"), str) and w["output"]:
            focused_output = w["output"]
        if isinstance(num, int) and num > 0:
            focused_ws_num = num

if not focused_output:
    for o in ordered:
        if o.get("focused") is True:
            focused_output = o["name"]
            break

if focused_ws_num is None and focused_output:
    for w in workspaces:
        if isinstance(w, dict) and w.get("visible") is True and w.get("output") == focused_output:
            num = w.get("num")
            if isinstance(num, int) and num > 0:
                focused_ws_num = num
                break

if focused_ws_num is None:
    for w in workspaces:
        if isinstance(w, dict) and w.get("visible") is True:
            num = w.get("num")
            if isinstance(num, int) and num > 0:
                focused_ws_num = num
                break

if mode in ("prev", "next"):
    rem = (focused_ws_num % 100) if (isinstance(focused_ws_num, int) and focused_ws_num > 0) else 1
    current_slot = rem if 1 <= rem <= 9 else 1
    slot = (current_slot - 2) % 9 + 1 if mode == "prev" else current_slot % 9 + 1
    mode = "go"


def target_ws(idx: int, target_slot: int) -> tuple[int, str]:
    num = 100 * idx + target_slot
    existing = ws_by_num.get(num)
    if existing is not None and isinstance(existing.get("name"), str) and existing["name"]:
        return num, existing["name"]
    return num, f"{num}:{target_slot}"


if mode == "move":
    out = focused_output if focused_output in output_idx else (ordered[0]["name"] if ordered else "")
    idx = output_idx.get(out, 0)
    _, name = target_ws(idx, slot)
    sys.exit(run_cmd(f"move container to workspace {i3_quote(name)}"))

# Fallback when output metadata is unavailable.
if not ordered:
    _, name = target_ws(0, slot)
    sys.exit(run_cmd(f"workspace --no-auto-back-and-forth {i3_quote(name)}"))

# Single monitor: switch directly without redundant focus output.
if len(ordered) == 1:
    _, name = target_ws(0, slot)
    sys.exit(run_cmd(f"workspace --no-auto-back-and-forth {i3_quote(name)}"))


def switch_out_cmds(idx: int, target_out: str, target_slot: int) -> list[str]:
    num, name = target_ws(idx, target_slot)
    qout = i3_quote(target_out)
    qname = i3_quote(name)
    existing = ws_by_num.get(num)
    if existing is not None:
        if existing.get("output") == target_out:
            return [
                f"focus output {qout}",
                f"workspace --no-auto-back-and-forth {qname}",
            ]
        return [
            f"workspace --no-auto-back-and-forth {qname}",
            f"move workspace to output {qout}",
        ]
    return [
        f"focus output {qout}",
        f"workspace --no-auto-back-and-forth {qname}",
        f"move workspace to output {qout}",
    ]


# i3 focuses the output of the last command, so switch every non-focused output
# first and finish on the originally focused output to preserve focus.
final_out = focused_output if focused_output in output_idx else ordered[0]["name"]
cmds: list[str] = []
for idx, out in enumerate(ordered):
    out_name = out["name"]
    if out_name != final_out:
        cmds.extend(switch_out_cmds(idx, out_name, slot))
cmds.extend(switch_out_cmds(output_idx[final_out], final_out, slot))

sys.exit(run_cmd("; ".join(cmds)))
PY
