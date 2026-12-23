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
  - **4 Polybar Layouts**: `sleek` (full-width translucent top bar with CPU/RAM stats), `floating` (detached pill bar with accent border), `minimal` (clean floating island with CPU/RAM), `telemetry` (top bar + bottom CPU/GPU bar)
  - **Rofi Launcher & Powermenu Style Pickers** across bundled templates
  - **Visual Thumbnail Wallpaper Picker** (`Super + Shift + W`)
  - **Picom Compositor Profiles** (`full`, `minimal`, `off`) — auto-adapts across Picom v9/v10 (Debian 12 / Mint 21–22), Picom v12+ (animations), and VMs (`xrender` fallback)
- **Paired Multi-Monitor Workspaces (`Alt + 1..9`, top row or numpad)**
  - 9 workspace slots span every monitor: workspaces `1–9` live on the primary display and paired workspaces `10–18` live on the secondary display (18 workspaces total on a dual-monitor setup)
  - `Alt + N` (or numpad `Alt + KP_N`) switches both displays together to slot `N`; `Alt + Shift + N` moves the focused window to slot `N` on its current monitor
  - One Polybar per active monitor, each pinned to that monitor's own 9 workspace tabs
  - Single-monitor machines keep the same 9-slot behavior using workspaces `1–9`
- **Hardened for Linux Mint, Debian & Any Debian Derivative**
  - Auto-detects Polybar `< 3.7` (rewrites `internal/tray` to legacy tray keys on Debian 12 / Mint 21), monitor outputs, network interfaces, batteries (`BAT0`/`BAT1`), backlights, CPU/GPU sensors, Polkit agents, installed browsers, `bat`/`batcat`, and `fd`/`fdfind`
  - Built-in zero-dependency Python i3 IPC autotiler ([autotiling.py](dot_config/i3/scripts/executable_autotiling.py)) when `i3-autolayout` isn't installed
  - GTK-3.0, GTK-4.0, `xsettingsd`, `Tokyonight-Dark` GTK theme, and `Bibata-Modern-Ice` cursor setup
  - Safe manifest backup on install + one-command rollback (`./revert.sh`), optional VM/low-RAM tuning (`./tune.sh`), and machine-local overrides (`~/.config/i3/local.conf`)

## Quick Install (Linux Mint / Debian / Ubuntu / Pop!_OS)

```bash
git clone https://github.com/thehopeoftheuniverse/linux-mint-rice.git ~/dotfiles
cd ~/dotfiles
chmod +x install-debian.sh revert.sh tune.sh check.sh
./install-debian.sh
```

Install directly with **Dragon Ball Ultra Instinct** black UI and Zsh as login shell:

```bash
./install-debian.sh --theme ultra-instinct --shell
```

To roll back to your exact pre-install configs:

```bash
./revert.sh
```

## Keybinds Quick Reference

| Action | Keybind |
| --- | --- |
| Switch paired workspace slot 1–9 | `Alt + 1..9` (top row or numpad) |
| Move window to workspace slot 1–9 | `Alt + Shift + 1..9` |
| Open UI Studio (Themes / Layouts / Effects) | `Super + T` |
| Visual Wallpaper Picker (thumbnails) | `Super + Shift + W` |
| Live Keybind Cheatsheet | `Super + F1` |
| Dotfiles Health Check (`doctor.sh`) | `Super + F2` |
| Notification History (Dunst) | `Super + Shift + N` |
| Toggle Gaps / Toggle Polybar | `Super + Shift + G` / `Super + Shift + B` |
| App Launcher / Terminal / Files / Browser | `Super + Space` / `Super + Enter` / `Super + F` / `Super + B` |
| Power Menu / Screenshot | `Super + P` / `Print` |
| Maximize (Keep Top Bar) / Fullscreen | `Super + Shift + M` / `Super + Shift + F` |
| Focus / Move Window / Kill | `Super + H/J/K/L` / `Super + Shift + H/J/K/L` / `Super + Q` |

The exhaustive, auto-generated list — i3 (including resize mode), kitty, tmux, Yazi, Neovim, rofi, the XFCE fallback session and Polybar mouse actions — is in **[SHORTCUTS.md](SHORTCUTS.md)**. Regenerate it with `python3 tools/generate-shortcuts.py` after changing a binding.

## Maintenance & Checks

- `~/.config/scripts/ui/doctor.sh` — verify binaries, fonts, symlinks, and `i3 -C`
- `./check.sh` — static syntax & config validation across the repo
- `./tune.sh` (`--apply` / `--undo`) — optional zram, sysctl, and journald tuning
