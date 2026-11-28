#!/bin/bash
set -euo pipefail

STATE_DIR="${XDG_STATE_HOME:-$HOME/.local/state}/omarchy"
FAN_STATE_FILE="$STATE_DIR/fan-control-mode"
ANIME_DIR="$STATE_DIR/anime-matrix"
ANIME_STATE_FILE="$ANIME_DIR/mode"
ANIME_AUTO_FILE="$ANIME_DIR/auto_optimize"

mkdir -p "$STATE_DIR"

# Optimized fan curves:
# - COOL_CURVE: Constant gentle baseline airflow (25%) at idle to eliminate thermal pulsing, assertive scaling under load
# - SILENT_CURVE: 0 RPM dead-silent idle up to 55°C, starting above motor stall speed (20%) at 60°C
# - TURBO_CURVE: Maximum cooling power for sustained heavy workloads
COOL_CURVE="20c:25%,50c:35%,55c:45%,60c:60%,70c:75%,75c:85%,80c:95%,90c:100%"
SILENT_CURVE="20c:0%,55c:0%,60c:20%,65c:30%,70c:45%,75c:60%,80c:75%,90c:90%"
TURBO_CURVE="20c:50%,40c:70%,50c:85%,60c:100%,70c:100%,80c:100%,85c:100%,90c:100%"

BOOST_PATH="/sys/devices/system/cpu/cpufreq/boost"
PLATFORM_PROFILE="/sys/firmware/acpi/platform_profile"

# AniMe Matrix is an ASUS USB HID device (vendor 0b05, product 193b).
# This is the single product ID used across all AniMe Matrix models
# (GA401, GA402, GU604, G635L, G835L).
# Cache the result for the lifetime of this script invocation.
_ANIME_AVAILABLE=""
has_anime_matrix() {
  if [[ -z "$_ANIME_AVAILABLE" ]]; then
    if lsusb 2>/dev/null | grep -q '0b05:193b'; then
      _ANIME_AVAILABLE="yes"
    else
      _ANIME_AVAILABLE="no"
    fi
  fi
  [[ "$_ANIME_AVAILABLE" == "yes" ]]
}

get_fan_mode() {
  if [[ -f "$FAN_STATE_FILE" ]]; then
    cat "$FAN_STATE_FILE" 2>/dev/null || echo "default"
  else
    echo "default"
  fi
}

get_anime_mode() {
  local mode="off"
  if [[ -r "$ANIME_STATE_FILE" ]]; then
    IFS= read -r mode < "$ANIME_STATE_FILE" || true
  fi
  case "$mode" in
    off|static|animated) echo "$mode" ;;
    *) echo "off" ;;
  esac
}

get_anime_auto() {
  local auto_val="false"
  if [[ -r "$ANIME_AUTO_FILE" ]]; then
    IFS= read -r auto_val < "$ANIME_AUTO_FILE" || true
  fi
  if [[ "$auto_val" == "true" || "$auto_val" == "1" ]]; then
    echo "true"
  else
    echo "false"
  fi
}

get_profile_name() {
  local raw
  if [[ -r "$PLATFORM_PROFILE" ]]; then
    raw=$(cat "$PLATFORM_PROFILE" 2>/dev/null || echo "quiet")
  else
    raw=$(powerprofilesctl get 2>/dev/null || echo "quiet")
  fi
  
  case "$raw" in
    quiet|power-saver) echo "Quiet" ;;
    performance) echo "Performance" ;;
    *) echo "Balanced" ;;
  esac
}

