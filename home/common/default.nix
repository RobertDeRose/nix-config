# home/common/default.nix
# Shared home-manager config — imported by both home/darwin.nix and home/linux.nix.
{
  config,
  lib,
  pkgs,
  username,
  ...
}:
let
  seedToml = pkgs.callPackage ../activation/seed-toml.nix {
    inherit lib;
    worktrunkLock = true;
  };
in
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
    # Keep the home state version stable while tracking unstable packages.
    enableNixpkgsReleaseCheck = false;
  };

  programs.worktrunk = {
    enable = true;
    enableZshIntegration = true;
    enableBashIntegration = false;
  };

  home.activation.worktrunkConfig = seedToml "${config.xdg.configHome}/worktrunk/config.toml" {
    skip-commit-generation-prompt = true;
    skip-shell-integration-prompt = true;
  };

  programs.home-manager.enable = true;
}
