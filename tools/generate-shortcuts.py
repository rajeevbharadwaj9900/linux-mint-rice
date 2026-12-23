#!/usr/bin/env python3
"""Generate SHORTCUTS.md from the tracked dotfiles.

Every row is read from a config that is committed in this repository, so the
document cannot drift from the rice. Run from anywhere:

    python3 tools/generate-shortcuts.py

The output is deterministic: re-running it on an unchanged tree is a no-op.
"""

from __future__ import annotations

import re
import tomllib
import xml.etree.ElementTree as ET
from collections import OrderedDict
from pathlib import Path

REPO = Path(__file__).resolve().parents[1]
I3_DIR = REPO / "dot_config" / "i3"


def cell(text: str) -> str:
    """Escape a Markdown table cell."""
    return text.replace("|", "\\|").strip()


def kbd(text: str) -> str:
    return f"`{text}`"


# --------------------------------------------------------------------------
# i3
# --------------------------------------------------------------------------

MEDIA_KEYS = {
    "XF86AudioRaiseVolume": "XF86 Volume Up",
    "XF86AudioLowerVolume": "XF86 Volume Down",
    "XF86AudioMute": "XF86 Mute",
    "XF86AudioMicMute": "XF86 Mic Mute",
    "XF86MonBrightnessUp": "XF86 Brightness Up",
    "XF86MonBrightnessDown": "XF86 Brightness Down",
    "XF86AudioPlay": "XF86 Play/Pause",
    "XF86AudioNext": "XF86 Next Track",
    "XF86AudioPrev": "XF86 Previous Track",
    "Print": "Print Screen",
}

SCRIPT_LABELS = {
    "~/.config/rofi/scripts/launcher-t1-run": "Rofi: application launcher",
    "~/.config/rofi/scripts/launcher-t1-browser": "Rofi: browser launcher",
    "~/.config/rofi/scripts/launcher-t1-calc": "Rofi: calculator",
    "~/.config/rofi/scripts/powermenu_t1": "Rofi: power menu",
    "~/.config/rofi/scripts/screenshot": "Rofi: screenshot menu",
    "~/.config/rofi/scripts/volume": "Rofi: volume mixer",
    "~/.config/rofi/scripts/clipboard": "Rofi: clipboard history",
    "~/.config/i3/scripts/volume.sh": "Volume control",
    "~/.config/i3/scripts/wallpaper-pick.sh": "Wallpaper picker",
    "~/.config/i3/scripts/notif-history.sh": "Notification history",
    "~/.config/i3/scripts/toggle-gaps.sh": "Toggle gaps",
    "~/.config/i3/scripts/maximize.sh": "Maximize (below top bar)",
    "~/.config/i3/scripts/cheatsheet.sh": "Live keybind cheatsheet",
    "~/.config/i3/scripts/browser.sh": "Launch browser",
    "~/.config/scripts/ui/ui-menu.sh": "UI Studio menu",
    "~/.config/scripts/ui/network-menu.sh": "Network menu",
    "~/.config/scripts/ui/doctor.sh": "Rice doctor",
}

EXACT_ACTIONS = {
    "kill": "Close focused window",
    "split h": "Split horizontally",
    "split v": "Split vertically",
    "fullscreen toggle": "Toggle fullscreen",
    "floating toggle": "Toggle floating",
    "focus parent": "Focus parent container",
    "focus mode_toggle": "Toggle focus tiling/floating",
    "layout toggle split": "Toggle split layout",
    "reload": "Reload i3 config",
    "restart": "Restart i3",
    'mode "resize"': "Enter resize mode",
    "polybar-msg cmd toggle": "Toggle polybar",
    "brightnessctl set +5%": "Brightness +5%",
    "brightnessctl set 5%-": "Brightness -5%",
    "playerctl play-pause": "Play / pause",
    "playerctl next": "Next track",
    "playerctl previous": "Previous track",
    "scratchpad show": "Show scratchpad",
    "focus left": "Focus left",
    "focus down": "Focus down",
    "focus up": "Focus up",
    "focus right": "Focus right",
    "move left": "Move window left",
    "move down": "Move window down",
    "move up": "Move window up",
    "move right": "Move window right",
    "resize shrink width 10 px or 10 ppt": "Shrink width",
    "resize grow height 10 px or 10 ppt": "Grow height",
    "resize shrink height 10 px or 10 ppt": "Shrink height",
    "resize grow width 10 px or 10 ppt": "Grow width",
    'mode "default"': "Return to default mode",
    "env LAUNCH_YAZI=1 kitty": "Open the Yazi file manager",
}

