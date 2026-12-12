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
{
  config,
  lib,
  pkgs,
  ...
}:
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
    run ${pkgs.bash}/bin/bash ${../activation/ssh-include.sh}
  '';
}
