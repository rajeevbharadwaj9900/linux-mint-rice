#!/usr/bin/env bash
set -euo pipefail

# One-shot installer for Linux Mint, Debian, Ubuntu, LMDE, Pop!_OS & Debian derivatives.
# Supports full rice install (apt + fonts + cursor/GTK + backups + chezmoi + theme),
# standalone picom v12.5 upgrade (--picom-only), dry-run previews, and auto-cloning
# when executed outside the repository.

REPO_URL="${DOTFILES_REPO_URL:-https://github.com/rajeevbharadwaj9900/linux-mint-rice.git}"
SCRIPT_SOURCE="${BASH_SOURCE[0]:-}"
SCRIPT_DIR=""
if [[ -n "$SCRIPT_SOURCE" && -f "$SCRIPT_SOURCE" ]]; then
  SCRIPT_DIR="$(cd -- "$(dirname -- "$SCRIPT_SOURCE")" && pwd)"
fi

VALID_THEMES=(
  catppuccin-mocha ultra-instinct goku-ssj4 tokyo-night rose-pine
  ddlc bleach-yhwach sasuke onimusha isagi gojo
)

DEFAULT_THEME="catppuccin-mocha"
ROLE="desktop"
GIT_NAME=""
GIT_EMAIL=""
SKIP_APT=0
DO_SHELL=0
BUILD_PICOM_V12=0
PICOM_ONLY=0
DRY_RUN=0

require_arg() {
  local flag="$1"
  local count="$2"
  if (( count < 2 )); then
    echo "Missing value for $flag" >&2
    exit 1
  fi
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --theme)
      require_arg "$1" "$#"
      DEFAULT_THEME="$2"
      shift 2
      ;;
    --role)
      require_arg "$1" "$#"
      ROLE="$2"
      shift 2
      ;;
    --git-name)
      require_arg "$1" "$#"
      GIT_NAME="$2"
      shift 2
      ;;
    --git-email)
      require_arg "$1" "$#"
      GIT_EMAIL="$2"
      shift 2
      ;;
    --shell) DO_SHELL=1; shift ;;
    --picom-v12) BUILD_PICOM_V12=1; shift ;;
    --picom-only) PICOM_ONLY=1; BUILD_PICOM_V12=1; shift ;;
    --skip-apt|--skip-packages) SKIP_APT=1; shift ;;
    --dry-run) DRY_RUN=1; shift ;;
    -h|--help)
      cat <<EOF
Usage: ./install-debian.sh [OPTIONS]

One-shot installer for Linux Mint, Debian, Ubuntu, LMDE, Pop!_OS & derivatives.

Options:
  --theme <name>       UI theme (default: catppuccin-mocha)
                       Choices: ${VALID_THEMES[*]}
  --role <role>        Machine role: desktop or server (default: desktop)
  --git-name <name>    Git user.name for unattended chezmoi init
  --git-email <email>  Git user.email for unattended chezmoi init
  --shell              Set Zsh as your login shell
  --picom-v12          Build yshui/picom v12.5 into /usr/local/bin/picom for full
                       animations on Mint 22.x / Ubuntu 24.04 / Debian 12+
                       (falls back to apt picom on error)
  --picom-only         Only build/install picom v12.5 and restart picom (does not
                       modify dotfiles, fonts, themes, or shell)
  --skip-apt           Skip apt package installation
  --dry-run            Print planned actions without changing the system
  -h, --help           Show this help message

Examples:
  ./install-debian.sh --picom-v12 --shell
  ./install-debian.sh --theme ultra-instinct --picom-v12
  ./install-debian.sh --picom-only
  ./install-debian.sh --role server --shell
EOF
      exit 0
      ;;
    *)
      echo "Unknown argument: $1 (try --help)" >&2
      exit 1
      ;;
  esac
done

log()  { printf '\033[1;36m[dotfiles]\033[0m %s\n' "$*"; }
warn() { printf '\033[1;33m[warn]\033[0m %s\n' "$*"; }
die()  { printf '\033[1;31m[error]\033[0m %s\n' "$*" >&2; exit 1; }

# Validate --role and --theme early
case "$ROLE" in
  desktop|server) ;;
  *) die "Invalid --role '$ROLE' (expected: desktop or server)." ;;