SHELL_PATTERNS = (
    (r"command -v kitty .*x-terminal-emulator", "Open terminal (kitty, or x-terminal-emulator)"),
    (r"command -v xfce4-popup-clipman", "Clipboard history"),
    (r"i3-autolayout stackmode", "Stacked layout (i3-autolayout)"),
    (r"i3-autolayout tabmode", "Tabbed layout (i3-autolayout)"),
    (r"pactl set-source-mute", "Toggle microphone mute"),
)


def i3_variables(text: str) -> dict[str, str]:
    variables: dict[str, str] = {}
    for match in re.finditer(r"^\s*set\s+(\$\w+)\s+(.*)$", text, re.MULTILINE):
        value = match.group(2).strip()
        if len(value) >= 2 and value[0] == value[-1] == '"':
            value = value[1:-1]
        variables[match.group(1)] = value
    return variables


def i3_flatten(path: Path) -> list[str]:
    """Return the config with every `include` expanded in place."""
    lines: list[str] = []
    for line in path.read_text(encoding="utf-8").splitlines():
        match = re.match(r"\s*include\s+(\S+)", line)
        if not match:
            lines.append(line)
            continue
        target = match.group(1)
        if target.startswith("~/.config/i3/"):
            target = target[len("~/.config/i3/") :]
        candidate = I3_DIR / target
        if not candidate.exists():
            candidate = I3_DIR / f"create_{target}"
        if candidate.exists():
            lines.extend(i3_flatten(candidate))
    return lines


def i3_keys(keys: str, variables: dict[str, str]) -> str:
    if keys in MEDIA_KEYS:
        return MEDIA_KEYS[keys]
    for variable in sorted(variables, key=len, reverse=True):
        if variable.startswith("$ws"):
            keys = keys.replace(variable, variables[variable])
    keys = keys.replace("$mod", variables.get("$mod", "Mod4"))
    keys = keys.replace("$alt", variables.get("$alt", "Mod1"))
    keys = keys.replace("$numlock", "Mod2")
    keys = keys.replace("Mod4", "Super").replace("Mod1", "Alt").replace("Mod2", "NumLock")
    keys = keys.replace("Control", "Ctrl")
    keys = keys.replace("+minus", "+-").replace("+equal", "+=")
    return keys


