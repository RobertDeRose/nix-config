# User defaults and login startup for Apple Container.
{
  config,
  lib,
  osConfig,
  seedToml,
  ...
}:
{
  programs.zsh.initContent = lib.mkAfter (builtins.readFile ./container.zsh);

  home.activation.containerConfig = seedToml {
    path = "${config.xdg.configHome}/container/config.toml";
    defaults.plugin.compose.idle-shutdown-seconds = 30;
  };

  # Apple Container: launchd forgets the services `container system start`
  # bootstraps on logout or reboot, so start them again at login. A second
  # start is harmless: launchd rejects the duplicate bootstrap, which container
  # ignores, and the health check passes.
  launchd.agents.container-system-start = {
    enable = true;
    config = {
      ProgramArguments = [
        "${osConfig.homebrew.prefix}/bin/container"
        "system"
        "start"
        "--enable-kernel-install"
      ];
      RunAtLoad = true;
      StandardOutPath = "${config.home.homeDirectory}/Library/Logs/container-system-start.log";
      StandardErrorPath = "${config.home.homeDirectory}/Library/Logs/container-system-start.log";
    };
  };
}
