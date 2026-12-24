# Work MacBook profile: work Dock apps, the Linux builder, Mosquitto and the work home settings.
{ lib, ... }:
{
  homebrew.brews = [ "mosquitto" ];
  home-manager.sharedModules = [ ../../home/darwin/work-mac.nix ];

  # This repo does not install these apps. Their orders fall between the groups
  # in system.nix.
  system.defaults.dock.persistent-apps = lib.mkMerge [
    (lib.mkOrder 1100 [
      "/Applications/Microsoft Outlook.app"
      "/Applications/Microsoft Teams.app"
    ])
    (lib.mkOrder 1300 [ "/Applications/Cisco/Cisco Secure Client.app" ])
  ];

  # Sized for the M1 Pro work Mac. It has no nested virtualization, so NixOS VM
  # tests run under software emulation. More than two at once on 4 vCPUs/8G time
  # out and can OOM the guest Nix daemon.
  services.container-builder = {
    enable = true;
    cpus = 4;
    memory = "8G";
    maxJobs = 2;
    cli.completions.enable = true;
  };
}