def i3_action(action: str, variables: dict[str, str]) -> str:
    action = re.sub(r"^exec(?: --no-startup-id)?\s+", "", action).strip()

    criteria = ""
    match = re.match(r"^\[([^\]]+)\]\s*(.*)$", action)
    if match:
        criteria, action = match.group(1), match.group(2)
        name = re.search(r'class="\^?([^$^"]+)', criteria)
        criteria = name.group(1) if name else criteria

    for variable in sorted(variables, key=len, reverse=True):
        if variable.startswith("$ws"):
            action = action.replace(variable, variables[variable])
        elif re.fullmatch(r"\$monitor\d", variable):
            action = action.replace(variable, f"monitor {variable[-1]}")
        elif variable == "$scrtch_display":
            action = action.replace(variable, "scratchpad show")

    if action in EXACT_ACTIONS:
        action = EXACT_ACTIONS[action]
    elif action.startswith("kitty --hold -e "):
        action = "Rice doctor (kitty)" if "doctor.sh" in action else "Program in kitty"
    elif action.startswith("sh -c "):
        for pattern, label in SHELL_PATTERNS:
            if re.search(pattern, action):
                action = label
                break
    else:
        match = re.match(r"^workspace (.+)$", action)
        if match:
            action = f"Switch to workspace {match.group(1)}"
        match = re.match(r"^move container to workspace (.+)$", action)
        if match:
            action = f"Move window to workspace {match.group(1)}"
        match = re.match(r"^move workspace to output (monitor \d)$", action)
        if match:
            action = f"Move workspace to {match.group(1)}"
        match = re.match(
            r"^~/.config/i3/scripts/workspace-pair\.sh (go|move) (\d+)$", action
        )
        if match:
            if match.group(1) == "go":
                action = f"Switch all monitors to workspace {match.group(2)}"
            else:
                action = f"Move window to workspace {match.group(2)} (current monitor)"
        match = re.match(
            r"^~/.config/i3/scripts/workspace-pair\.sh (prev|next)$", action
        )
        if match:
            direction = "previous" if match.group(1) == "prev" else "next"
            action = f"Switch all monitors to {direction} workspace (1–9)"
        match = re.match(
            r"^~/.config/i3/scripts/scratchpad-toggle\.sh (\S+)$", action
        )
        if match:
            action = f"Show scratchpad [{match.group(1)}]"
        if action == "~/.config/i3/scripts/open-monitor.sh":
            action = "Show scratchpad [kitty-monitor]"

    if action not in EXACT_ACTIONS.values() and not action.startswith(
        ("Switch to workspace", "Switch all monitors to", "Move window to workspace", "Move workspace to",
         "Show scratchpad", "Open terminal", "Clipboard history", "Stacked layout", "Tabbed layout",
         "Toggle microphone", "doctor.sh", "kitty")
    ):
        parts = action.split(" ", 1)
        label = SCRIPT_LABELS.get(parts[0])
        if label:
            action = label + (f" ({parts[1]})" if len(parts) > 1 else "")

    if criteria:
        action = f"{action} [{criteria}]"
    return action


def parse_i3() -> list[tuple[str, list[tuple[str, str]]]]:
    lines = i3_flatten(I3_DIR / "config.tmpl")
    variables = i3_variables("\n".join(lines))

    groups: "OrderedDict[str, list[tuple[str, str]]]" = OrderedDict()
    group = "General"
    mode: str | None = None
    comments: list[str] = []

    for raw in lines:
        line = raw.strip()
        if not line:
            comments = []
            continue
        if line.startswith("{{"):
            continue
        if line.startswith("#"):
            text = line.strip("#-= ").strip()
            if text:
                comments.append(text)
                group = " — ".join(comments)
            continue
        match = re.match(r'mode\s+"([^"]+)"\s*\{', line)
        if match:
            mode = match.group(1)
            continue
        if line == "}" and mode:
            mode = None
            continue
        match = re.match(r"bindsym\s+(?:--(?:release|whole-window)\s+)*(\S+)\s+(.+)$", line)
        if not match:
            continue
        keys = i3_keys(match.group(1), variables)
        action = i3_action(match.group(2), variables)
        heading = f"Mode: {mode}" if mode else group
        groups.setdefault(heading, []).append((keys, action))

    return list(groups.items())


# --------------------------------------------------------------------------
# kitty
# --------------------------------------------------------------------------

KITTY_ACTIONS = {
    "change_font_size all +2.0": "Increase font size",
    "change_font_size all -2.0": "Decrease font size",
    "change_font_size all 0": "Reset font size",
    "open_url_with_hints": "Open URL with hints",
    "next_tab": "Next tab",
    "previous_tab": "Previous tab",
    "new_tab": "New tab",
    "close_tab": "Close tab",
    "new_tab_with_cwd": "New tab in current directory",
    "new_window_with_cwd": "New window in current directory",
    "move_tab_backward": "Move tab left",
    "move_tab_forward": "Move tab right",
    "neighboring_window down": "Focus window below",
    "neighboring_window up": "Focus window above",
    "neighboring_window left": "Focus window left",
    "neighboring_window right": "Focus window right",
}


def kitty_keys(key: str) -> str:
    names = {
        "ctrl": "Ctrl",
        "shift": "Shift",
        "alt": "Alt",
        "super": "Super",
        "page_up": "PageUp",
        "page_down": "PageDown",
        "home": "Home",
        "end": "End",
        "delete": "Delete",
        "escape": "Escape",
        "backspace": "Backspace",
        "insert": "Insert",
        "tab": "Tab",
        "enter": "Enter",
        "space": "Space",
    }
    return "+".join(names.get(part, part) for part in key.split("+"))