esac

theme_ok=0
for t in "${VALID_THEMES[@]}"; do
  if [[ "$t" == "$DEFAULT_THEME" ]]; then
    theme_ok=1
    break
  fi
done
(( theme_ok == 1 )) || die "Invalid --theme '$DEFAULT_THEME'. Choices: ${VALID_THEMES[*]}"

# Resolve privilege escalation cleanly (works on minimal Debian running as root too)
SUDO=""
if (( EUID != 0 )); then
  if command -v sudo >/dev/null 2>&1; then
    SUDO="sudo"
  elif [[ "$SKIP_APT" -eq 0 || "$BUILD_PICOM_V12" -eq 1 ]]; then
    if [[ "$DRY_RUN" -eq 0 ]]; then
      die "sudo is required for system package/binary installation (install sudo or run with --skip-apt)."
    fi
  fi
elif [[ "$PICOM_ONLY" -eq 0 && "$DRY_RUN" -eq 0 ]]; then
  warn "Running as root — dotfiles will be applied to $HOME (normally run as your regular user)."
fi

# Detect OS
if [[ -r /etc/os-release ]]; then
  # shellcheck disable=SC1091
  source /etc/os-release
  log "Detected OS: ${PRETTY_NAME:-${ID:-linux}}"
  if [[ "${ID:-}" != "debian" && "${ID:-}" != "ubuntu" && "${ID:-}" != "linuxmint" && "${ID:-}" != "pop" && "${ID:-}" != "kali" && "${ID:-}" != "lmde" && "${ID_LIKE:-}" != *debian* && "${ID_LIKE:-}" != *ubuntu* ]]; then
    warn "This script targets Debian/Linux Mint/Ubuntu derivatives; continuing anyway."
  fi
fi

# Check whether an apt package has a real installation candidate (avoids virtual/empty packages)
apt_has_candidate() {
  local pkg="$1"
  local cand
  cand="$(apt-cache policy "$pkg" 2>/dev/null | awk '/Candidate:/ {print $2; exit}' || true)"
  [[ -n "$cand" && "$cand" != "(none)" ]]
}

APT_UPDATED=0
apt_update_once() {
  if (( APT_UPDATED == 0 )) && [[ "$SKIP_APT" -eq 0 ]] && command -v apt-get >/dev/null 2>&1; then
    log "Updating apt package index..."
    ${SUDO:+"$SUDO"} apt-get update
    APT_UPDATED=1
  fi
}