get_status() {
  local boost cpu_temp gpu_temp cpu_rpm gpu_rpm fan_mode profile gpu_mode gpu_pwr anime_mode anime_auto sensors_out
  local has_anime="false" has_asusctl="false"
  
  boost=$(cat "$BOOST_PATH" 2>/dev/null || echo "0")
  
  sensors_out=$(sensors 2>/dev/null || true)
  cpu_temp=$(echo "$sensors_out" | grep -m1 -E 'Tctl|Package id 0' | awk '{print $2}' | tr -d '+' || echo 'N/A')
  gpu_temp=$(echo "$sensors_out" | grep -m1 -E 'edge|junction' | awk '{print $2}' | tr -d '+' || echo 'N/A')
  cpu_rpm=$(echo "$sensors_out" | grep -m1 'cpu_fan:' | awk '{print $2}' || echo '0')
  gpu_rpm=$(echo "$sensors_out" | grep -m1 'gpu_fan:' | awk '{print $2}' || echo '0')
  
  profile=$(get_profile_name)
  fan_mode=$(get_fan_mode)
  
  local dgpu_path
  if command -v supergfxctl >/dev/null 2>&1; then
    local sgfx
    sgfx=$(supergfxctl -g 2>/dev/null || echo "")
    if [[ -n "$sgfx" ]]; then
      gpu_mode="$sgfx"
    else
      gpu_mode="Integrated"
    fi
  else
    dgpu_path=$(find /sys/bus/pci/devices/*/class -exec grep -lE '0x030200|0x030000' {} + 2>/dev/null | tail -1 | sed 's|/class$||' || true)
    if [[ -n "$dgpu_path" && -d "$dgpu_path" ]]; then
      gpu_mode="Hybrid"
    else
      gpu_mode="Integrated"
    fi
  fi

  # Detect dGPU power status
  local dgpu_pwr_file
  dgpu_pwr_file=$(find /sys/bus/pci/devices/*/vendor -exec grep -l '0x10de' {} + 2>/dev/null | head -1 | sed 's|/vendor$|/power/runtime_status|' || true)
  if [[ -n "$dgpu_pwr_file" && -r "$dgpu_pwr_file" ]]; then
    gpu_pwr=$(cat "$dgpu_pwr_file" 2>/dev/null || echo "active")
  elif [[ "$gpu_mode" == "Integrated" ]]; then
    gpu_pwr="off"
  else
    gpu_pwr="active"
  fi
  
  # Detect optional hardware/tools
  if has_anime_matrix; then
    has_anime="true"
    anime_mode=$(get_anime_mode)
    anime_auto=$(get_anime_auto)
  else
    anime_mode="off"
    anime_auto="false"
  fi

  if command -v asusctl >/dev/null 2>&1; then
    has_asusctl="true"
  fi
  
  # Format: boost|cpu_temp|gpu_temp|cpu_rpm|gpu_rpm|fan_mode|profile|gpu_mode|gpu_pwr|anime_mode|anime_auto|has_anime|has_asusctl
  printf '%s|%s|%s|%s|%s|%s|%s|%s|%s|%s|%s|%s|%s\n' \
    "$boost" "$cpu_temp" "$gpu_temp" "$cpu_rpm" "$gpu_rpm" "$fan_mode" "$profile" "$gpu_mode" "$gpu_pwr" "$anime_mode" "$anime_auto" "$has_anime" "$has_asusctl"
}

set_boost() {
  local target="$1"
  if [[ ! -w "$BOOST_PATH" ]]; then
    echo "[rog-hub] Warning: $BOOST_PATH is not writable (need root or polkit rule)" >&2
    return 1
  fi
  if [[ "$target" == "on" || "$target" == "1" ]]; then
    echo 1 > "$BOOST_PATH" 2>/dev/null
  else
    echo 0 > "$BOOST_PATH" 2>/dev/null
  fi
  # Verify the write succeeded
  local actual
  actual=$(cat "$BOOST_PATH" 2>/dev/null || echo "")
  local label
  if [[ "$actual" == "1" ]]; then
    label="CPU Boost ENABLED"
  else
    label="CPU Boost DISABLED"
  fi
  if command -v omarchy-notification-send >/dev/null 2>&1; then
    omarchy-notification-send -g 󰓅 "ROG Hub" "$label" -t 2000 >/dev/null 2>&1 || true
  fi
}