def kitty_action(action: str) -> str:
    if action in KITTY_ACTIONS:
        return KITTY_ACTIONS[action]
    match = re.match(r"goto_tab (\d+)$", action)
    if match:
        return f"Go to tab {match.group(1)}"
    if action.startswith("launch "):
        if "vsplit" in action:
            return "Split vertically (new shell)"
        if "hsplit" in action:
            return "Split horizontally (new shell)"
        return "Launch program"
    text = action.replace("_", " ").strip()
    return text[:1].upper() + text[1:] if text else text


def parse_kitty() -> list[tuple[str, list[tuple[str, str]]]]:
    groups: "OrderedDict[str, list[tuple[str, str]]]" = OrderedDict()
    group = "Key bindings"
    for raw in (REPO / "dot_config" / "kitty" / "kitty.conf").read_text(
        encoding="utf-8"
    ).splitlines():
        line = raw.strip()
        if not line:
            continue
        if line.startswith("#"):
            title = line.lstrip("# ").strip()
            if title and title.isupper() and len(title) > 4:
                pretty = title.title()
                pretty = (
                    pretty.replace("Nvim", "Neovim")
                    .replace("Url", "URL")
                    .replace("/Os", "/OS")
                    .replace("Os ", "OS ")
                )
                group = pretty
            continue
        match = re.match(r"map\s+(.+)$", line)
        if not match:
            continue
        tokens = match.group(1).split()
        condition = None
        while tokens and tokens[0].startswith("--"):
            flag = tokens.pop(0)
            if flag == "--when-focus-on" and tokens:
                condition = tokens.pop(0)
        if not tokens:
            continue
        key = tokens[0]
        if len(tokens) == 1:
            action = "Pass key through to the running program (kitty binding removed)"
        else:
            action = kitty_action(" ".join(tokens[1:]))
        if condition:
            action = f"{action} — only when {condition}"
        groups.setdefault(group, []).append((kitty_keys(key), action))
    return list(groups.items())


# --------------------------------------------------------------------------
# tmux
# --------------------------------------------------------------------------


def tmux_keys(key: str) -> str:
    names = {"C": "Ctrl", "M": "Alt", "S": "Shift"}
    parts = key.split("-")
    if len(parts) == 2 and parts[0] in names:
        return f"{names[parts[0]]}+{parts[1]}"
    return key


def tmux_action(action: str) -> str:
    match = re.match(r"if -F \"#\{@pane-is-vim\}\" 'send-keys (\S+)'\s+'select-pane -([LRUD])'$", action)
    if match:
        direction = {"L": "left", "R": "right", "U": "up", "D": "down"}[match.group(2)]
        return f"Focus pane {direction} (passes {match.group(1)} to Vim when Vim is focused)"
    match = re.match(
        r"if -F \"#\{@pane-is-vim\}\" 'send-keys (\S+)'\s+'resize-pane -([LRUD]) \d+'$",
        action,
    )
    if match:
        direction = {"L": "left", "R": "right", "U": "up", "D": "down"}[match.group(2)]
        return f"Resize pane {direction} (passes {match.group(1)} to Vim when Vim is focused)"
    match = re.match(r"select-pane -([LRUD])$", action)
    if match:
        return {"L": "Focus pane left", "R": "Focus pane right",
                "U": "Focus pane up", "D": "Focus pane down"}[match.group(1)]
    match = re.match(r"resize-pane -([LRUD]) (\d+)$", action)
    if match:
        return {"L": "Resize pane left", "R": "Resize pane right",
                "U": "Resize pane up", "D": "Resize pane down"}[match.group(1)]
    if action.startswith("source-file"):
        return "Reload tmux config"
    if action == "send-prefix":
        return "Send prefix to nested tmux"
    return action


