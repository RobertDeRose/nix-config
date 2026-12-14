# Settings shared by work MacBooks. Host-specific hardware overrides stay in hosts/.
{
  homebrew.brews = [ "mosquitto" ];
  home-manager.sharedModules = [ ../../home/darwin/work-mac.nix ];

  services.container-builder = {
    enable = true;
    cpus = 4;
    memory = "8G";
    # Keep concurrent VM tests within the builder's memory budget.
    maxJobs = 2;
    cli.completions.enable = true;
  };
}
