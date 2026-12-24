# Linux home-manager entry point.
# Imports shared config and sets the Linux-specific home directory.
{
  config,
  lib,
  username,
  pkgs,
  ...
}:
{
  imports = [
    ./common
  ];

  home.homeDirectory = "/home/${username}";

  # Linux-only CLI tools.
  home.packages = with pkgs; [
    btop
    pstree
    rlwrap # readline wrapper for CLI programs lacking line editing
    snitch # pretty ui for port users
  ];

  home.sessionPath = lib.mkAfter [
    "/run/current-system/sw/bin"
    "${config.home.homeDirectory}/.nix-profile/bin"
    "${config.home.homeDirectory}/.local/state/nix/profiles/profile/bin"
  ];

  programs.difftastic = {
    enable = true;
    git.enable = true;
  };

  # ------------------------------------------------------------------ #
  # XDG base dirs (Linux desktop standard)
  # ------------------------------------------------------------------ #
  xdg.enable = true;
}