def parse_tmux() -> list[tuple[str, str]]:
    text = (REPO / "dot_config" / "tmux" / "tmux.conf").read_text(encoding="utf-8")
    prefix_match = re.search(r"set-option -g prefix (\S+)", text)
    prefix = prefix_match.group(1) if prefix_match else "C-b"

    rows: list[tuple[str, str]] = []
    for raw in text.splitlines():
        line = raw.strip()
        match = re.match(r"bind(?:-key)?\s+(-n\s+)?(\S+)\s+(.+)$", line)
        if not match:
            continue
        no_prefix, key, action = bool(match.group(1)), match.group(2), match.group(3)
        shown = tmux_keys(key) if no_prefix else f"Prefix ({tmux_keys(prefix)}) + {tmux_keys(key)}"
        rows.append((shown, tmux_action(action)))
    return rows


# --------------------------------------------------------------------------
# yazi
# --------------------------------------------------------------------------


def parse_yazi() -> list[tuple[str, list[tuple[str, str]]]]:
    data = tomllib.loads(
        (REPO / "dot_config" / "yazi" / "keymap.toml").read_text(encoding="utf-8")
    )
    sections = {
        "mgr": "File manager",
        "tasks": "Task manager",
        "input": "Input",
        "select": "Selection",
        "confirm": "Confirmation",
        "completion": "Completion",
        "help": "Help",
    }
    groups: list[tuple[str, list[tuple[str, str]]]] = []
    for name, table in data.items():
        entries = table.get("prepend_keymap", []) + table.get("keymap", [])
        rows = []
        for entry in entries:
            on = entry.get("on", "")
            keys = " ".join(on) if isinstance(on, list) else on
            rows.append((keys, entry.get("desc") or entry.get("run", "")))
        if rows:
            groups.append((sections.get(name, name), rows))
    return groups


# --------------------------------------------------------------------------
# Neovim
# --------------------------------------------------------------------------


def parse_nvim() -> list[tuple[str, str]]:
    text = (REPO / "dot_config" / "nvim" / "lua" / "config" / "keymaps.lua").read_text(
        encoding="utf-8"
    )
    rows = []
    for match in re.finditer(
        r'vim\.keymap\.set\(\s*"([^"]+)"\s*,\s*"([^"]+)"\s*,.*?desc\s*=\s*"([^"]+)"',
        text,
        re.S,
    ):
        rows.append((match.group(2), match.group(3)))
    return rows


# --------------------------------------------------------------------------
# rofi
# --------------------------------------------------------------------------

ROFI_ACTIONS = {
    "kb-cancel": "Close / cancel",
    "kb-accept-entry": "Accept selection",
    "kb-row-up": "Previous item",
    "kb-row-down": "Next item",
    "kb-row-left": "Page left",
    "kb-row-right": "Page right",
    "kb-remove-char-back": "Delete character backwards",
    "kb-remove-to-eol": "Delete to end of line",
    "kb-mode-complete": "Complete mode",
}


def parse_rofi() -> list[tuple[str, str]]:
    text = (REPO / "dot_config" / "rofi" / "config.rasi").read_text(encoding="utf-8")
    rows = []
    for match in re.finditer(r'^\s*(kb-[a-z-]+):\s*"([^"]*)"', text, re.MULTILINE):
        name, keys = match.group(1), match.group(2)
        if not keys:
            continue
        keys = ", ".join(
            part.replace("Super_L", "Super").replace("Control", "Ctrl")
            for part in keys.split(",")
        )
        rows.append((keys, ROFI_ACTIONS.get(name, name)))
    return rows


# --------------------------------------------------------------------------
# XFCE fallback session
# --------------------------------------------------------------------------


def xfce_keys(raw: str) -> str:
    for source, target in (
        ("<Primary>", "Ctrl+"),
        ("<Control>", "Ctrl+"),
        ("<Shift>", "Shift+"),
        ("<Alt>", "Alt+"),
        ("<Super>", "Super+"),
    ):
        raw = raw.replace(source, target)
    return raw


def xfce_action(raw: str) -> str:
    text = raw[:-4] if raw.endswith("_key") else raw
    text = text.replace("_", " ")
    replacements = (
        (r"^workspace (\d+)$", r"Workspace \1"),
        (r"^move window workspace (\d+)$", r"Move window to workspace \1"),
        (r"^move window (left|right|up|down)$", r"Move window \1"),
        (r"^move window (next|prev) workspace$", r"Move window to \1 workspace"),
        (r"^tile (left|right|up|down)( left| right)?$", r"Tile \1\2"),
        (r"^switch window$", "Switch window"),
        (r"^cycle windows$", "Cycle windows"),
        (r"^cycle reverse windows$", "Cycle windows (reverse)"),
    )
    for pattern, replacement in replacements:
        text = re.sub(pattern, replacement, text)
    return text[:1].upper() + text[1:]


