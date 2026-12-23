#!/usr/bin/env bash
# Helpers shared by the mise tasks and activation scripts. Source from Bash.
# nix:deploy also sends this file to its target, so loading it must not need
# the repository. A new Mac only has Bash 3.2, and jq is not installed yet.

# shellcheck disable=SC2034 # The scripts that source this file read it.
NIX_FLAGS=(--extra-experimental-features "nix-command flakes")

# Run a command as root, using sudo only when needed.
# Arguments:
#   Command and its arguments.
# Returns:
#   The command's status.
as_root() {
  if [[ $(id -u) == 0 ]]; then
    "$@"
  else
    sudo "$@"
  fi
}

# Quote text as one word for any POSIX shell. An SSH target's login shell might
# not understand the Bash-only quoting that printf %q can produce.
# Arguments:
#   $1: Text to quote.
# Outputs:
#   The quoted text.
shell_quote() {
  printf "'"
  printf '%s' "$1" | sed "s/'/'\\\\''/g"
  printf "'"
}

# ---------------------------------------------------------------------------
# Validation
# ---------------------------------------------------------------------------

# Check that a host name is a single DNS label.
# Arguments:
#   $1: Host name.
# Returns:
#   Non-zero if it is not valid.
valid_hostname() {
  [[ $1 =~ ^[A-Za-z0-9]([A-Za-z0-9-]{0,61}[A-Za-z0-9])?$ ]]
}

# Check the account name that a host configuration manages.
# modules/linux/system.nix enforces the same rule for Linux.
# Arguments:
#   $1: OS class, darwin or linux.
#   $2: Account name.
# Outputs:
#   The problem to stderr.
# Returns:
#   Non-zero if the name is not valid.
validate_username() {
  local pattern='^[a-z_][a-z0-9_-]*$'
  # macOS short names may contain uppercase letters and dots.
  [[ $1 == linux ]] || pattern='^[A-Za-z_][A-Za-z0-9_.-]*$'
  if [[ $2 == root ]]; then
    echo "ERROR: The managed account can't be the reserved user 'root'." >&2
    return 1
  fi
  if ! [[ $2 =~ $pattern ]]; then
    echo "ERROR: Invalid $1 username '$2'." >&2
    return 1
  fi
}

# Check a GitHub username. modules/linux/system.nix enforces the same rule.
# Arguments:
#   $1: GitHub username.
# Outputs:
#   The problem to stderr.
# Returns:
#   Non-zero if the name is not valid.
validate_github_username() {
  if ! [[ $1 =~ ^[A-Za-z0-9]([A-Za-z0-9-]{0,37}[A-Za-z0-9])?$ ]]; then
    echo "ERROR: Invalid GitHub username '$1'." >&2
    echo "       Use 1-39 alphanumeric or hyphen characters, without a hyphen at either end." >&2
    return 1
  fi
}

# ---------------------------------------------------------------------------
# Nix setup
# ---------------------------------------------------------------------------

# Add the Nix installer's profile to this shell's environment.
# Globals:
#   PATH and the NIX_* variables: Set by the profile script.
# Outputs:
#   An error to stderr if the profile is missing.
# Returns:
#   Non-zero if the profile is missing.
load_nix_profile() {
  local profile=/nix/var/nix/profiles/default/etc/profile.d/nix-daemon.sh
  # With errexit, Bash 3.2 exits on a missing file even if the caller handles it.
  if [[ ! -r $profile ]]; then
    echo "ERROR: The Nix profile script $profile is missing." >&2
    return 1
  fi
  # The profile script reads variables that might be unset.
  set +u
  # shellcheck disable=SC1090 # Only exists once Nix is installed.
  source "$profile"
  set -u
}

# Explain how to recover from an installation that the installer won't repeat.
# Outputs:
#   The error to stderr. It names the machine, which can be a deployment target.
report_broken_nix() {
  echo "ERROR: Nix is installed but does not work on '$(uname -n)'." >&2
  echo '       If its installation was interrupted, run "sudo /nix/nix-installer uninstall" there and try again.' >&2
}