install_apt_available() {
  local pkg
  local to_install=()
  for pkg in "$@"; do
    if apt_has_candidate "$pkg"; then
      to_install+=("$pkg")
    else
      warn "Package '$pkg' has no apt candidate on this distro (skipping)."
    fi
  done
  if (( ${#to_install[@]} > 0 )); then
    ${SUDO:+"$SUDO"} DEBIAN_FRONTEND=noninteractive apt-get install -y "${to_install[@]}"
  fi
}

install_picom_v12() {
  local picom_tag="v12.5"
  local strict="${1:-0}"

  if [[ "$SKIP_APT" -eq 0 ]] && command -v apt-get >/dev/null 2>&1; then
    local build_pkgs=(
      git meson ninja-build cmake pkg-config uthash-dev
      libconfig-dev libdbus-1-dev libegl-dev libepoxy-dev libev-dev
      libgl-dev libpcre2-dev libpixman-1-dev
      libx11-xcb-dev libxcb1-dev libxcb-composite0-dev libxcb-damage0-dev
      libxcb-dpms0-dev libxcb-glx0-dev libxcb-image0-dev libxcb-present-dev
      libxcb-randr0-dev libxcb-render0-dev libxcb-render-util0-dev
      libxcb-shape0-dev libxcb-util-dev libxcb-xfixes0-dev
      libxext-dev libxcb-icccm4-dev
    )
    apt_update_once
    if ! install_apt_available "${build_pkgs[@]}"; then
      if (( strict == 1 )); then
        die "Could not install picom $picom_tag build dependencies."
      fi
      warn "Could not install picom $picom_tag build dependencies; falling back to apt picom."
      return 0
    fi
  fi

  if ! command -v git >/dev/null 2>&1 || ! command -v meson >/dev/null 2>&1 || ! command -v ninja >/dev/null 2>&1; then
    if (( strict == 1 )); then
      die "Missing git/meson/ninja required to build picom $picom_tag."
    fi
    warn "Missing git/meson/ninja required to build picom $picom_tag; falling back to apt picom."
    return 0
  fi

  if (
    tmp_picom="$(mktemp -d)"
    trap 'rm -rf "$tmp_picom"' EXIT
    log "Building picom $picom_tag from source into /usr/local/bin/picom..."
    git clone --depth 1 --branch "$picom_tag" https://github.com/yshui/picom.git "$tmp_picom/picom" \
      && meson setup --buildtype=release "$tmp_picom/picom/build" "$tmp_picom/picom" \
      && ninja -C "$tmp_picom/picom/build" \
      && ${SUDO:+"$SUDO"} install -Dm755 "$tmp_picom/picom/build/src/picom" /usr/local/bin/picom
  ); then
    hash -r 2>/dev/null || true
    log "Installed picom $picom_tag to /usr/local/bin/picom ($(picom --version 2>/dev/null | head -n1 || echo "$picom_tag"))"
  else
    if (( strict == 1 )); then
      die "Failed to build/install picom $picom_tag."
    fi
    warn "Failed to build/install picom $picom_tag; falling back to apt picom."
  fi
}

if [[ "$DRY_RUN" -eq 1 ]]; then
  log "Dry run — no changes will be made."
  if [[ "$PICOM_ONLY" -eq 1 ]]; then
    log "Mode: --picom-only (build & install yshui/picom v12.5 into /usr/local/bin/picom, restart picom if DISPLAY set)"
  else
    log "Mode: full install (role=$ROLE, theme=$DEFAULT_THEME, skip_apt=$SKIP_APT, picom_v12=$BUILD_PICOM_V12, set_shell=$DO_SHELL)"
    log "Source dir: ${SCRIPT_DIR:-<would clone $REPO_URL>}"
    log "Backup dir: ${XDG_STATE_HOME:-$HOME/.local/state}/linux-mint-rice/backups/<timestamp>"
  fi
  exit 0
fi

# Standalone --picom-only mode: upgrades only picom and restarts it without touching dotfiles
if [[ "$PICOM_ONLY" -eq 1 ]]; then
  install_picom_v12 1
  if [[ -n "${DISPLAY:-}" && -x "$HOME/.config/i3/scripts/start-picom.sh" ]]; then
    log "Restarting picom with ~/.config/i3/scripts/start-picom.sh..."
    "$HOME/.config/i3/scripts/start-picom.sh"
  fi
  log "Done! picom version: $(picom --version 2>/dev/null | head -n1 || echo 'unknown')"
  exit 0
fi

# Ensure we are running from a real checkout (allows one-shot `curl | bash` usage)
if [[ -z "$SCRIPT_DIR" || ! -f "$SCRIPT_DIR/.chezmoi.toml.tmpl" ]]; then
  target_dir="${DOTFILES_DIR:-$HOME/.local/share/linux-mint-rice}"
  if ! command -v git >/dev/null 2>&1; then
    if [[ "$SKIP_APT" -eq 0 ]] && command -v apt-get >/dev/null 2>&1; then
      apt_update_once
      install_apt_available git ca-certificates
    else
      die "git is required to clone $REPO_URL."
    fi
  fi
  if [[ -d "$target_dir/.git" ]]; then
    log "Using existing checkout at $target_dir"
  else
    log "Cloning $REPO_URL into $target_dir..."
    mkdir -p "$(dirname "$target_dir")"
    git clone --depth 1 "$REPO_URL" "$target_dir"
  fi
  SCRIPT_DIR="$target_dir"
fi

# 1. System packages
if [[ "$SKIP_APT" -eq 0 ]] && command -v apt-get >/dev/null 2>&1; then
  apt_update_once

  COMMON_PKGS=(
    git zsh curl wget unzip jq ca-certificates fontconfig python3
    fzf ripgrep fd-find bat btop tmux neovim ncdu trash-cli
  )
  install_apt_available "${COMMON_PKGS[@]}"

  if [[ "$ROLE" == "desktop" ]]; then
    DESKTOP_PKGS=(
      i3 i3lock polybar rofi picom dunst feh kitty
      x11-xserver-utils x11-utils xinput xss-lock xautolock dex xsettingsd wmctrl
      maim xdotool xclip xfce4-clipman scrot imagemagick
      brightnessctl playerctl pamixer pavucontrol pulseaudio-utils alsa-utils
      libnotify-bin inotify-tools lm-sensors network-manager-gnome
      papirus-icon-theme blueman cava thunar numlockx
    )
    install_apt_available "${DESKTOP_PKGS[@]}"

    for polkit_pkg in policykit-1-gnome mate-polkit lxqt-policykit; do
      if apt_has_candidate "$polkit_pkg"; then
        ${SUDO:+"$SUDO"} DEBIAN_FRONTEND=noninteractive apt-get install -y "$polkit_pkg"
        break
      fi
    done
  fi
fi

# Optional Picom v12.5 build for full animations on Mint 22.x / Ubuntu 24.04 / Debian 12+
if [[ "$ROLE" == "desktop" && "$BUILD_PICOM_V12" -eq 1 ]]; then
  install_picom_v12 0
fi

# 2. Debian/Mint binary shims in ~/.local/bin
mkdir -p "$HOME/.local/bin"
if ! command -v bat >/dev/null 2>&1 && command -v batcat >/dev/null 2>&1; then
  ln -sf "$(command -v batcat)" "$HOME/.local/bin/bat"
fi
if ! command -v fd >/dev/null 2>&1 && command -v fdfind >/dev/null 2>&1; then
  ln -sf "$(command -v fdfind)" "$HOME/.local/bin/fd"
fi
export PATH="/usr/local/bin:$HOME/.local/bin:$PATH"

# 3. Fonts, cursor, GTK theme (desktop role)
FONT_DIR="$HOME/.local/share/fonts"
mkdir -p "$FONT_DIR"
install_nerd_font() {
  local font_name="$1"
  local check_pattern="$2"
  if fc-list 2>/dev/null | grep -qi "$check_pattern"; then
    log "Font already installed: $font_name"
    return
  fi
  (
    tmp_font="$(mktemp -d)"
    trap 'rm -rf "$tmp_font"' EXIT
    log "Installing $font_name Nerd Font..."
    local url="https://github.com/ryanoasis/nerd-fonts/releases/latest/download/${font_name}.zip"
    if curl -fLo "$tmp_font/${font_name}.zip" "$url"; then
      unzip -oq "$tmp_font/${font_name}.zip" "*.ttf" "*.otf" -d "$FONT_DIR/${font_name}" 2>/dev/null \
        || unzip -oq "$tmp_font/${font_name}.zip" -d "$FONT_DIR/${font_name}"
    else
      warn "Failed to download $font_name (check internet connection)."
    fi
  )
}

if [[ "$ROLE" == "desktop" ]]; then
  install_nerd_font "JetBrainsMono" "JetBrainsMono"
  install_nerd_font "Iosevka" "Iosevka"
  command -v fc-cache >/dev/null 2>&1 && fc-cache -f "$FONT_DIR"

  if [[ ! -d "$HOME/.icons/Bibata-Modern-Ice" ]]; then
    (
      tmp_cur="$(mktemp -d)"
      trap 'rm -rf "$tmp_cur"' EXIT
      log "Installing Bibata-Modern-Ice cursor..."
      if curl -fsSL -o "$tmp_cur/bibata.tar.xz" \
        https://github.com/ful1e5/Bibata_Cursor/releases/latest/download/Bibata-Modern-Ice.tar.xz; then
        mkdir -p "$HOME/.icons"
        tar -xf "$tmp_cur/bibata.tar.xz" -C "$HOME/.icons"
      else
        warn "Could not download Bibata-Modern-Ice cursor."
      fi
    )
  fi

  if [[ ! -d "$HOME/.themes/Tokyonight-Dark" && ! -d /usr/share/themes/Tokyonight-Dark ]]; then
    (
      tmp_gtk="$(mktemp -d)"
      trap 'rm -rf "$tmp_gtk"' EXIT
      log "Installing Tokyonight-Dark GTK theme..."
      if git clone --depth 1 -q https://github.com/Fausto-Korpsvart/Tokyonight-GTK-Theme "$tmp_gtk/tng" 2>/dev/null; then
        ( cd "$tmp_gtk/tng/themes" && THEME_VARIANTS='' COLOR_VARIANTS='-Dark' SIZE_VARIANTS='' \
          bash install.sh </dev/null >/dev/null 2>&1 ) || true
      else
        warn "Could not install Tokyonight-Dark GTK theme."
      fi
    )
  fi
fi

# 4. Optional modern CLI tools if missing
if ! command -v fastfetch >/dev/null 2>&1; then
  if command -v apt-get >/dev/null 2>&1 && apt_has_candidate fastfetch; then
    ${SUDO:+"$SUDO"} DEBIAN_FRONTEND=noninteractive apt-get install -y fastfetch || true
  elif [[ "$(dpkg --print-architecture 2>/dev/null || true)" == "amd64" ]]; then
    (
      tmp_ff="$(mktemp -d)"
      trap 'rm -rf "$tmp_ff"' EXIT
      log "Installing fastfetch .deb from GitHub..."
      ff_url="$(curl -fsSL https://api.github.com/repos/fastfetch-cli/fastfetch/releases/latest 2>/dev/null \
        | grep -m1 'browser_download_url.*linux-amd64\.deb' | cut -d '"' -f 4 || true)"
      if [[ -n "$ff_url" ]]; then
        curl -fsSL "$ff_url" -o "$tmp_ff/fastfetch_amd64.deb" && ${SUDO:+"$SUDO"} dpkg -i "$tmp_ff/fastfetch_amd64.deb" || true
      fi
    )
  fi
fi

if ! command -v starship >/dev/null 2>&1; then
  log "Installing starship prompt..."
  curl -fsSL https://starship.rs/install.sh | sh -s -- -y -b "$HOME/.local/bin" || warn "Could not install starship."
fi

if ! command -v zoxide >/dev/null 2>&1; then
  log "Installing zoxide..."
  curl -fsSL https://raw.githubusercontent.com/ajeetdsouza/zoxide/main/install.sh | sh || warn "Could not install zoxide."
fi

if ! command -v chezmoi >/dev/null 2>&1; then
  log "Installing chezmoi..."
  sh -c "$(curl -fsLS get.chezmoi.io)" -- -b "$HOME/.local/bin"
fi

# 5. Snapshot existing user configs outside the chezmoi source tree so revert.sh can roll back cleanly
STAMP="$(date +%Y%m%d-%H%M%S)"
BACKUP_ROOT="${XDG_STATE_HOME:-$HOME/.local/state}/linux-mint-rice/backups"
BACKUP_DIR="$BACKUP_ROOT/$STAMP"
mkdir -p "$BACKUP_DIR/.config"
: > "$BACKUP_DIR/.manifest"

BACKUP_CFG_DIRS=(
  atuin bat btop cava dunst fastfetch gh gtk-3.0 gtk-4.0 i3 imv kitty lsd
  ncdu networkmanager-dmenu nushell nvim nvtop picom polybar rofi
  rofi-web-search scripts starship systemd tmux ui-theme wallpapers
  xsettingsd yazi yt-dlp zsh
)
BACKUP_HOME_FILES=(.Xresources .bashrc .zshrc .zshenv .gitconfig)

for d in "${BACKUP_CFG_DIRS[@]}"; do
  if [[ -e "$HOME/.config/$d" || -L "$HOME/.config/$d" ]]; then
    cp -a "$HOME/.config/$d" "$BACKUP_DIR/.config/$d"
    echo "existing:.config/$d" >> "$BACKUP_DIR/.manifest"
  else
    echo "created:.config/$d" >> "$BACKUP_DIR/.manifest"
  fi
done
for f in "${BACKUP_HOME_FILES[@]}"; do
  if [[ -e "$HOME/$f" || -L "$HOME/$f" ]]; then
    cp -a "$HOME/$f" "$BACKUP_DIR/$f"
    echo "existing:$f" >> "$BACKUP_DIR/$f"
  else
    echo "created:$f" >> "$BACKUP_DIR/$f"
  fi
done
log "Backup saved to $BACKUP_DIR (undo anytime with ./revert.sh)"

# 6. Initialize and apply dotfiles via chezmoi (never blocks on prompts when unattended)
log "Applying dotfiles with chezmoi..."
git -C "$SCRIPT_DIR" config core.hooksPath .githooks 2>/dev/null || true

chezmoi_prompt_args=()
if [[ ! -f "${XDG_CONFIG_HOME:-$HOME/.config}/chezmoi/chezmoi.toml" ]]; then
  if [[ -z "$GIT_NAME" ]]; then
    GIT_NAME="$(git config --global user.name 2>/dev/null || true)"
  fi
  if [[ -z "$GIT_EMAIL" ]]; then
    GIT_EMAIL="$(git config --global user.email 2>/dev/null || true)"
  fi
  if [[ ! -t 0 ]]; then
    [[ -n "$GIT_NAME" ]] || GIT_NAME="${USER:-gozen}"
    [[ -n "$GIT_EMAIL" ]] || GIT_EMAIL="${USER:-gozen}@$(hostname 2>/dev/null || echo localhost)"
  fi
  [[ -n "$GIT_NAME" ]] && chezmoi_prompt_args+=(--promptString "What is your git user name=$GIT_NAME")
  [[ -n "$GIT_EMAIL" ]] && chezmoi_prompt_args+=(--promptString "What is your git email address=$GIT_EMAIL")
  chezmoi_prompt_args+=(--promptString "Machine role (desktop or server)=$ROLE")
fi

chezmoi init --source "$SCRIPT_DIR" --apply ${chezmoi_prompt_args[@]+"${chezmoi_prompt_args[@]}"}

# Ensure all deployed scripts are executable before running theme-switch/doctor
chmod +x \
  "$HOME/.config/i3/scripts/"*.sh "$HOME/.config/i3/scripts/"*.py \
  "$HOME/.config/polybar/launch.sh" \
  "$HOME/.config/polybar/scripts/"*.sh "$HOME/.config/polybar/scripts/"*.py \
  "$HOME/.config/polybar/forest/scripts/"*.sh \
  "$HOME/.config/rofi/applets/bin/"*.sh \
  "$HOME/.config/rofi/powermenu/type-1/"*.sh \
  "$HOME/.config/rofi/launchers/type-1/"*.sh \
  "$HOME/.config/scripts/ui/"*.sh \
  "$HOME/.config/scripts/screenlayout/"*.sh \
  "$HOME/.config/fastfetch/scripts/"*.sh \
  2>/dev/null || true

if [[ "$ROLE" == "desktop" ]]; then
  if command -v gsettings >/dev/null 2>&1; then
    gsettings set org.gnome.desktop.interface gtk-theme 'Tokyonight-Dark' 2>/dev/null || true
    gsettings set org.gnome.desktop.interface icon-theme 'Papirus-Dark' 2>/dev/null || true
    gsettings set org.gnome.desktop.interface cursor-theme 'Bibata-Modern-Ice' 2>/dev/null || true
    gsettings set org.gnome.desktop.interface font-name 'JetBrainsMono Nerd Font 10' 2>/dev/null || true
  fi
  if [[ -x "$HOME/.config/scripts/ui/theme-switch.sh" ]]; then
    log "Applying UI theme: $DEFAULT_THEME"
    "$HOME/.config/scripts/ui/theme-switch.sh" --theme "$DEFAULT_THEME" || true
  fi
fi

if [[ "$DO_SHELL" -eq 1 ]] && command -v zsh >/dev/null 2>&1; then
  log "Setting Zsh as login shell..."
  chsh -s "$(command -v zsh)" || warn "chsh failed; run manually: chsh -s $(command -v zsh)"
fi

if [[ -x "$HOME/.config/scripts/ui/doctor.sh" ]]; then
  log "Running dotfiles health check..."
  "$HOME/.config/scripts/ui/doctor.sh" || true
fi

log "Done! Log out and select 'i3' at your login screen (run ./revert.sh anytime to roll back)."