def parse_xfce() -> tuple[list[tuple[str, str]], list[tuple[str, str]]]:
    path = (
        REPO
        / "dot_config"
        / "xfce4"
        / "xfconf"
        / "xfce-perchannel-xml"
        / "create_xfce4-keyboard-shortcuts.xml"
    )
    root = ET.parse(path).getroot()

    def custom(channel: str) -> list[tuple[str, str]]:
        rows = []
        parent = root.find(f"property[@name='{channel}']/property[@name='custom']")
        if parent is None:
            return rows
        for prop in parent.findall("property"):
            if prop.get("name") == "override" or prop.get("type") == "bool":
                continue
            value = prop.get("value")
            if value:
                rows.append((xfce_keys(prop.get("name", "")), value))
        return rows

    commands = [(keys, value) for keys, value in custom("commands")]
    wm = [(keys, xfce_action(value)) for keys, value in custom("xfwm4")]
    wm = list(dict.fromkeys(wm))
    return commands, wm


# --------------------------------------------------------------------------
# polybar mouse bindings
# --------------------------------------------------------------------------


def parse_polybar() -> list[tuple[str, str, str]]:
    files = [
        REPO / "dot_config" / "polybar" / "forest" / "modules.ini.tmpl",
        REPO / "dot_config" / "polybar" / "forest" / "user_modules.ini",
        REPO / "dot_config" / "polybar" / "forest" / "modules-bars.ini",
    ]
    rows: list[tuple[str, str, str]] = []
    seen = set()
    for path in files:
        module = ""
        for raw in path.read_text(encoding="utf-8").splitlines():
            line = raw.strip()
            match = re.match(r"^\[module/([^\]]+)\]", line)
            if match:
                module = match.group(1)
                continue
            match = re.match(r"^(click|scroll)-(left|right|middle|up|down)\s*=\s*(.+)$", line)
            if not match or not module:
                continue
            key = (module, match.group(2))
            if key in seen:
                continue
            seen.add(key)
            rows.append((module, match.group(2), match.group(3)))
    return rows


# --------------------------------------------------------------------------
# Markdown
# --------------------------------------------------------------------------


