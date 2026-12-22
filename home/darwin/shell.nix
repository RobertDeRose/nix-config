# Homebrew environment and macOS-only shell setup.
{ lib, osConfig, ... }:
let
  inherit (osConfig.homebrew) prefix;
in
{
  programs.zsh = {
    oh-my-zsh.plugins = lib.mkAfter [
      "brew"
      "macos"
    ];
    initContent = lib.mkOrder 980 (builtins.readFile ./manpath.zsh);
  };

  # Keep the values normally supplied by `brew shellenv` without spawning
  # Homebrew for every interactive shell. The brew and OMZ plugins use these
  # variables to locate the managed installation and its zsh functions.
  home.sessionVariables = {
    HOMEBREW_PREFIX = prefix;
    HOMEBREW_CELLAR = "${prefix}/Cellar";
    HOMEBREW_REPOSITORY = "${prefix}/Library/.homebrew-is-managed-by-nix";
  };

  home.sessionPath = lib.mkAfter [
    "${prefix}/bin"
    "${prefix}/sbin"
  ];
}