# Give the Nix daemon about 30 seconds to answer. A stopped daemon leaves its
# socket behind, so the socket's existence proves nothing. Needs nix on PATH.
# Outputs:
#   An error to stderr on timeout.
# Returns:
#   Non-zero on timeout.
wait_for_nix_daemon() {
  local error deadline=$((SECONDS + 30))
  # A stuck daemon accepts the connection but never replies, so an alarm ends the
  # ping. macOS has no timeout command. A target's own Nix can be too old for the
  # newer name, "store info".
  until error="$(perl -e 'alarm 5; exec @ARGV or die "$!\n"' nix "${NIX_FLAGS[@]}" store ping --store daemon 2>&1)"; do
    if ((SECONDS >= deadline)); then
      echo "ERROR: The Nix daemon did not answer within 30 seconds: ${error:-no reply}" >&2
      return 1
    fi
    sleep 1
  done
}

# Restart the Nix daemon to apply changes to its configuration.
# Returns:
#   Non-zero if the restart fails or the daemon does not answer.
restart_nix_daemon() {
  if [[ $(uname -s) == Darwin ]]; then
    as_root launchctl kickstart -k system/org.nixos.nix-daemon || return
  else
    # The service creates its socket itself on hosts without a socket unit.
    as_root systemctl restart nix-daemon.service || return
  fi
  wait_for_nix_daemon
}

# Run system-manager's CLI with the binary caches this machine is configured to
# use. The CLI adds its own cache to every nix command, and only setting both
# lists outright removes it.
# Arguments:
#   $1: Path of the CLI.
#   Remaining arguments: its arguments, including the subcommand.
# Returns:
#   The CLI's status, or non-zero if the settings can't be read.
run_system_manager() {
  local substituters keys
  substituters="$(nix config show "${NIX_FLAGS[@]}" substituters)" || return
  keys="$(nix config show "${NIX_FLAGS[@]}" trusted-public-keys)" || return
  "$@" --nix-option substituters "$substituters" --nix-option trusted-public-keys "$keys"
}

# Let Nix download GitHub inputs with a token to avoid the anonymous rate limit.
# Prefers GITHUB_TOKEN and falls back to the gh CLI's login.
# Globals:
#   GITHUB_TOKEN: Set and exported from gh if empty.
#   NIX_CONFIG: Extended and exported if there is a token.
export_github_token() {
  local token
  if [[ -z ${GITHUB_TOKEN:-} ]] && token="$(mise x gh -- gh auth token 2> /dev/null)"; then
    export GITHUB_TOKEN="$token"
  fi
  if [[ -n ${GITHUB_TOKEN:-} ]]; then
    export NIX_CONFIG="${NIX_CONFIG:-}"$'\n'"access-tokens = github.com=${GITHUB_TOKEN}"
  fi
}

# Read one list from the shared binary cache settings, from the repository root.
# Arguments:
#   $1: Key in modules/common/cache.json.
# Outputs:
#   The list's items, separated by spaces.
cache_list() {
  tr -d '\n' < modules/common/cache.json |
    sed -n "s/.*\"$1\"[[:space:]]*:[[:space:]]*\[\([^]]*\)\].*/\1/p" |
    tr -d '"[:space:]' | tr ',' ' '
}

# Write the shared binary cache settings as nix.conf lines, for machines that
# this configuration does not manage yet. Run from the repository root.
# Outputs:
#   The lines, or an error to stderr.
# Returns:
#   Non-zero if the settings can't be read.
cache_nix_conf() {
  local substituters keys
  substituters="$(cache_list substituters)"
  keys="$(cache_list trustedPublicKeys)"
  if [[ -z $substituters || -z $keys ]]; then
    echo "ERROR: Could not read the cache settings in modules/common/cache.json." >&2
    return 1
  fi
  printf 'extra-substituters = %s\nextra-trusted-public-keys = %s\n' "$substituters" "$keys"
}

# Append a line to /etc/nix/nix.conf. The extra-* settings add up when
# repeated, so extending a list never needs a change to an existing line.
# Arguments:
#   $1: Line to add.
# Outputs:
#   The problem to stderr.
# Returns:
#   Non-zero if the file can't be changed or belongs to a managed system.
append_nix_conf() {
  local conf=/etc/nix/nix.conf line="$1"
  if [[ -L $conf ]]; then
    echo "ERROR: $conf is managed by the system configuration. Change it there instead." >&2
    return 1
  fi
  as_root mkdir -p /etc/nix || return
  as_root touch "$conf" || return
  # Don't continue a last line that has no newline.
  [[ -z $(tail -c 1 "$conf") ]] || line=$'\n'"$line"
  printf '%s\n' "$line" | as_root tee -a "$conf" > /dev/null
}

