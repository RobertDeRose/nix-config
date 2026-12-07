# home/darwin.nix
# macOS home-manager entry point.
# Imports shared config + macOS-specific modules.
{
  config,
  pkgs,
  lib,
  ...
}:
{
  imports = [
    ./common
    ./darwin/ghostty.nix
    ./darwin/ssh.nix
    ./darwin/zed.nix
  ];

  programs.worktrunk = {
    # Homebrew's opt symlink is stable across formula upgrades; avoid the
    # `brew --prefix` subprocess in every interactive shell.
    enableZshIntegration = lib.mkForce false;
    package = pkgs.writeShellScriptBin "worktrunk" ''
      for wt in /opt/homebrew/opt/worktrunk/bin/wt /usr/local/opt/worktrunk/bin/wt; do
        if [ -x "$wt" ]; then
          exec "$wt" "$@"
        fi
      done

      echo "worktrunk wrapper: Homebrew worktrunk not found" >&2
      exit 127
    '';
  };

  # Worktrunk's shell integration is stable until the Homebrew wt binary
  # changes. Cache it after the first shell instead of invoking wt every time.
  programs.zsh.initContent = lib.mkAfter ''
    if command -v worktrunk >/dev/null 2>&1 && command -v wt >/dev/null 2>&1; then
      worktrunk_wt_bin="$(whence -p wt 2>/dev/null)"
      worktrunk_cache_dir="''${XDG_CACHE_HOME:-$HOME/.cache}/worktrunk"
      worktrunk_cache="$worktrunk_cache_dir/init.zsh"
      if [[ ! -s "$worktrunk_cache" ||
        ( -n "$worktrunk_wt_bin" && "$worktrunk_wt_bin" -nt "$worktrunk_cache" ) ]]; then
        mkdir -p "$worktrunk_cache_dir"
        worktrunk_cache_tmp="$worktrunk_cache.$$"
        if worktrunk config shell init zsh >| "$worktrunk_cache_tmp"; then
          mv -f "$worktrunk_cache_tmp" "$worktrunk_cache"
        else
          rm -f "$worktrunk_cache_tmp"
        fi
      fi
      if [[ -s "$worktrunk_cache" ]]; then
        source "$worktrunk_cache"
      else
        eval "$(worktrunk config shell init zsh)"
      fi
    fi

    # Apple's `container` has no default-runtime setting: run and create
    # containers with krun unless --runtime is given.
    container() {
      if [[ ($1 == run || $1 == create) && " $* " != *" --runtime"* ]]; then
        local subcommand=$1
        shift
        command container "$subcommand" --runtime container-krun-runtime "$@"
      else
        command container "$@"
      fi
    }
  '';

  fonts.fontconfig.enable = true;

  # Apple Container: stop idle `container compose` projects after 30 s.
  # `container system start` rewrites config.toml, so it can't be a read-only
  # store link: add the setting to a writable file only if it's missing.
  home.activation.containerConfig = lib.hm.dag.entryAfter [ "linkGeneration" ] ''
    cfg="$HOME/.config/container/config.toml"
    if [ -z "''${DRY_RUN:-}" ]; then
      # A store link left from when Home Manager owned the file.
      case "$(readlink "$cfg" 2>/dev/null)" in /nix/store/*) rm "$cfg" ;; esac
      mkdir -p "$(dirname "$cfg")"
      [ -e "$cfg" ] || touch "$cfg"
      if ! grep -q '^idle-shutdown-seconds' "$cfg"; then
        if grep -q '^\[plugin\.compose\]' "$cfg"; then
          tmp="$(mktemp)"
          awk '{ print } /^\[plugin\.compose\]$/ { print "idle-shutdown-seconds = 30" }' "$cfg" > "$tmp"
          cat "$tmp" > "$cfg"
          rm -f "$tmp"
        else
          printf '\n[plugin.compose]\nidle-shutdown-seconds = 30\n' >> "$cfg"
        fi
      fi
    fi
  '';

  # Apple Container: launchd forgets the services `container system start`
  # bootstraps on logout or reboot, so start them again at login. A second
  # start is harmless: launchd rejects the duplicate bootstrap, which container
  # ignores, and the health check passes.
  launchd.agents.container-system-start = {
    enable = true;
    config = {
      ProgramArguments = [
        "/opt/homebrew/bin/container"
        "system"
        "start"
        "--disable-kernel-install"
      ];
      RunAtLoad = true;
      StandardOutPath = "${config.home.homeDirectory}/Library/Logs/container-system-start.log";
      StandardErrorPath = "${config.home.homeDirectory}/Library/Logs/container-system-start.log";
    };
  };

  # Finder Quick Actions — right-click a folder to open in a terminal
  home.file = {
    "Library/Services/Open in Ghostty.workflow" = {
      source = ../files/workflows + "/Open in Ghostty.workflow";
      recursive = true;
    };
    "Library/Services/Open in cmux.workflow" = {
      source = ../files/workflows + "/Open in cmux.workflow";
      recursive = true;
    };
  };
}
