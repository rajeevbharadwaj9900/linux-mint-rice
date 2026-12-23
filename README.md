# Linux Mint / Debian Dotfiles (Unified Power-User Rice)

A complete X11 workstation & rice managed with [chezmoi](https://www.chezmoi.io/), combining a full developer/terminal stack (**LazyVim, Kitty, Tmux, Yazi, Zsh/Oh My Zsh, Starship, Atuin**) with hardened **Linux Mint / Debian / Ubuntu** compatibility, reversible backups, and a live **UI Studio**.

## Highlights

- **Unified UI Studio (`Super + T` or Polybar Palette Icon)**
  - **Themes** (synced live across i3, Polybar, Rofi, Kitty, Dunst, btop, i3lock & wallpapers via [theme-switch.sh](dot_config/scripts/ui/executable_theme-switch.sh)):
    - `catppuccin-mocha` — Default pastel dark
    - `ultra-instinct` — Dragon Ball **Ultra Instinct** Black UI (`#050508` obsidian void, silver-white `#f4f7ff`, icy cyan `#7df9ff` & aura violet `#c084fc`, 4K wallpaper)
    - `goku-ssj4` — Dragon Ball **Goku SSJ4** Red (`#080406` crimson-void, primal SSJ4 crimson fur `#ef233c`, fiery scarlet aura `#fb7185`, golden-amber ki `#fbbf24`, 4K wallpaper)
    - `tokyo-night` — Midnight neon blue
    - `rose-pine` — Rosé Pine twilight glass (`sakura-gate.jpg` wallpaper)
    - `ddlc` — **Doki Doki Literature Club** Dark Clubroom (`#0e0910` void, sakura pink `#ff6b9d` & Monika emerald `#34d399`)
    - `bleach-yhwach` — **Bleach Soul King Yhwach** Pure Monochrome (`#040405` void, crisp white `#ffffff` & silver `#d4d4d8`, 4K B&W wallpaper)
    - `sasuke` — **Naruto Sasuke** Midnight Void (`#06040c` void, Susanoo purple `#a855f7` & Rinnegan violet `#c084fc`, 4K wallpaper)
    - `onimusha` — **Onimusha (Samanosuke Akechi)** Obsidian Plum (`#09040b` void, royal red-purple `#9d174d`/`#7e22ce` & crimson `#ef4444`/`#dc2626`, 4K wallpaper)
    - `isagi` — **Blue Lock Isagi Yoichi** Midnight Navy (`#05070d` pitch-black navy, electric cyan-blue `#0ea5e9` & deep cobalt `#2563eb`, 4K wallpaper)
    - `gojo` — **Jujutsu Kaisen Satoru Gojo** Void-Indigo (`#090714` void, Limitless violet `#a855f7`/`#9333ea` & Six Eyes neon blue `#38bdf8`/`#3b82f6`, 4K wallpaper)
  - **2 Polybar Layouts**: `sleek` (full-width translucent top bar) and `minimal` (clean floating island)
  - **Rofi Launcher & Powermenu Style Pickers** (Top 3 curated launcher styles & Top 3 curated powermenu styles)
  - **Visual Thumbnail Wallpaper Picker** (`Super + Shift + W`)
  - **Picom Compositor Profiles** (`full`, `minimal`, `off`) — auto-adapts across Picom v9/v10 (Debian 12 / Mint 21–22), Picom v12+ (animations), and VMs (`xrender` fallback); tuned for low idle overhead with lazy-spawned scratchpads
- **KDE-Style Synced Workspaces (`Alt + 1..9`, top row or numpad)**
  - Every monitor shares the same 9 workspace numbers (`1–9`): pressing `Alt + N` (or clicking `N` on either Polybar) switches **all** monitors together to workspace `N`
  - `Alt + Shift + N` moves the focused window to workspace `N` on its current monitor; scrolling the workspace bar cycles `1–9` across all monitors
  - Top bar keeps things clean: standalone Wi-Fi & Bluetooth buttons are removed, and live CPU & GPU temperature modules (with distinct symbols) are shown right on the bar
- **Smooth Window Dragging & Animations**
  - Drag floating or tiled windows with `Super + left-drag`, resize floating windows with `Super + right-drag`, and toggle floating on any window with `Super + middle-click`
  - Linux Mint 22.x / Ubuntu Noble ships `picom 10.2` (smooth fades only). Pass `--picom-v12` to `./install-debian.sh` to build `yshui/picom v12.5` into `/usr/local/bin/picom` for full open/close/show/hide and `Super + drag` geometry animations (falls back gracefully to apt `picom` if unavailable)
- **Hardened for Linux Mint, Debian & Any Debian Derivative**
  - Auto-detects Polybar `< 3.7` (rewrites `internal/tray` to legacy tray keys on Debian 12 / Mint 21), monitor outputs, network interfaces, batteries (`BAT0`/`BAT1`), backlights, CPU/GPU sensors, Polkit agents, installed browsers, `bat`/`batcat`, and `fd`/`fdfind`
  - Built-in zero-dependency Python i3 IPC autotiler ([autotiling.py](dot_config/i3/scripts/executable_autotiling.py)) when `i3-autolayout` isn't installed
  - GTK-3.0, GTK-4.0, `xsettingsd`, `Tokyonight-Dark` GTK theme, and `Bibata-Modern-Ice` cursor setup
  - Safe manifest backup on install + one-command rollback (`./revert.sh`), optional VM/low-RAM tuning (`./tune.sh`), and machine-local overrides (`~/.config/i3/local.conf`)

## Quick Install (Linux Mint / Debian / Ubuntu / LMDE / Pop!_OS)

One-shot install on any fresh Debian-based distro (auto-clones, installs deps/fonts/GTK/cursor, backs up existing configs, and applies dotfiles):

```bash
curl -fsSL https://raw.githubusercontent.com/rajeevbharadwaj9900/linux-mint-rice/main/install-debian.sh | bash -s -- --picom-v12 --shell
```

Or clone first and run locally:

```bash
git clone https://github.com/rajeevbharadwaj9900/linux-mint-rice.git ~/dotfiles
cd ~/dotfiles
./install-debian.sh --picom-v12 --shell
```

Useful flags:

```bash
./install-debian.sh --dry-run                       # Preview without changing anything
./install-debian.sh --picom-only                    # Only build/install picom v12.5 & restart picom
./install-debian.sh --theme ultra-instinct --shell  # Choose theme & set Zsh as login shell
./install-debian.sh --role server --shell           # Headless/server stack only
./install-debian.sh --skip-apt                      # Skip apt package installs
```

To roll back to your exact pre-install configs:

```bash
./revert.sh
```

## Keybinds Quick Reference

> **`Super`** = Windows key (`Win`). Workspaces use **`Alt + 1..9`** (not `Win + 1..9`), synced KDE-style across every monitor.

### Workspaces & Monitors

| Action | Keybind |
| --- | --- |
| Switch all monitors to workspace 1–9 | `Alt + 1..9` (top row, numpad, or click `1–9` on bar) |
| Cycle workspace 1–9 across all monitors | Scroll wheel over the workspace bar |
| Move focused window to workspace 1–9 (current monitor) | `Alt + Shift + 1..9` (or numpad) |
| Move current workspace to monitor 1 / 2 / 3 | `Super + Ctrl + 1` / `Super + Ctrl + 2` / `Super + Ctrl + 3` |

### Apps, Menus & Rice Controls

| Action | Keybind |
| --- | --- |
| App Launcher (`drun` / `run`) | `Super + Space` |
| Web Search / Calculator | `Super + S` / `Super + Alt + C` |
| Terminal (`kitty`) | `Super + Enter` |
| File Manager (`yazi` in kitty) | `Super + F` |
| Browser | `Super + B` |
| Clipboard History | `Super + C` |
| Network Menu / Audio Output Switcher | `Super + N` / `Super + Alt + V` (or right-click bar volume) |
| Power Menu | `Super + P` |
| Area Screenshot (direct drag-select + copy) | `Super + Shift + S` |
| Screenshot Menu (desktop/area/window/timer) | `Super + Shift + P` or `Print` |
| UI Studio (Themes / Layouts / Effects) | `Super + T` |
| Visual Wallpaper Picker (thumbnails) | `Super + Shift + W` |
| Notification History (Dunst) | `Super + Shift + N` |
| Toggle Gaps / Toggle Polybar | `Super + Shift + G` / `Super + Shift + B` |
| Live Keybind Cheatsheet / Health Check (`doctor.sh`) | `Super + F1` / `Super + F2` |

### Window Management & Mouse

| Action | Keybind |
| --- | --- |
| Focus window (left / down / up / right) | `Super + Left / Down / Up / Right` |
| Move window (left / down / up / right) | `Super + Shift + Left / Down / Up / Right` |
| Kill focused window | `Super + Q` |
| Split horizontal / vertical | `Super + X` / `Super + Z` |
| Layout: stacking / tabbed / toggle split | `Super + Shift + A` / `Super + Shift + T` / `Super + Shift + E` |
| Maximize (keep top bar) / Fullscreen | `Super + Shift + M` / `Super + Shift + F` |
| Toggle floating (keyboard / mouse) | `Super + Shift + Space` / `Super + Middle-click` |
| Switch focus between tiled & floating | `Super + Alt + Space` |
| Focus parent container | `Super + A` |
| Drag window (floating & tiled) / Resize floating | `Super + Left-drag` / `Super + Right-drag` |
| Resize mode (`H/J/K/L` or arrows, `Enter`/`Esc` to exit) | `Super + R` |

### Scratchpads (Pop-up Floating Windows, Lazy-Loaded)

| Action | Keybind |
| --- | --- |
| Scratchpad terminal 1 / 2 | `Super + \`` / `Super + Shift + \`` |
| System monitor (`btop`) | `Super + W` |
| Floating file manager (`yazi`) | `Super + Alt + F` |
| System upgrade window | `Super + U` |
| Audio mixer (`wiremix` / `alsamixer`) | `Super + V` |
| Music player (`cliamp`) | `Super + M` |
| Bluetooth (`bluetui`) | `Super + Alt + B` |

### Media, Brightness & i3 Session

| Action | Keybind |
| --- | --- |
| Volume up / down / mute / mic mute | `XF86AudioRaiseVolume` / `LowerVolume` / `Mute` / `MicMute` |
| Play-Pause / Next / Previous track | `XF86AudioPlay` / `XF86AudioNext` / `XF86AudioPrev` |
| Screen brightness up / down | `XF86MonBrightnessUp` / `XF86MonBrightnessDown` |
| Reload i3 config / Restart i3 in place | `Super + Shift + C` / `Super + Shift + R` |

The exhaustive, auto-generated list — i3 (including resize mode), kitty, tmux, Yazi, Neovim, rofi, the XFCE fallback session and Polybar mouse actions — is in **[SHORTCUTS.md](SHORTCUTS.md)**. Regenerate it with `python3 tools/generate-shortcuts.py` after changing a binding.

## Maintenance & Checks

- `~/.config/scripts/ui/doctor.sh` — verify binaries, fonts, symlinks, and `i3 -C`
- `./check.sh` — static syntax & config validation across the repo
- `./tune.sh` (`--apply` / `--undo`) — optional zram, sysctl, and journald tuning