# Check whether /etc/nix/nix.conf trusts a user, reading it like Nix does:
# trusted-users replaces the earlier users and extra-trusted-users adds more.
# Arguments:
#   $1: Account name.
# Returns:
#   Zero if the file trusts the user.
nix_trusts_user() {
  awk -v user="$1" '
    { sub(/#.*/, "") }
    $1 == "trusted-users" { trusted = 0 }
    $1 ~ /^(extra-)?trusted-users$/ { for (i = 3; i <= NF; i++) if ($i == user) trusted = 1 }
    END { exit !trusted }
  ' /etc/nix/nix.conf 2> /dev/null
}

# Make sure that /etc/nix/nix.conf trusts a user.
# Restart the daemon afterwards to apply the change.
# Arguments:
#   $1: Account name.
# Outputs:
#   The problem to stderr.
# Returns:
#   Non-zero if the user can't be added.
trust_nix_user() {
  nix_trusts_user "$1" || append_nix_conf "extra-trusted-users = $1"
}

# ---------------------------------------------------------------------------
# Host configurations
# ---------------------------------------------------------------------------

# Find the flake output that builds a host's system on this OS.
# Arguments:
#   $1: Host name.
# Outputs:
#   The attribute path.
system_attribute() {
  if [[ $(uname -s) == Darwin ]]; then
    printf 'darwinConfigurations.%s.system\n' "$1"
  else
    printf 'systemConfigs.%s\n' "$1"
  fi
}

# Find the system profile that holds this machine's generations.
# Outputs:
#   The profile path, or an error to stderr.
# Returns:
#   Non-zero if no system has been activated.
system_profile() {
  local profile
  for profile in system-manager-profiles/system-manager system; do
    if [[ -e /nix/var/nix/profiles/$profile ]]; then
      printf '%s\n' "/nix/var/nix/profiles/$profile"
      return
    fi
  done
  echo "ERROR: no system profile found under /nix/var/nix/profiles/" >&2
  return 1
}

# ---------------------------------------------------------------------------
# Home Manager
# ---------------------------------------------------------------------------

# Look up the account that a Linux host's Home Manager configuration manages.
# Arguments:
#   $1: Flake directory.
#   $2: Host name.
# Outputs:
#   The username and the home directory, on separate lines.
# Returns:
#   Non-zero if the configuration does not evaluate.
managed_account() {
  nix eval "${NIX_FLAGS[@]}" --raw "$1#homeConfigurations.\"$2\".config.home" \
    --apply 'home: builtins.concatStringsSep "\n" [ home.username home.homeDirectory ]'
}

# Check that an account exists on this machine with the home Nix expects.
# Arguments:
#   $1: Account name.
#   $2: Expected home directory.
# Outputs:
#   The problem to stderr.
# Returns:
#   Non-zero if the account can't be activated.
check_account() {
  local entry home
  if ! entry="$(getent passwd "$1")"; then
    echo "ERROR: Home Manager account '$1' does not exist on this system." >&2
    return 1
  fi
  IFS=: read -r _ _ _ _ _ home _ <<< "$entry"
  if [[ $home != "$2" ]]; then
    echo "ERROR: Home Manager expects '$2' for '$1', whose account home is '$home'." >&2
    return 1
  fi
}

# Activate a built Home Manager generation on this machine, as its account.
# Arguments:
#   $1: Account name.
#   $2: Home directory.
#   $3: Activation script in the Nix store.
# Returns:
#   Non-zero if the account is not usable or activation fails.
activate_home() {
  local user="$1" home="$2" group activation
  check_account "$user" "$home" || return
  group="$(id -gn "$user")" || return
  # Activation gives up if the account has no Nix profile directory at all.
  as_root install -d -m755 -o "$user" -g "$group" "/nix/var/nix/profiles/per-user/$user" || return

  activation=(env USER="$user" HOME="$home" HOME_MANAGER_BACKUP_EXT=hm_bak
    PATH="/nix/var/nix/profiles/default/bin:/run/current-system/sw/bin:$PATH" "$3")
  if [[ $(id -un) == "$user" ]]; then
    "${activation[@]}"
  elif [[ $(id -u) == 0 ]]; then
    # A minimal root login might not have sudo.
    runuser -u "$user" -- "${activation[@]}"
  else
    sudo -u "$user" "${activation[@]}"
  fi
}
