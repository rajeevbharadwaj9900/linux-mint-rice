#!/usr/bin/env bash
# Audio output switcher: scans all available PulseAudio/PipeWire sinks & ports
# and lets you switch directly between outputs (e.g. Headphones/IEMs, Line Out, HDMI).
set -euo pipefail

command -v pactl >/dev/null 2>&1 || exit 1
command -v rofi >/dev/null 2>&1 || exit 1
command -v python3 >/dev/null 2>&1 || exit 1

THEME="$HOME/.config/rofi/launchers/type-1/style-6.rasi"
if [[ ! -f "$THEME" ]]; then
  THEME=""
fi

python3 - "$THEME" <<'PY'
import json
import shutil
import subprocess
import sys

theme = sys.argv[1]


def run_out(cmd):
    proc = subprocess.run(cmd, capture_output=True, text=True, check=False)
    return proc.stdout if proc.returncode == 0 else ""


default_sink = run_out(["pactl", "get-default-sink"]).strip()
raw_sinks = run_out(["pactl", "-f", "json", "list", "sinks"])
if not raw_sinks.strip():
    sys.exit(0)

try:
    sinks = json.loads(raw_sinks)
except (ValueError, TypeError):
    sys.exit(1)


def port_icon(port_name: str, port_desc: str, sink_desc: str) -> str:
    text = f"{port_name} {port_desc} {sink_desc}".lower()
    if any(k in text for k in ("headphone", "headset", "iem", "earbud")):
        return "󰋋"
    if any(k in text for k in ("hdmi", "displayport")):
        return "󰍹"
    if any(k in text for k in ("bluetooth", "bluez")):
        return "󰂯"
    if any(k in text for k in ("line", "speaker")):
        return "󰓃"
    return "󰕾"


def alsa_route_port(card: str, target_port: str) -> None:
    """Fix ALC897/HDA Auto-Mute keeping Line Out (Front) silent when Headphones are plugged in."""
    if not card or not shutil.which("amixer"):
        return
    p = target_port.lower()
    if "lineout" in p or "speaker" in p:
        # Disable hardware Auto-Mute so plugged-in headphones don't silence Line Out
        subprocess.run(["amixer", "-c", card, "sset", "Auto-Mute Mode", "Disabled"],
                       stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, check=False)
        subprocess.run(["amixer", "-c", card, "sset", "Headphone", "mute"],
                       stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, check=False)
        subprocess.run(["amixer", "-c", card, "sset", "Front", "100%", "unmute"],
                       stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, check=False)
        subprocess.run(["amixer", "-c", card, "sset", "Speaker", "100%", "unmute"],
                       stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, check=False)
    elif "headphone" in p:
        subprocess.run(["amixer", "-c", card, "sset", "Auto-Mute Mode", "Disabled"],
                       stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, check=False)
        subprocess.run(["amixer", "-c", card, "sset", "Front", "mute"],
                       stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, check=False)
        subprocess.run(["amixer", "-c", card, "sset", "Speaker", "mute"],
                       stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, check=False)
        subprocess.run(["amixer", "-c", card, "sset", "Headphone", "100%", "unmute"],
                       stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, check=False)


entries = []
active_idx = None

for sink in sinks:
    sink_name = sink.get("name") or ""
    if not sink_name:
        continue
    sink_desc = (sink.get("description") or sink_name).strip()
    active_port = sink.get("active_port") or ""
    props = sink.get("properties") or {}
    alsa_card = str(props.get("alsa.card") or "")
    ports = [
        p for p in (sink.get("ports") or [])
        if p.get("availability") != "not available"
    ]

    if len(ports) > 1:
        for port in ports:
            p_name = port.get("name") or ""
            p_desc = (port.get("description") or p_name).strip()
            icon = port_icon(p_name, p_desc, sink_desc)
            label = f"{icon}  {p_desc}  —  {sink_desc}"
            is_active = (sink_name == default_sink and p_name == active_port)
            if is_active:
                active_idx = len(entries)
            entries.append((label, sink_name, p_name, alsa_card))
    else:
        p_name = ports[0].get("name", "") if ports else active_port
        p_desc = (ports[0].get("description") or "") if ports else ""
        icon = port_icon(p_name, p_desc, sink_desc)
        label = f"{icon}  {sink_desc}"
        is_active = (sink_name == default_sink)
        if is_active:
            active_idx = len(entries)
        entries.append((label, sink_name, p_name, alsa_card))

if not entries:
    sys.exit(0)

lines = min(len(entries), 8)
rofi_cmd = [
    "rofi", "-dmenu", "-i", "-format", "i",
    "-p", "Audio Output",
    "-theme-str", "window {width: 560px;}",
    "-theme-str", f"listview {{columns: 1; lines: {lines};}}",
    "-theme-str", "mainbox {children: [inputbar, listview];}",
]
if active_idx is not None:
    rofi_cmd.extend(["-a", str(active_idx)])
if theme:
    rofi_cmd.extend(["-theme", theme])

menu_text = "\n".join(e[0] for e in entries)
proc = subprocess.run(
    rofi_cmd,
    input=menu_text,
    capture_output=True,
    text=True,
    check=False,
)
if proc.returncode != 0 or not proc.stdout.strip():
    sys.exit(0)

try:
    idx = int(proc.stdout.strip())
except ValueError:
    sys.exit(0)

if not (0 <= idx < len(entries)):
    sys.exit(0)

_, target_sink, target_port, target_card = entries[idx]

subprocess.run(["pactl", "set-default-sink", target_sink], check=False)
if target_port:
    subprocess.run(["pactl", "set-sink-port", target_sink, target_port], check=False)
    alsa_route_port(target_card, target_port)

# Make sure the chosen sink is unmuted and playing streams move to it immediately
subprocess.run(["pactl", "set-sink-mute", target_sink, "0"], check=False)
inputs_out = run_out(["pactl", "list", "short", "sink-inputs"])
for line in inputs_out.splitlines():
    parts = line.split()
    if parts and parts[0].isdigit():
        subprocess.run(["pactl", "move-sink-input", parts[0], target_sink], check=False)
PY
