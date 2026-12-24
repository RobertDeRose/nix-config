#!/usr/bin/env bash
# Link Apple Container's own plugins and register Homebrew's Compose and krun.
# Runs as root during activation: container-plugins.sh <homebrew-prefix> <user>
#
# container-krun-runtime-setup refuses to run as root and asks for sudo itself.
# It registers the krun plugin as the user (--no-network). The network part it
# would run through sudo is repeated here as root, so the paths, ownership,
# modes and sudoers rule must match that script.
set -euo pipefail
# The setup script and the commands below expect macOS tools, not GNU ones.
PATH=/usr/bin:/bin:/usr/sbin:/sbin

name=container-krun-runtime
trusted="/Library/PrivilegedHelperTools/com.github.robertderose.$name"
sudoers="/private/etc/sudoers.d/$name-native-vmnet"
helper_files=(bin/container-krun-vmm-helper lib/libkrun.dylib lib/libkrun.provenance)
root_stage=""

# Link Container's own plugins into the prefix, where its services look for them.
# The formula tries to do this itself, but Homebrew's sandbox keeps it out of
# libexec. nix-homebrew does not create that directory in its root-owned prefix.
# Globals:
#   prefix, user
# Outputs:
#   Progress to stderr.
# Returns:
#   Nonzero if the directory or link could not be created.
link_own_plugins() {
  local link="$prefix/libexec/container"
  [[ ! -e $link ]] || return 0
  echo "linking Apple Container's own plugins..." >&2
  if [[ ! -d "$prefix/libexec" ]]; then
    install -d -o "$user" -g admin -m 0775 "$prefix/libexec" || return
  fi
  sudo --user="$user" -- ln -sfn "$prefix/opt/container/libexec/container" "$link"
}

# Link the Compose plugin unless something already occupies its place.
# Globals:
#   prefix, plugins, user
# Outputs:
#   Progress to stderr.
# Returns:
#   Nonzero if the link could not be created.
register_compose() {
  local payload="$prefix/opt/container-compose-plugin/libexec"
  local link="$plugins/compose"
  [[ -x "$payload/bin/compose" && ! -e $link && ! -L $link ]] || return 0
  echo "registering the container compose plugin..." >&2
  sudo --user="$user" -- mkdir -p "$plugins" &&
    sudo --user="$user" -- ln -s "$payload" "$link"
}

# Print the rule that lets the user run only the root-owned helper.
# Globals:
#   user, trusted
# Outputs:
#   One sudoers line to stdout.
sudoers_rule() {
  printf '%s ALL=(root) NOPASSWD: NOSETENV: %s/bin/container-krun-vmm-helper *\n' "$user" "$trusted"
}

