# Register Apple Container plugins after Homebrew has installed their payloads.
{
  config,
  pkgs,
  lib,
  username,
  ...
}:
let
  # Installs or updates the krun runtime plugin when the Homebrew package
  # differs from what is registered. container-krun-runtime-setup refuses to
  # run as root and asks for sudo itself, so it registers the plugin as the
  # user (--no-network), and the network part it would run through sudo is
  # repeated here as root: same paths, ownership, modes, and sudoers rule.
  krunRuntimeSetup = pkgs.writeShellScript "container-krun-runtime-activate" ''
    set -euo pipefail
    # The setup script and the commands below expect macOS tools, not GNU ones.
    PATH=/usr/bin:/bin:/usr/sbin:/sbin
    name=container-krun-runtime
    user=${lib.escapeShellArg username}
    package="${config.homebrew.prefix}/opt/$name/libexec"
    container_root="${config.homebrew.prefix}/opt/container"
    destination="$container_root/libexec/container-plugins/$name"
    trusted="/Library/PrivilegedHelperTools/com.github.robertderose.$name"
    sudoers="/private/etc/sudoers.d/$name-native-vmnet"
    helper_files=(bin/container-krun-vmm-helper lib/libkrun.dylib lib/libkrun.provenance)

    [[ -f "$package/.$name" && -d "$container_root/libexec" ]] || exit 0
    case "$user" in ''' | *[!A-Za-z0-9._-]*)
      echo "unsupported sudoers user name: $user" >&2
      exit 1
      ;;
    esac

    sudoers_rule() {
      printf '%s ALL=(root) NOPASSWD: NOSETENV: %s/bin/container-krun-vmm-helper *\n' "$user" "$trusted"
    }

    # Compare the installed network helper and its supporting files.
    # Globals:
    #   helper_files, package, trusted, sudoers, user
    # Returns:
    #   Zero only when all files and the generated rule match.
    helper_current() {
      local item
      for item in "''${helper_files[@]}"; do
        cmp -s "$package/$item" "$trusted/$item" || return 1
      done
      sudoers_rule | cmp -s - "$sudoers"
    }

    # Compare only the payload copied by the packaged setup command.
    # Globals:
    #   package, destination, name
    # Returns:
    #   Zero when registration is current.
    plugin_current() {
      local item
      [[ -d "$destination" && ! -L "$destination" ]] || return 1
      for item in ".$name" config.toml bin lib share; do
        diff -rq "$package/$item" "$destination/$item" >/dev/null 2>&1 || return 1
      done
    }

    # From the setup script: reject symlinks, non-root owners, group/other
    # write access, and ACL grants on every existing component of a path that
    # root will trust.
    # Arguments:
    #   $1: Absolute path to check.
    #   $2: Allow missing components when set to true.
    # Returns:
    #   Nonzero with a diagnostic on the first rejected component.
    check_privileged_path() {
      local path="$1" allow_missing="''${2:-false}" current="" component info uid mode kind
      local IFS=/
      for component in ''${path#/}; do
        current="$current/$component"
        if [[ ! -e "$current" && ! -L "$current" ]]; then
          [[ "$allow_missing" == true ]] && return 0
          echo "missing privileged path: $current" >&2
          return 1
        fi
        info="$(stat -f '%u %Lp %HT' "$current")"
        uid="''${info%% *}"
        info="''${info#* }"
        mode="''${info%% *}"
        kind="''${info#* }"
        if [[ "$uid" != 0 ]] || ((8#$mode & 8#022)) || [[ "$kind" == "Symbolic Link" ]]; then
          echo "untrusted privileged path: $current" >&2
          return 1
        fi
        [[ "$kind" == Directory || ("$current" == "$path" && "$kind" == "Regular File") ]] || {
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

    root_stage=""
    trap '[[ -z "$root_stage" ]] || rm -rf "$root_stage"' EXIT

    # Stage and install the network helper, libraries and validated rule.
    # Globals:
    #   package, trusted, user, sudoers, helper_files, root_stage (cleanup trap)
    # Returns:
    #   Nonzero on failed checks. Installation errors abort this script.
    install_helper() {
      local path item file mode
      for path in "$trusted" "$trusted/bin" "$trusted/lib" /private/etc/sudoers.d "$sudoers"; do
        check_privileged_path "$path" true
      done
      for path in "$trusted/bin/container-krun-vmm-helper" "$trusted/lib/libkrun.dylib" \
        "$trusted/lib/libkrun.provenance" "$sudoers"; do
        if [[ -e "$path" || -L "$path" ]]; then
          check_privileged_path "$path"
          [[ -f "$path" ]] || {
            echo "refusing non-file installation target: $path" >&2
            return 1
          }
        fi
      done
      install -d -o root -g wheel -m 0755 /Library/PrivilegedHelperTools
      install -d -o root -g wheel -m 0755 "$trusted" "$trusted/bin" "$trusted/lib"
      chmod -N "$trusted" "$trusted/bin" "$trusted/lib"
      root_stage="$(mktemp -d "$trusted/.install.XXXXXXXX")"
      for item in "''${helper_files[@]}"; do
        file="''${item##*/}"
        mode=0644
        [[ "$item" != bin/* ]] || mode=0755
        install -o root -g wheel -m "$mode" "$package/$item" "$root_stage/$file"
        chmod -N "$root_stage/$file"
        mv -f "$root_stage/$file" "$trusted/$item"
      done
      # Only this root-owned executable is authorized, never a user-writable copy.
      sudoers_rule >"$root_stage/sudoers"
      chmod 0440 "$root_stage/sudoers"
      chown root:wheel "$root_stage/sudoers"
      chmod -N "$root_stage/sudoers"
      visudo -cf "$root_stage/sudoers" >/dev/null
      install -d -o root -g wheel -m 0755 /private/etc/sudoers.d
      mv -f "$root_stage/sudoers" "$sudoers"
      rm -rf "$root_stage"
      root_stage=""
    }

    changed=false
    if ! helper_current; then
      echo "installing the container-krun-runtime network helper..." >&2
      install_helper
      changed=true
    fi
    if ! plugin_current; then
      echo "registering the container-krun-runtime plugin..." >&2
      sudo --user="$user" -- "$package/cli/$name-setup" --prefix "$container_root" --no-network >/dev/null
      changed=true
    fi
    if [[ "$changed" == true ]]; then
      echo "container-krun-runtime updated; restart Apple Container to load it:" \
        "container system stop && container system start" >&2
    fi
  '';
in
{
  # Register Compose after Homebrew installs Container so `container compose`
  # works before the standalone wrapper runs and after Container upgrades.
  system.activationScripts.postActivation.text =
    let
      prefix = config.homebrew.prefix;
    in
    lib.mkAfter ''
      compose_plugin="${prefix}/opt/container-compose-plugin/libexec"
      compose_link="${prefix}/opt/container/libexec/container-plugins/compose"
      if [ -x "$compose_plugin/bin/compose" ] && [ -d "${prefix}/opt/container/libexec" ] \
        && [ ! -e "$compose_link" ] && [ ! -L "$compose_link" ]; then
        echo "registering the container compose plugin..." >&2
        # Homebrew can symlink the plugin directory to a shared path that does not exist yet.
        if ! compose_dir=$(${pkgs.coreutils}/bin/realpath -m "''${compose_link%/compose}") \
          || ! sudo --user=${lib.escapeShellArg username} -- mkdir -p "$compose_dir" \
          || ! sudo --user=${lib.escapeShellArg username} -- ${pkgs.coreutils}/bin/ln -sT "$compose_plugin" "$compose_link"; then
          echo "warning: container compose plugin registration failed" >&2
        fi
      fi

      # Register the krun runtime plugin and its network helper after each
      # install or upgrade of it or of container; a no-op when both are current.
      # A failure here should not block the rest of the switch.
      if ! ${krunRuntimeSetup}; then
        echo "warning: container-krun-runtime setup failed; run container-krun-runtime-setup" >&2
      fi
    '';
}
