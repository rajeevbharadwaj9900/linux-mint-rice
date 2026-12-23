#!/usr/bin/env bash
set -u

HWMON_DIR="${HWMON_DIR:-/sys/class/hwmon}"
THERMAL_DIR="${THERMAL_DIR:-/sys/class/thermal}"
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

valid_temp() {
  local t="${1:-}"
  [[ "$t" =~ ^[0-9]+$ ]] && (( t > 0 && t <= 150 ))
}

read_hwmon_temp() {
  local hw="$1" inp="" lbl="" cand=""
  for lbl in "$hw"/temp*_label; do
    [[ -r "$lbl" ]] || continue
    local lname
    lname="$(<"$lbl")"
    if [[ "$lname" =~ ^(Tctl|Tdie|Package\ id\ 0|CPU|cpu) ]]; then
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

temp=""

# 1. Preferred hwmon CPU sensors
for sensor in k10temp zenpower coretemp cpu_thermal thinkpad; do
  for hw in "$HWMON_DIR"/hwmon*; do
    [[ -r "$hw/name" ]] || continue
    if [[ "$(<"$hw/name")" == "$sensor" ]]; then
      t="$(read_hwmon_temp "$hw" || true)"
      if valid_temp "$t"; then
        temp="$t"
        break 2
      fi
    fi
  done
done

# 2. Fallback to lm-sensors
if [[ -z "$temp" ]] && command -v sensors >/dev/null 2>&1; then
  t="$(sensors 2>/dev/null | awk '
    /^(Package id 0:|Tctl:|Tdie:|CPU:)/ {
      for (i=1; i<=NF; i++) {
        if ($i ~ /^\+?[0-9]+(\.[0-9]+)?°C$/) {
          gsub(/[+°C]/, "", $i)
          printf "%.0f\n", $i
          exit
        }
      }
    }
  ' || true)"
  valid_temp "$t" && temp="$t"
fi

# 3. Fallback to thermal_zone sysfs
if [[ -z "$temp" ]]; then
  for ztype in x86_pkg_temp cpu-thermal acpitz; do
    for tz in "$THERMAL_DIR"/thermal_zone*; do
      [[ -r "$tz/type" && -r "$tz/temp" ]] || continue
      if [[ "$(<"$tz/type")" == "$ztype" ]]; then
        raw="$(<"$tz/temp")"
        if [[ "$raw" =~ ^[0-9]+$ ]]; then
          t=$(( (10#$raw + 500) / 1000 ))
          if valid_temp "$t"; then
            temp="$t"
            break 2
          fi
        fi
      fi
    done
  done
fi

# Hide cleanly if no CPU temp sensor is available
[[ -n "$temp" ]] || exit 0

C_ICON="$(theme_color peach '#fab387')"
C_WARN="$(theme_color red '#f38ba8')"
ICON=""

if (( temp >= 80 )); then
  printf '%%{F%s}%s%%{F-} %%{F%s}%s°C%%{F-}\n' "$C_ICON" "$ICON" "$C_WARN" "$temp"
else
  printf '%%{F%s}%s%%{F-} %s°C\n' "$C_ICON" "$ICON" "$temp"
fi
