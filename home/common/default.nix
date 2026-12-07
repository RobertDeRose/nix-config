# home/common/default.nix
# Shared home-manager config — imported by both home/darwin.nix and home/linux.nix.
{ lib, username, ... }:
{
  imports = [
    ./core.nix
    ./git.nix
    ./mise.nix
    ./helix.nix
    ./herdr.nix
    ./htop.nix
    ./shell.nix
  ];

  home = {
    inherit username;
    # homeDirectory: nix-darwin derives it from users.users.<name>.home;
    # home/linux.nix sets it for standalone Home Manager.
    stateVersion = "25.11";
    # We started with 25.11 but using unstable for packages
    enableNixpkgsReleaseCheck = false;
  };

  programs.worktrunk = {
    enable = true;
    enableZshIntegration = true;
    enableBashIntegration = true;
  };

  # Not programs.worktrunk.settings: that makes config.toml a read-only store
  # link, and `wt` writes to it. Add the top-level keys if they're missing.
  home.activation.worktrunkConfig = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    cfg="''${XDG_CONFIG_HOME:-$HOME/.config}/worktrunk/config.toml"
    run mkdir -p "$(dirname "$cfg")"
    [ -e "$cfg" ] || run touch "$cfg"
    for kv in "skip-commit-generation-prompt = true" "skip-shell-integration-prompt = true"; do
      if ! grep -q "^''${kv%% =*}[[:space:]]*=" "$cfg"; then
        # Top-level keys must come before any [table], so prepend.
        if [ -z "''${DRY_RUN:-}" ]; then
          tmp="$(mktemp)"
          { printf '%s\n' "$kv"; cat "$cfg"; } > "$tmp" && cat "$tmp" > "$cfg"
          rm -f "$tmp"
        fi
      fi
    done
  '';

  programs.home-manager.enable = true;
}
