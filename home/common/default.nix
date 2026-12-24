# Shared home-manager config — imported by both home/darwin.nix and home/linux.nix.
{
  lib,
  pkgs,
  username,
  ...
}:
{
  imports = [
    ./core.nix
    ./git.nix
    ./mise.nix
    ./helix.nix
    ./herdr.nix
    ./htop.nix
    ./shell.nix
    ./worktrunk.nix
  ];

  # Pass Home Manager's lib, because callPackage would supply one without lib.hm.
  _module.args.seedToml = pkgs.callPackage ../activation/seed-toml.nix { inherit lib; };

  home = {
    inherit username;
    # homeDirectory: nix-darwin derives it from users.users.<name>.home;
    # home/linux.nix sets it for standalone Home Manager.
    stateVersion = "25.11";
    # Keep the home state version stable while tracking unstable packages.
    enableNixpkgsReleaseCheck = false;
  };

  programs.home-manager.enable = true;
}