set_fan_curve() {
  if ! command -v asusctl >/dev/null 2>&1; then
    echo "[rog-hub] asusctl not found — cannot set fan curve" >&2
    return 1
  fi
  local target_mode="$1"
  local profile="${2:-$(get_profile_name)}"
  
  case "$target_mode" in
    cool|aggressive)
      asusctl fan-curve --mod-profile "$profile" --fan cpu --data "$COOL_CURVE" --enable-fan-curve true >/dev/null 2>&1 || true
      asusctl fan-curve --mod-profile "$profile" --fan gpu --data "$COOL_CURVE" --enable-fan-curve true >/dev/null 2>&1 || true
      asusctl fan-curve --mod-profile "$profile" --enable-fan-curves true >/dev/null 2>&1 || true
      echo "cool" > "$FAN_STATE_FILE"
      if command -v omarchy-notification-send >/dev/null 2>&1; then
        omarchy-notification-send -g 󰈐 "ROG Hub" "Aggressive cooling active ($profile)" -t 2000 >/dev/null 2>&1 || true
      fi
      ;;
    silent|quiet)
      asusctl fan-curve --mod-profile "$profile" --fan cpu --data "$SILENT_CURVE" --enable-fan-curve true >/dev/null 2>&1 || true
      asusctl fan-curve --mod-profile "$profile" --fan gpu --data "$SILENT_CURVE" --enable-fan-curve true >/dev/null 2>&1 || true
      asusctl fan-curve --mod-profile "$profile" --enable-fan-curves true >/dev/null 2>&1 || true
      echo "silent" > "$FAN_STATE_FILE"
      if command -v omarchy-notification-send >/dev/null 2>&1; then
        omarchy-notification-send -g 󰈐 "ROG Hub" "Silent fan curve active ($profile)" -t 2000 >/dev/null 2>&1 || true
      fi
      ;;
    turbo|max)
      asusctl fan-curve --mod-profile "$profile" --fan cpu --data "$TURBO_CURVE" --enable-fan-curve true >/dev/null 2>&1 || true
      asusctl fan-curve --mod-profile "$profile" --fan gpu --data "$TURBO_CURVE" --enable-fan-curve true >/dev/null 2>&1 || true
      asusctl fan-curve --mod-profile "$profile" --enable-fan-curves true >/dev/null 2>&1 || true
      echo "turbo" > "$FAN_STATE_FILE"
      if command -v omarchy-notification-send >/dev/null 2>&1; then
        omarchy-notification-send -g 󰈐 "ROG Hub" "Turbo 100% fan curve active ($profile)" -t 2000 >/dev/null 2>&1 || true
      fi
      ;;
    default|stock)
      for p in Quiet Balanced Performance; do
        asusctl fan-curve --mod-profile "$p" --enable-fan-curves false >/dev/null 2>&1 || true
      done
      asusctl fan-curve --default >/dev/null 2>&1 || true
      echo "default" > "$FAN_STATE_FILE"
      if command -v omarchy-notification-send >/dev/null 2>&1; then
        omarchy-notification-send -g 󰈐 "ROG Hub" "Fan curves reset to ASUS factory defaults" -t 2000 >/dev/null 2>&1 || true
      fi
      ;;
  esac
}

set_profile() {
  local raw="$1"
  local name="Quiet"
  local pp_name="power-saver"
  case "${raw,,}" in
    performance|perf)
      name="Performance"
      pp_name="performance"
      ;;
    balanced)
      name="Balanced"
      pp_name="balanced"
      ;;
    quiet|power-saver|*)
      name="Quiet"
      pp_name="power-saver"
      ;;
  esac

  if command -v asusctl >/dev/null 2>&1; then
    asusctl profile set "$name" >/dev/null 2>&1 || true
  fi
  if command -v powerprofilesctl >/dev/null 2>&1; then
    powerprofilesctl set "$pp_name" >/dev/null 2>&1 || true
  fi
  
  local fan_mode
  fan_mode=$(get_fan_mode)
  if [[ "$fan_mode" != "default" ]]; then
    set_fan_curve "$fan_mode" "$name"
  fi
  
  if command -v omarchy-notification-send >/dev/null 2>&1; then
    omarchy-notification-send -g 󱐋 "ROG Hub" "Power profile set to $name" -t 2000 >/dev/null 2>&1 || true
  fi
}

