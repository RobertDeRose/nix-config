# home/common/herdr.nix
# Herdr terminal multiplexer for AI agents.
{ pkgs, inputs, ... }:
{
  programs.herdr = {
    enable = true;
    package = inputs.llmagents.packages.${pkgs.stdenv.hostPlatform.system}.herdr;
    # Merge into a writable config.toml so herdr can keep saving its own settings.
    mutableSettings = true;
    settings.onboarding = false;
  };
}
