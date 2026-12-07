# modules/darwin/apps.nix
# macOS-only: system-wide nix packages + Homebrew casks/formulae.
# GUI apps and anything macOS-specific live here.
# Cross-platform CLI tools belong in home/common/core.nix instead.
{
  config,
  pkgs,
  lib,
  username,
  ...
}:
let
  isAarch64 = pkgs.stdenv.hostPlatform.isAarch64;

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

    helper_current() {
      local item
      for item in "''${helper_files[@]}"; do
        cmp -s "$package/$item" "$trusted/$item" || return 1
      done
      sudoers_rule | cmp -s - "$sudoers"
    }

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
  # Homebrew installation managed declaratively via nix-homebrew.
  # On a fresh machine, nix-darwin will install Homebrew automatically.
  nix-homebrew = {
    enable = true;
    user = username;
    autoMigrate = true; # migrate existing manual Homebrew installs
    # Home Manager supplies the stable Homebrew environment below. Avoid
    # running `brew shellenv` for every interactive zsh process.
    enableZshIntegration = false;
    extraEnv.HOMEBREW_NO_ENV_HINTS = "1";
  };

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

  homebrew = {
    enable = true;

    onActivation = {
      autoUpdate = false;
      upgrade = false; # only install missing packages, don't upgrade existing ones
      cleanup = "none"; # keep manually installed Homebrew apps/casks
    };

    taps = [
      {
        name = "manaflow-ai/cmux";
        trusted = true;
      }
      {
        name = "modem-dev/tap";
        trusted = true;
      }
      {
        name = "robertderose/tap";
        trusted = true;
      }
      {
        name = "stablyai/orca";
        trusted = true;
      }
    ];

    # brew install — CLI tools that mise can't provide, or that must live in
    # Homebrew's prefix. Prefer home/common/mise.nix for new CLI tools.
    brews = [
      "worktrunk" # Installed via Homebrew to avoid uncached local Rust builds
      "modem-dev/tap/hunk"

      # Apple container stack. services.container-builder and the plugins
      # below expect Homebrew's `container`, so keep all three here.
      "container"
      "robertderose/tap/container-compose-plugin" # `container compose`
      # postActivation above registers it and installs its network helper.
      "robertderose/tap/container-krun-runtime"

      "picocom" # serial console
      "wget"
    ];

    # brew install --cask ...
    casks = [
      "dropbox"
      "google-chrome"
      "maccy"
      # Meta's Muse (muse.ai) is installed by hand: its `muse` cask was disabled
      # on 2026-10-01 because Meta's download needs a signed URL. It auto-updates.
      "tailscale-app"
      "vorssaint" # Menu bar system monitor and keep-awake

      # Development
      "balenaetcher"
      "claude"
      "cmux" # Ghostty-based terminal for AI coding agents
      "imageoptim"
      "ghostty"
      "stablyai/orca/orca" # Orca agent IDE; bare `orca` is an unrelated Plotly cask
      "pearcleaner"
      "rectangle"
      "t3-code@nightly" # T3 Code, nightly channel
      "zed"
    ]
    ++ lib.optionals isAarch64 [
      "chatgpt" # aarch64 only
    ];

    # App Store apps via mas.
    # KNOWN ISSUE: mas 6.0.1 `mas get` (used by brew bundle) bypasses the real
    # App Store flow and doesn't write com.apple.appstore.metadata xattrs, so
    # Spotlight never indexes the ADAM ID. Apps first-installed via `mas get`
    # will harmlessly re-download on every switch. Apps installed manually
    # through the App Store first (e.g. Amphetamine, Windows App) are fine.
    # iOS-on-Mac apps (e.g. Kasa Smart) are also invisible — manage manually.
    masApps = {
      Amphetamine = 937984704;
      Bitwarden = 1352778147;
      Hush = 1544743900; # Safari content blocker
      "Numbers: Make Spreadsheets" = 361304891;
      "Pages: Create Documents" = 361309726;
      "Windows App" = 1295203466;
    };
  };
}