set_anime() {
  if ! has_anime_matrix; then
    echo "[rog-hub] AniMe Matrix hardware not detected — skipping" >&2
    return 1
  fi
  local mode="$1"
  mkdir -p "$ANIME_DIR"
  echo "$mode" > "$ANIME_STATE_FILE"
  systemctl --user stop omarchy-anime-matrix-static.service omarchy-anime-matrix-animated.service 2>/dev/null || true
  case "$mode" in
    static) systemctl --user start omarchy-anime-matrix-static.service 2>/dev/null || true ;;
    animated) systemctl --user start omarchy-anime-matrix-animated.service 2>/dev/null || true ;;
    off) asusctl anime --enable-display false 2>/dev/null || true ;;
  esac
  if command -v omarchy-notification-send >/dev/null 2>&1; then
    omarchy-notification-send -g 󰌶 "ROG Hub" "AniMe Matrix: $mode" -t 2000 >/dev/null 2>&1 || true
  fi
}

set_anime_auto() {
  if ! has_anime_matrix; then
    return 1
  fi
  local val="$1"
  mkdir -p "$ANIME_DIR"
  echo "$val" > "$ANIME_AUTO_FILE"
}

monitor_anime() {
  if ! has_anime_matrix; then
    echo "[rog-hub] AniMe Matrix hardware not detected — monitor exiting" >&2
    exit 0
  fi

  local last_ac_state=""
  local last_mode=""

  while true; do
    local auto_val
    auto_val=$(get_anime_auto)

    if [[ "$auto_val" == "true" ]]; then
      local ac_online=0
      local f
      for f in /sys/class/power_supply/*/online; do
        if [[ -r "$f" ]]; then
          local t="${f%/*}/type"
          local ptype
          ptype=$(cat "$t" 2>/dev/null || echo "Mains")
          if [[ "$ptype" == "Mains" ]]; then
            local val
            val=$(cat "$f" 2>/dev/null || echo "0")
            if [[ "$val" == "1" ]]; then
              ac_online=1
              break
            fi
          fi
        fi
      done

      local current_mode
      current_mode=$(get_anime_mode)

      if [[ "$ac_online" == "0" ]]; then
        if [[ "$last_ac_state" != "battery" ]]; then
          systemctl --user stop omarchy-anime-matrix-static.service omarchy-anime-matrix-animated.service 2>/dev/null || true
          if command -v asusctl >/dev/null 2>&1; then
            asusctl anime --enable-display false 2>/dev/null || true
          fi
          last_ac_state="battery"
        fi
      else
        if [[ "$last_ac_state" != "ac" || "$last_mode" != "$current_mode" ]]; then
          if [[ "$current_mode" != "off" ]]; then
            systemctl --user stop omarchy-anime-matrix-static.service omarchy-anime-matrix-animated.service 2>/dev/null || true
            case "$current_mode" in
              static) systemctl --user start omarchy-anime-matrix-static.service 2>/dev/null || true ;;
              animated) systemctl --user start omarchy-anime-matrix-animated.service 2>/dev/null || true ;;
            esac
          fi
          last_ac_state="ac"
          last_mode="$current_mode"
        fi
      fi
    fi

    sleep 5
  done
}

cmd="${1:-status}"

case "$cmd" in
  status)
    get_status
    ;;
  set-boost)
    set_boost "${2:-off}"
    ;;
  set-fan-curve)
    set_fan_curve "${2:-cool}" "${3:-}"
    ;;
  set-profile)
    set_profile "${2:-Quiet}"
    ;;
  set-anime)
    set_anime "${2:-animated}"
    ;;
  set-anime-auto)
    set_anime_auto "${2:-true}"
    ;;
  monitor)
    monitor_anime
    ;;
  *)
    echo "Usage: controller.sh [status|set-boost on/off|set-fan-curve cool/silent/turbo/default|set-profile Quiet/Balanced/Performance|set-anime off/static/animated|set-anime-auto true/false|monitor]" >&2
    exit 1
    ;;
esac
