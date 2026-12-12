# User defaults and login startup for Apple Container.
{
  config,
  lib,
  pkgs,
  ...
}:
let
  seedToml = pkgs.callPackage ../activation/seed-toml.nix { inherit lib; };
in
{
  programs.zsh.initContent = lib.mkAfter (builtins.readFile ./container.zsh);

  home.activation.containerConfig =
    seedToml "${config.home.homeDirectory}/.config/container/config.toml"
      {
        plugin.compose.idle-shutdown-seconds = 30;
      };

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
}
