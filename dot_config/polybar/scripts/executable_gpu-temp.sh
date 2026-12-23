#!/usr/bin/env bash
set -u

DRM_DIR="${DRM_DIR:-/sys/class/drm}"
HWMON_DIR="${HWMON_DIR:-/sys/class/hwmon}"
THEME_INI="${THEME_INI:-$HOME/.config/polybar/forest/current-theme.ini}"

theme_color() {
  local key="$1" fallback="$2" val="" depth=0 line k v
  if [[ -r "$THEME_INI" ]]; then
    while (( depth < 4 )); do
      val=""
      while IFS= read -r line || [[ -n "$line" ]]; do
        [[ "$line" == *=* ]] || continue
        k="${line%%=*}"
        k="${k#"${k%%[![:space:]]*}"}"
        k="${k%"${k##*[![:space:]]}"}"
        if [[ "$k" == "$key" ]]; then
          v="${line#*=}"
          v="${v%%;*}"
          v="${v#"${v%%[![:space:]]*}"}"
          v="${v%"${v##*[![:space:]]}"}"
          val="$v"
          break
        fi
      done < "$THEME_INI"
      if [[ "$val" =~ ^\$\{color\.([a-zA-Z0-9_-]+)\}$ ]]; then
        key="${BASH_REMATCH[1]}"
        depth=$((depth + 1))
        continue
      fi
      break
    done
  fi
  if [[ "$val" =~ ^#[0-9a-fA-F]{6,8}$ ]]; then
    printf '%s' "$val"
  else
    printf '%s' "$fallback"
  fi
}

round_temp() {
  local v="${1:-}"
  if [[ "$v" =~ ^([0-9]+)\.([0-9]+)$ ]]; then
    local whole="${BASH_REMATCH[1]}"
    local frac="${BASH_REMATCH[2]}"
    if (( 10#${frac:0:1} >= 5 )); then
      echo $(( 10#$whole + 1 ))
    else
      echo $(( 10#$whole ))
    fi
    return 0
  elif [[ "$v" =~ ^[0-9]+$ ]]; then
    echo $(( 10#$v ))
    return 0
  fi
  return 1
}

valid_temp() {
  local t="${1:-}"
  [[ "$t" =~ ^[0-9]+$ ]] && (( t > 0 && t <= 150 ))
}

read_gpu_hwmon_temp() {
  local hw="$1" inp="" lbl="" cand=""
  for lbl in "$hw"/temp*_label; do
    [[ -r "$lbl" ]] || continue
    local lname
    lname="$(<"$lbl")"
    if [[ "$lname" =~ ^(edge|junction|GPU|gpu) ]]; then
      cand="${lbl%_label}_input"
      if [[ -r "$cand" ]]; then
        inp="$cand"
        break
      fi
    fi
  done
  if [[ -z "$inp" ]]; then
    if [[ -r "$hw/temp1_input" ]]; then
      inp="$hw/temp1_input"
    else
      for cand in "$hw"/temp*_input; do
        if [[ -r "$cand" ]]; then
          inp="$cand"
          break
        fi
      done
    fi
  fi
  if [[ -n "$inp" && -r "$inp" ]]; then
    local raw
    raw="$(<"$inp")"
    if [[ "$raw" =~ ^[0-9]+$ ]]; then
      echo $(( (10#$raw + 500) / 1000 ))
      return 0
    fi
  fi
  return 1
}

is_gpu_sensor_name() {
  case "${1:-}" in
    amdgpu|radeon|nouveau|i915|xe) return 0 ;;
    *) return 1 ;;
  esac
}

temp=""

# 1. NVIDIA (via nvidia-smi)
if command -v nvidia-smi >/dev/null 2>&1; then
  if command -v timeout >/dev/null 2>&1; then
    out="$(timeout 2 nvidia-smi --query-gpu=temperature.gpu --format=csv,noheader,nounits 2>/dev/null | head -n1 | tr -d '[:space:]' || true)"
  else
    out="$(nvidia-smi --query-gpu=temperature.gpu --format=csv,noheader,nounits 2>/dev/null | head -n1 | tr -d '[:space:]' || true)"
  fi
  rounded="$(round_temp "$out" || true)"
  valid_temp "$rounded" && temp="$rounded"
fi

# 2. DRM device hwmon (amdgpu, radeon, nouveau, i915, xe)
if [[ -z "$temp" ]]; then
  for hw in "$DRM_DIR"/card*/device/hwmon/hwmon*; do
    [[ -r "$hw/name" ]] || continue
    if is_gpu_sensor_name "$(<"$hw/name")"; then
      t="$(read_gpu_hwmon_temp "$hw" || true)"
      if valid_temp "$t"; then
        temp="$t"
        break
      fi
    fi
  done
fi

# 3. Direct /sys/class/hwmon fallback
if [[ -z "$temp" ]]; then
  for hw in "$HWMON_DIR"/hwmon*; do
    [[ -r "$hw/name" ]] || continue
    if is_gpu_sensor_name "$(<"$hw/name")"; then
      t="$(read_gpu_hwmon_temp "$hw" || true)"
      if valid_temp "$t"; then
        temp="$t"
        break
      fi
    fi
  done
fi

# Hide cleanly if no GPU temp sensor is available
[[ -n "$temp" ]] || exit 0

C_ICON="$(theme_color cyan '#89dceb')"
C_WARN="$(theme_color red '#f38ba8')"
ICON="󰢮"

if (( temp >= 85 )); then
  printf '%%{F%s}%s%%{F-} %%{F%s}%s°C%%{F-}\n' "$C_ICON" "$ICON" "$C_WARN" "$temp"
else
  printf '%%{F%s}%s%%{F-} %s°C\n' "$C_ICON" "$ICON" "$temp"
fi
