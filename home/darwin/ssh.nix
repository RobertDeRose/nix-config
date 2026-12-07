# home/darwin/ssh.nix
# macOS SSH client config with Bitwarden SSH agent integration.
#
# Bitwarden Desktop (Mac App Store) acts as an SSH agent — keys are
# stored in the vault and unlocked via biometrics.
#
# The Mac App Store version uses a sandboxed container socket path:
#   ~/Library/Containers/com.bitwarden.desktop/Data/.bitwarden-ssh-agent.sock
#
# If you switch to the .dmg install, change agentSocket below to:
#   "${config.home.homeDirectory}/.bitwarden-ssh-agent.sock"
{ config, lib, ... }:
let
  agentSocket = "${config.home.homeDirectory}/Library/Containers/com.bitwarden.desktop/Data/.bitwarden-ssh-agent.sock";
in
{
  programs.ssh = {
    enable = true;
    enableDefaultConfig = false;
    settings."*" = {
      IdentityAgent = ''"${agentSocket}"'';
    };
  };

  home.sessionVariables.SSH_AUTH_SOCK = agentSocket;

  # Render programs.ssh (this file plus the host's home.nix) to
  # ~/.ssh/config.d/nix.conf instead of ~/.ssh/config. ~/.ssh/config stays a
  # regular, writable file that Includes it first, so tools that add hosts
  # to it keep working.
  home.file.".ssh/config".target = ".ssh/config.d/nix.conf";
  home.activation.sshConfigInclude = lib.hm.dag.entryAfter [ "linkGeneration" ] ''
    cfg="$HOME/.ssh/config"
    line="Include ~/.ssh/config.d/nix.conf"
    if [ -L "$cfg" ]; then
      case "$(readlink "$cfg")" in
        # A link to .ssh/config in an older Home Manager generation.
        /nix/store/*-home-manager-files/.ssh/config) run rm "$cfg" ;;
        # Managed elsewhere (e.g. a dotfiles repo): edit the file it points to.
        *) cfg="$(readlink -f "$cfg")" ;;
      esac
    fi
    if [ ! -e "$cfg" ]; then run install -m 600 /dev/null "$cfg"; fi
    if [ ! -w "$cfg" ]; then
      echo "warning: $cfg is not writable; add this line to it yourself: $line" >&2
    elif [ -z "''${DRY_RUN:-}" ] && ! grep -qxF "$line" "$cfg"; then
      tmp="$(mktemp)"
      { printf '%s\n\n' "$line"; cat "$cfg"; } > "$tmp" && cat "$tmp" > "$cfg"
      rm -f "$tmp"
    fi
  '';
}
