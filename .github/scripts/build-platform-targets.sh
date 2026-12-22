#!/usr/bin/env bash
# Build this machine's flake outputs, so CI can push them to the binary cache.
# Run it from the repository root of a disposable CI checkout. It creates local
# accounts for the hosts and can stage a generated host.
set -euo pipefail

# Build one output without leaving a result link.
# Arguments:
#   $1: Flake installable.
# Outputs:
#   Progress to stdout.
build_target() {
  local target="$1"

  echo "==> Building ${target}"
  nix build --no-link "$target"
}

# List the hosts configured for this platform.
# Globals:
#   HOSTS_DIR: Directory with one subdirectory per host. It can be missing.
#   hosts: Set to the host names.
read_hosts() {
  local path

  hosts=()
  for path in "$HOSTS_DIR"/*; do
    [ -d "$path" ] || continue
    hosts+=("$(basename "$path")")
  done
}

# Read one field of a host's user.nix.
# Arguments:
#   $1: Host directory.
#   $2: Field name.
# Outputs:
#   The field's value.
# Returns:
#   Non-zero if the file or field is missing.
read_user_field() {
  local host_dir="$1"
  local field="$2"
  local user_file="$PWD/$host_dir/user.nix"

  [ -f "$user_file" ] || return 1

  nix eval --impure --raw --expr \
    "let user = import (builtins.toPath \"$user_file\"); in user.${field}"
}

# Create a Linux account unless it exists.
# Arguments:
#   $1: Username.
#   $2: Full name.
ensure_linux_user() {
  local username="$1"
  local fullname="$2"

  if id -u "$username" > /dev/null 2>&1; then
    return 0
  fi

  sudo useradd --create-home --comment "$fullname" --shell /bin/bash "$username"
}

# Create a macOS account unless it exists.
# Arguments:
#   $1: Username.
#   $2: Full name.
ensure_darwin_user() {
  local username="$1"
  local fullname="$2"
  local next_uid

  if id -u "$username" > /dev/null 2>&1; then
    return 0
  fi

  next_uid="$(dscl . -list /Users UniqueID | awk 'BEGIN { max = 500 } { if ($2 > max) max = $2 } END { print max + 1 }')"

  sudo dscl . -create "/Users/$username"
  sudo dscl . -create "/Users/$username" UserShell /bin/zsh
  sudo dscl . -create "/Users/$username" RealName "$fullname"
  sudo dscl . -create "/Users/$username" UniqueID "$next_uid"
  sudo dscl . -create "/Users/$username" PrimaryGroupID 20
  sudo dscl . -create "/Users/$username" NFSHomeDirectory "/Users/$username"
  sudo createhomedir -c -u "$username" > /dev/null 2>&1 || true
}

# Create the account a host is configured for, if its user.nix names one.
# Globals:
#   OS, HOSTS_DIR
# Arguments:
#   $1: Host name.
prepare_host_user() {
  local host_dir="$HOSTS_DIR/$1"
  local username fullname

  username="$(read_user_field "$host_dir" username 2> /dev/null || true)"
  fullname="$(read_user_field "$host_dir" fullname 2> /dev/null || true)"

  if [ -n "$username" ]; then
    "ensure_${OS}_user" "$username" "${fullname:-$username}"
  fi
}

# Stage a template host so an empty platform still exercises the cache build.
# Globals:
#   SYSTEM, OS, HOSTS_DIR
#   CACHE_REFRESH_FULLNAME, CACHE_REFRESH_EMAIL, CACHE_REFRESH_GITHUB_USERNAME
#   hosts: Set to the generated host name.
# Outputs:
#   Progress to stdout.
generate_host() {
  local hostname="cache-refresh-${SYSTEM//_/-}"
  local host_dir="$HOSTS_DIR/$hostname"

  echo "No hosts found for ${SYSTEM}; generating ${hostname}"
  mkdir -p "$host_dir"
  cp -R "templates/${OS}/." "$host_dir/"

  cat > "$host_dir/user.nix" << EOF
{
  username = "$(whoami)";
  fullname = "${CACHE_REFRESH_FULLNAME:-CI User}";
  useremail = "${CACHE_REFRESH_EMAIL:-ci@localhost}";
  githubUsername = "${CACHE_REFRESH_GITHUB_USERNAME:-RobertDeRose}";
}
EOF

  # Flakes only see tracked or staged files.
  git add "$host_dir"
  hosts=("$hostname")
}

SYSTEM="$(bash ./bootstrap.sh --print-platform)"
OS="${SYSTEM#*-}"
case "$OS" in
  darwin) HOSTS_DIR="hosts/$SYSTEM" ;;
  linux) HOSTS_DIR="systems/$SYSTEM" ;;
esac
echo "Refreshing cache targets for $SYSTEM"

read_hosts
if [ "${#hosts[@]}" -eq 0 ]; then
  generate_host
fi

for host in "${hosts[@]}"; do
  prepare_host_user "$host"
  case "$OS" in
    darwin)
      build_target ".#darwinConfigurations.\"${host}\".system"
      ;;
    linux)
      build_target ".#systemConfigs.\"${host}\""
      build_target ".#homeConfigurations.\"${host}\".activationPackage"
      ;;
  esac
done