def main() -> None:
    out: list[str] = []
    add = out.append

    add("# Every shortcut in this rice")
    add("")
    add(
        "Generated from the tracked dotfiles by `python3 tools/generate-shortcuts.py`. "
        "Edit the source config and regenerate; do not edit this file by hand."
    )
    add("")
    add(
        "Scope: i3 (including the resize mode), kitty, tmux, Yazi, Neovim, rofi, the "
        "XFCE fallback session, and Polybar mouse actions. Browser and desktop-environment "
        "defaults are not listed."
    )
    add("")

    # i3
    add("## i3 window manager")
    add("")
    add(
        "`Super` is the Windows/Meta key (`Mod4`); workspace switching is on `Alt` (`Mod1`). "
        "Source: `dot_config/i3/config.tmpl` and `dot_config/i3/normal-no-alt-binds.conf`."
    )
    add("")
    total_i3 = 0
    for group, rows in parse_i3():
        add(f"### {group}")
        add("")
        add("| Keys | Action |")
        add("| --- | --- |")
        for keys, action in rows:
            add(f"| {kbd(keys)} | {cell(action)} |")
        add("")
        total_i3 += len(rows)

    # kitty
    add("## kitty terminal")
    add("")
    add(
        "Overrides in `dot_config/kitty/kitty.conf`; kitty's built-in defaults still apply "
        "to anything not listed here."
    )
    add("")
    total_kitty = 0
    for group, rows in parse_kitty():
        add(f"### {group}")
        add("")
        add("| Keys | Action |")
        add("| --- | --- |")
        for keys, action in rows:
            add(f"| {kbd(keys)} | {cell(action)} |")
        add("")
        total_kitty += len(rows)

    # tmux
    add("## tmux")
    add("")
    add("Source: `dot_config/tmux/tmux.conf`. Prefix is `Ctrl+s` (not the default `Ctrl+b`).")
    add("")
    add("| Keys | Action |")
    add("| --- | --- |")
    tmux_rows = parse_tmux()
    for keys, action in tmux_rows:
        add(f"| {kbd(keys)} | {cell(action)} |")
    add("")

    # yazi
    add("## Yazi file manager")
    add("")
    add(
        "Source: `dot_config/yazi/keymap.toml`. Keys use Yazi notation (`<C-g>` = Ctrl+g, "
        "`<S-…>` = Shift, `<A-…>` = Alt); uppercase letters are distinct from lowercase."
    )
    add("")
    total_yazi = 0
    for group, rows in parse_yazi():
        add(f"### {group}")
        add("")
        add("| Keys | Action |")
        add("| --- | --- |")
        for keys, action in rows:
            add(f"| {kbd(keys)} | {cell(action)} |")
        add("")
        total_yazi += len(rows)

    # nvim
    add("## Neovim")
    add("")
    add(
        "Only the custom mappings in `dot_config/nvim/lua/config/keymaps.lua` are listed. "
        "Everything else comes from LazyVim and is documented upstream; `<leader>` is Space."
    )
    add("")
    add("| Keys | Action |")
    add("| --- | --- |")
    nvim_rows = parse_nvim()
    for keys, action in nvim_rows:
        add(f"| {kbd(keys)} | {cell(action)} |")
    add("")

    # rofi
    add("## rofi")
    add("")
    add(
        "Active key overrides in `dot_config/rofi/config.rasi`. Rofi's built-in navigation "
        "keys still work; only the explicitly set ones are listed."
    )
    add("")
    add("| Keys | Action |")
    add("| --- | --- |")
    rofi_rows = parse_rofi()
    for keys, action in rofi_rows:
        add(f"| {kbd(keys)} | {cell(action)} |")
    add("")

    # xfce
    xfce_commands, xfce_wm = parse_xfce()
    add("## XFCE fallback session")
    add("")
    add(
        "These apply only when logging into the XFCE session from the display manager; i3 "
        "does not read them. Source: "
        "`dot_config/xfce4/xfconf/xfce-perchannel-xml/create_xfce4-keyboard-shortcuts.xml`."
    )
    add("")
    add("### Application shortcuts")
    add("")
    add("| Keys | Action |")
    add("| --- | --- |")
    for keys, action in xfce_commands:
        add(f"| {kbd(keys)} | {cell(action)} |")
    add("")
    add("<details>")
    add(f"<summary>xfwm4 window-manager bindings ({len(xfce_wm)})</summary>")
    add("")
    add("| Keys | Action |")
    add("| --- | --- |")
    for keys, action in xfce_wm:
        add(f"| {kbd(keys)} | {cell(action)} |")
    add("")
    add("</details>")
    add("")

    # polybar
    polybar_rows = parse_polybar()
    add("## Polybar mouse actions")
    add("")
    add(
        "Bar modules are clickable. Source: `dot_config/polybar/forest/*.ini`."
    )
    add("")
    add("| Module | Button | Action |")
    add("| --- | --- | --- |")
    for module, button, action in polybar_rows:
        add(f"| `{module}` | {button} | {cell(action)} |")
    add("")

    add("## Not customised")
    add("")
    add(
        "- **Thunar**: every accelerator in `~/.config/Thunar/accels.scm` is a commented-out "
        "GTK default, so there is nothing custom to publish."
    )
    add(
        "- **VS Code**: no `keybindings.json` exists; only `workbench.startupEditor` is set."
    )
    add("")

    (REPO / "SHORTCUTS.md").write_text("\n".join(out), encoding="utf-8")
    print(f"wrote SHORTCUTS.md: i3={total_i3} kitty={total_kitty} tmux={len(tmux_rows)} "
          f"yazi={total_yazi} nvim={len(nvim_rows)} rofi={len(rofi_rows)} "
          f"xfce={len(xfce_commands)}+{len(xfce_wm)} polybar={len(polybar_rows)}")


if __name__ == "__main__":
    main()
