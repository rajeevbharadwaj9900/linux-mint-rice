#!/usr/bin/env python3
"""KDE-style synced 1..9 workspace strip for Polybar.

Maps any i3 workspace number N across outputs (1..9, 101..109, 201..209, ...)
onto the single unified virtual desktop slots 1..9. Clicking slot K on either
monitor invokes workspace-pair.sh go K so all monitors switch together.
"""

from __future__ import annotations

import json
import os
import re
import shlex
import signal
import subprocess
import sys
import time
from pathlib import Path

SLOTS = tuple(range(1, 10))
HEX_RE = re.compile(r"^#[0-9a-fA-F]{6,8}$")
REF_RE = re.compile(r"^\$\{color\.([a-zA-Z0-9_-]+)\}$")

FALLBACK_COLORS = {
    "ws-active-fg": "#cba6f7",
    "ws-active-bg": "#d9313244",
    "ws-active-line": "#eba0ac",
    "foreground": "#cdd6f4",
    "overlay0": "#6c7086",
    "red": "#f38ba8",
}

_running = True
_sub_proc: subprocess.Popen[str] | None = None


def _handle_signal(_signum: int, _frame: object) -> None:
    global _running
    _running = False
    if _sub_proc is not None and _sub_proc.poll() is None:
        try:
            _sub_proc.terminate()
        except OSError:
            pass


def _load_theme_colors(theme_path: Path) -> dict[str, str]:
    raw: dict[str, str] = {}
    if theme_path.is_file():
        try:
            for line in theme_path.read_text(encoding="utf-8", errors="replace").splitlines():
                stripped = line.strip()
                if not stripped or stripped.startswith((";", "#", "[")):
                    continue
                if "=" not in stripped:
                    continue
                k, v = stripped.split("=", 1)
                k = k.strip()
                v = re.sub(r"\s+;.*$", "", v.strip()).strip()
                if k and v:
                    raw[k] = v
        except OSError:
            pass

    def resolve(key: str) -> str:
        cur = key
        for _ in range(6):
            val = raw.get(cur)
            if not val:
                break
            m = REF_RE.match(val)
            if m:
                cur = m.group(1)
                continue
            if HEX_RE.match(val):
                return val
            break
        return FALLBACK_COLORS[key]

    return {k: resolve(k) for k in FALLBACK_COLORS}


def _slot_from_num(num: object) -> int | None:
    if not isinstance(num, int) or isinstance(num, bool) or num <= 0:
        return None
    slot = num % 100
    if 1 <= slot <= 9:
        return slot
    return None


def _query_workspaces() -> list[dict] | None:
    try:
        res = subprocess.run(
            ["i3-msg", "-t", "get_workspaces"],
            capture_output=True,
            text=True,
            timeout=2,
        )
        if res.returncode != 0 or not res.stdout.strip():
            return None
        data = json.loads(res.stdout)
        return data if isinstance(data, list) else None
    except (OSError, subprocess.SubprocessError, json.JSONDecodeError):
        return None


def render(workspaces: list[dict], colors: dict[str, str], pair_cmd: str) -> str:
    occupied: set[int] = set()
    urgent: set[int] = set()
    focused_slot: int | None = None
    visible_slot: int | None = None

    for ws in workspaces:
        if not isinstance(ws, dict):
            continue
        slot = _slot_from_num(ws.get("num"))
        if slot is None:
            continue
        occupied.add(slot)
        if ws.get("urgent"):
            urgent.add(slot)
        if ws.get("focused"):
            focused_slot = slot
        elif ws.get("visible") and visible_slot is None:
            visible_slot = slot

    active_slot = focused_slot if focused_slot is not None else visible_slot

    c_active_fg = colors["ws-active-fg"]
    c_active_bg = colors["ws-active-bg"]
    c_active_line = colors["ws-active-line"]
    c_fg = colors["foreground"]
    c_dim = colors["overlay0"]
    c_red = colors["red"]

    parts: list[str] = []
    for slot in SLOTS:
        action = f"{pair_cmd} go {slot}"
        if slot == active_slot:
            inner = (
                f"%{{B{c_active_bg}}}%{{F{c_active_fg}}}%{{u{c_active_line}}}%{{+u}}"
                f" {slot} "
                f"%{{-u}}%{{F-}}%{{B-}}"
            )
        elif slot in urgent:
            inner = (
                f"%{{B{c_active_bg}}}%{{F{c_red}}}%{{u{c_red}}}%{{+u}}"
                f" {slot} "
                f"%{{-u}}%{{F-}}%{{B-}}"
            )
        elif slot in occupied:
            inner = f"%{{F{c_fg}}} {slot} %{{F-}}"
        else:
            inner = f"%{{F{c_dim}}} {slot} %{{F-}}"
        parts.append(f"%{{A1:{action}:}}{inner}%{{A}}")

    return "".join(parts)


def main(argv: list[str]) -> int:
    global _sub_proc
    once = "--once" in argv

    theme_path = Path(
        os.environ.get(
            "THEME_INI",
            str(Path.home() / ".config/polybar/forest/current-theme.ini"),
        )
    )
    pair_script = os.environ.get(
        "WORKSPACE_PAIR_SCRIPT",
        str(Path.home() / ".config/i3/scripts/workspace-pair.sh"),
    )
    pair_cmd = shlex.quote(pair_script)

    signal.signal(signal.SIGTERM, _handle_signal)
    signal.signal(signal.SIGINT, _handle_signal)

    cached_mtime: float | None = None
    colors = FALLBACK_COLORS.copy()

    def refresh_colors() -> None:
        nonlocal cached_mtime, colors
        try:
            mt = theme_path.stat().st_mtime
        except OSError:
            mt = None
        if mt != cached_mtime or cached_mtime is None:
            cached_mtime = mt
            colors = _load_theme_colors(theme_path)

    def emit(force: bool = False) -> bool:
        nonlocal last_out
        refresh_colors()
        wss = _query_workspaces()
        if wss is None:
            return False
        out = render(wss, colors, pair_cmd)
        if force or out != last_out:
            try:
                sys.stdout.write(out + "\n")
                sys.stdout.flush()
            except BrokenPipeError:
                return False
            last_out = out
        return True

    last_out: str | None = None
    if once:
        return 0 if emit(force=True) else 1

    emit(force=True)

    while _running:
        try:
            _sub_proc = subprocess.Popen(
                ["i3-msg", "-t", "subscribe", "-m", '["workspace","output"]'],
                stdout=subprocess.PIPE,
                stderr=subprocess.DEVNULL,
                text=True,
                bufsize=1,
            )
            assert _sub_proc.stdout is not None
            for _line in _sub_proc.stdout:
                if not _running:
                    break
                emit()
            _sub_proc.wait(timeout=2)
        except BrokenPipeError:
            return 0
        except (OSError, subprocess.SubprocessError):
            pass
        finally:
            if _sub_proc is not None and _sub_proc.poll() is None:
                try:
                    _sub_proc.terminate()
                    _sub_proc.wait(timeout=1)
                except (OSError, subprocess.SubprocessError):
                    pass
            _sub_proc = None

        if _running:
            time.sleep(1.0)
            emit()

    return 0


if __name__ == "__main__":
    raise SystemExit(main(sys.argv[1:]))
