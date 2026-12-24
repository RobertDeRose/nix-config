# Worktrunk (`wt`) package, shell integration and writable config.
{
  config,
  lib,
  pkgs,
  seedToml,
  ...
}:
let
  cfg = config.programs.worktrunk;
in
{
  programs.worktrunk = {
    enable = true;
    # Home Manager's integrations start `wt` in every new shell.
    enableZshIntegration = false;
    enableBashIntegration = false;
  };

  # The integration runs WORKTRUNK_BIN, or else the first `wt` on PATH, which
  # can be a Homebrew version that does not match it.
  programs.zsh.initContent = lib.mkIf cfg.enable ''
    : "''${WORKTRUNK_BIN:=${lib.getExe cfg.package}}"
    source ${
      pkgs.runCommand "worktrunk-init.zsh" { } ''
        ${lib.getExe cfg.package} config shell init zsh > $out
      ''
    }
  '';

  # Worktrunk saves its own settings, so leave the config writable.
  home.activation.worktrunkConfig = lib.mkIf cfg.enable (seedToml {
    path = "${config.xdg.configHome}/worktrunk/config.toml";
    defaults = {
      skip-commit-generation-prompt = true;
      skip-shell-integration-prompt = true;
    };
    lock = true;
  });
}
