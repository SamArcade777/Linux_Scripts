#!/usr/bin/env bash
set -euo pipefail

# Script version 0.1
# This script was made by Samarth Gautam.


# ============================================================
# Interactive Ubuntu Setup Wizard
# ------------------------------------------------------------
# Features:
#   1) Add one or more users with sudo privileges
#   2) Optional hostname change (with safety checks)
#   3) Optional timezone/region change
#   4) Optional default editor change to vim
#   5) Optional manual date/time set
#   6) Optional NTP + clock sync enable
# ============================================================

# -------------------------
# Root check
# -------------------------
if [[ "$EUID" -ne 0 ]]; then
  echo "Please run this script as root (use sudo)."
  exit 1
fi

# -------------------------
# Helper: ask yes/no
# Returns 0 for yes, 1 for no
# -------------------------
ask_yes_no() {
  local question="$1"
  local answer

  while true; do
    read -r -p "$question (yes/no): " answer
    case "${answer,,}" in
      y|yes) return 0 ;;
      n|no)  return 1 ;;
      *)     echo "Please type 'yes' or 'no'." ;;
    esac
  done
}

# -------------------------
# Helper: basic username validation
# -------------------------
is_valid_username() {
  local username="$1"
  [[ "$username" =~ ^[a-z_][a-z0-9_-]*[$]?$ ]]
}

# -------------------------
# Add user and grant sudo
# -------------------------
add_user_with_sudo() {
  local username="$1"

  if id "$username" &>/dev/null; then
    echo "User '$username' already exists. Skipping creation."
  else
    echo "Creating user '$username'..."
    adduser "$username"
  fi

  echo "Granting sudo privileges to '$username'..."
  usermod -aG sudo "$username"
  echo "'$username' now has sudo privileges."
}

# -------------------------
# Hostname change
# -------------------------
handle_hostname_change() {
  local current_hostname new_hostname

  current_hostname="$(hostnamectl --static status 2>/dev/null || hostname)"
  echo
  echo "Current hostname: $current_hostname"

  if ! ask_yes_no "Do you want to change the hostname?"; then
    echo "Skipping hostname change."
    return
  fi

  read -r -p "Enter new hostname: " new_hostname

  if [[ -z "${new_hostname// }" ]]; then
    echo "Empty hostname. Skipping."
    return
  fi

  if [[ "$new_hostname" == "$current_hostname" ]]; then
    echo "Hostname is already '$new_hostname'. No change needed."
    return
  fi

  echo "Changing hostname to '$new_hostname'..."
  hostnamectl set-hostname "$new_hostname"

  # Keep /etc/hosts aligned (Ubuntu convention)
  if grep -qE '^127\.0\.1\.1\s+' /etc/hosts; then
    sed -i "s/^127\.0\.1\.1\s\+.*/127.0.1.1\t${new_hostname}/" /etc/hosts
  else
    echo -e "127.0.1.1\t${new_hostname}" >> /etc/hosts
  fi

  echo "Hostname updated."
}

# -------------------------
# Timezone/region change
# -------------------------
handle_timezone_change() {
  local current_tz new_tz

  current_tz="$(timedatectl show --property=Timezone --value)"
  echo
  echo "Current timezone: $current_tz"

  if ! ask_yes_no "Do you want to change region/timezone?"; then
    echo "Skipping timezone change."
    return
  fi

  echo "Examples: America/New_York, Europe/London, Asia/Kolkata"
  read -r -p "Enter timezone: " new_tz

  if [[ -z "${new_tz// }" ]]; then
    echo "Empty timezone. Skipping."
    return
  fi

  if [[ "$new_tz" == "$current_tz" ]]; then
    echo "Timezone is already '$new_tz'."
    return
  fi

  if timedatectl list-timezones | grep -Fxq "$new_tz"; then
    timedatectl set-timezone "$new_tz"
    echo "Timezone changed to '$new_tz'."
  else
    echo "Invalid timezone: '$new_tz'. Skipping."
  fi
}

# -------------------------
# Set default editor to vim
# -------------------------
handle_editor_change() {
  echo
  if ! ask_yes_no "Do you want to set default editor to vim?"; then
    echo "Skipping editor configuration."
    return
  fi

  if ! command -v vim >/dev/null 2>&1; then
    echo "vim not found. Installing..."
    apt-get update
    apt-get install -y vim
  fi

  update-alternatives --set editor /usr/bin/vim.basic 2>/dev/null || true

  cat >/etc/profile.d/default-editor.sh <<'EOF'
export EDITOR=vim
export VISUAL=vim
EOF
  chmod +x /etc/profile.d/default-editor.sh

  echo "Default editor set to vim."
}

# -------------------------
# Manual date/time set
# -------------------------
handle_manual_time_set() {
  local new_datetime

  echo
  if ! ask_yes_no "Do you want to set date/time manually?"; then
    echo "Skipping manual date/time update."
    return
  fi

  echo "Expected format: YYYY-MM-DD HH:MM:SS"
  read -r -p "Enter date/time: " new_datetime

  if [[ -z "${new_datetime// }" ]]; then
    echo "Empty date/time. Skipping."
    return
  fi

  timedatectl set-ntp false
  timedatectl set-time "$new_datetime"
  echo "Date/time updated to '$new_datetime'."
}

# -------------------------
# Enable NTP + sync service
# -------------------------
handle_ntp_enable() {
  echo
  if ! ask_yes_no "Do you want to enable NTP and clock synchronization?"; then
    echo "Skipping NTP setup."
    return
  fi

  timedatectl set-ntp true
  systemctl enable systemd-timesyncd >/dev/null 2>&1 || true
  systemctl restart systemd-timesyncd >/dev/null 2>&1 || true

  echo "NTP enabled and systemd-timesyncd restarted."
}

# ============================================================
# Main flow
# ============================================================
clear
echo "============================================================"
echo "          Interactive Ubuntu Setup Wizard"
echo "============================================================"

# 1) User creation loop (one-by-one with repeat question)
echo
if ask_yes_no "Do you want to add a user with sudo privileges?"; then
  while true; do
    local_user=""
    read -r -p "Enter username: " local_user

    if [[ -z "${local_user// }" ]]; then
      echo "Username cannot be empty."
      continue
    fi

    if ! is_valid_username "$local_user"; then
      echo "Invalid username. Use: lowercase letters, digits, '_' or '-'."
      continue
    fi

    add_user_with_sudo "$local_user"

    if ask_yes_no "Do you want to add another user with sudo privileges?"; then
      continue
    else
      break
    fi
  done
else
  echo "Skipping user creation."
fi

# 2..6) Other setup tasks
handle_hostname_change
handle_timezone_change
handle_editor_change
handle_manual_time_set
handle_ntp_enable

# Final status
echo
echo "============================================================"
echo " Final system time status"
echo "============================================================"
timedatectl status
echo
echo "Current hostname: $(hostnamectl --static status 2>/dev/null || hostname)"
echo "Setup complete."