# Print the mode a helper file is installed with.
# Arguments:
#   $1: Entry of helper_files.
# Outputs:
#   The octal mode to stdout.
helper_mode() {
  [[ $1 == bin/* ]] && echo 0755 || echo 0644
}

# Compare the installed network helper and its supporting files.
# Globals:
#   helper_files, package, trusted, sudoers, user
# Returns:
#   Zero only when the contents, owner and mode of all files and the sudoers
#   rule match.
helper_current() {
  local item
  for item in "${helper_files[@]}"; do
    cmp -s "$package/$item" "$trusted/$item" || return 1
    [[ $(stat -f '%u:%g %Mp%Lp' "$trusted/$item") == "0:0 $(helper_mode "$item")" ]] || return 1
  done
  sudoers_rule | cmp -s - "$sudoers" || return 1
  [[ $(stat -f '%u:%g %Mp%Lp' "$sudoers") == "0:0 0440" ]]
}

# Compare only the payload copied by the packaged setup command.
# Globals:
#   package, plugins, name
# Returns:
#   Zero when registration is current.
krun_plugin_current() {
  local item destination="$plugins/$name"
  [[ -d $destination && ! -L $destination ]] || return 1
  for item in ".$name" config.toml bin lib share; do
    diff -rq "$package/$item" "$destination/$item" > /dev/null 2>&1 || return 1
  done
}

# Check existing components before comparing or installing a helper file.
# A fresh install may still need to create the rest of the path. The owner and
# mode of the file itself are left to helper_current: in a trusted directory a
# wrong file can be replaced safely.
# Arguments:
#   $1: Absolute path of an expected regular file.
# Outputs:
#   The first rejected component to stderr.
# Returns:
#   Nonzero if a component is not safe for root to trust.
check_privileged_path() {
  local path="$1" current="" component info uid mode kind
  local IFS=/
  for component in ${path#/}; do
    current="$current/$component"
    if [[ ! -e $current && ! -L $current ]]; then
      return 0
    fi
    info="$(stat -f '%u %Lp %HT' "$current")"
    uid="${info%% *}"
    info="${info#* }"
    mode="${info%% *}"
    kind="${info#* }"
    if [[ $kind == "Symbolic Link" ||
      ($current != "$path" && ($uid != 0 || $((8#$mode & 8#022)) != 0)) ]]; then
      echo "untrusted privileged path: $current" >&2
      return 1
    fi
    [[ ($current != "$path" && $kind == Directory) ||
      ($current == "$path" && $kind == "Regular File") ]] || {
      echo "unexpected file type in privileged path: $current" >&2
      return 1
    }
    # shellcheck disable=SC2012 # only ls -e lists ACL entries
    if ls -lde "$current" | tail -n +2 | grep -Ev '^[[:space:]]*[0-9]+: .+ deny .+' | grep -q .; then
      echo "ACL grant on privileged path: $current" >&2
      return 1
    fi
  done
}

# Stage the network helper, libraries and sudoers rule, then move them into
# place once all of them are complete and the rule is valid.
# Globals:
#   package, trusted, sudoers, helper_files, user
#   root_stage: set while staging, so the exit trap can remove it.
# Returns:
#   Installation errors abort this script.
install_helper() {
  local item
  install -d -o root -g wheel -m 0755 "$(dirname "$trusted")"
  install -d -o root -g wheel -m 0755 "$trusted" "$trusted/bin" "$trusted/lib"
  chmod -N "$trusted" "$trusted/bin" "$trusted/lib"
  root_stage="$(mktemp -d "$trusted/.install.XXXXXXXX")"
  mkdir "$root_stage/bin" "$root_stage/lib"
  for item in "${helper_files[@]}"; do
    install -o root -g wheel -m "$(helper_mode "$item")" "$package/$item" "$root_stage/$item"
    chmod -N "$root_stage/$item"
  done
  # Only this root-owned executable is authorized, never a user-writable copy.
  sudoers_rule > "$root_stage/sudoers"
  chmod 0440 "$root_stage/sudoers"
  chown root:wheel "$root_stage/sudoers"
  chmod -N "$root_stage/sudoers"
  visudo -cf "$root_stage/sudoers" > /dev/null
  install -d -o root -g wheel -m 0755 "$(dirname "$sudoers")"

  for item in "${helper_files[@]}"; do
    mv -f "$root_stage/$item" "$trusted/$item"
  done
  mv -f "$root_stage/sudoers" "$sudoers"
  rm -rf "$root_stage"
  root_stage=""
}

# Install or update the krun plugin and its network helper when the Homebrew
# package differs from what is registered.
# Globals:
#   prefix, plugins, user, name, trusted, sudoers, helper_files
#   package: set to the Homebrew payload.
# Outputs:
#   Progress and diagnostics to stderr.
# Returns:
#   Nonzero if the package or an existing privileged path is rejected.
#   Installation errors abort this script.
register_krun() {
  local item path changed=false
  package="$prefix/opt/$name/libexec"
  [[ -f "$package/.$name" ]] || return 0
  # In a sudoers rule, ALL would match every user.
  case "$user" in '' | ALL | *[!A-Za-z0-9._-]*)
    echo "unsupported sudoers user name: $user" >&2
    return 1
    ;;
  esac
  for item in "${helper_files[@]}"; do
    [[ -f "$package/$item" ]] || {
      echo "incomplete $name package: $package/$item is missing" >&2
      return 1
    }
  done
  for path in "${helper_files[@]/#/$trusted/}" "$sudoers"; do
    check_privileged_path "$path"
  done

  if ! helper_current; then
    echo "installing the $name network helper..." >&2
    install_helper
    changed=true
  fi
  if ! krun_plugin_current; then
    echo "registering the $name plugin..." >&2
    sudo --user="$user" -- "$package/cli/$name-setup" --prefix "$prefix" --no-network > /dev/null
    changed=true
  fi
  if [[ $changed == true ]]; then
    echo "$name updated; restart Apple Container to load it:" \
      "container system stop && container system start" >&2
  fi
}

# Set up the plugins once Homebrew has installed Container.
# Globals:
#   prefix, user, plugins: set from the arguments.
#   name, root_stage
# Arguments:
#   $1: Homebrew prefix.
#   $2: User who owns Homebrew and runs container.
# Outputs:
#   Progress, warnings and diagnostics to stderr.
# Returns:
#   Nonzero if the krun setup failed. Other failures are only warnings.
main() {
  prefix="$1"
  user="$2"
  # Container's formula links its plugin directory here, so plugins outlive
  # upgrades. krun's setup rejects a symlinked parent, so use the real path.
  plugins="$prefix/libexec/container-plugins"
  [[ -d "$prefix/opt/container/libexec" ]] || return 0
  trap '[[ -z "$root_stage" ]] || rm -rf "$root_stage"' EXIT

  link_own_plugins || echo "warning: linking Apple Container's own plugins failed" >&2
  register_compose || echo "warning: container compose plugin registration failed" >&2
  # Called on its own: errexit is off inside functions tested by || or if.
  register_krun
}

if [[ ${BASH_SOURCE[0]} == "$0" ]]; then
  main "$@"
fi
