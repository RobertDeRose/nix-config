# macOS home-manager entry point.
# Imports shared config + macOS-specific modules.
{ lib, ... }:
{
  imports = [
    ./common
    ./darwin/container.nix
    ./darwin/ghostty.nix
    ./darwin/git.nix
    ./darwin/shell.nix
    ./darwin/ssh.nix
    ./darwin/zed.nix
  ];

  home.file.".agents/AGENTS.md".text = lib.mkAfter (builtins.readFile ../dotfiles/agents/darwin.md);

  fonts.fontconfig.enable = true;

  # Finder Quick Actions — right-click a folder to open in a terminal
  home.file = {
    "Library/Services/Open in Ghostty.workflow" = {
      source = ../files/workflows + "/Open in Ghostty.workflow";
      recursive = true;
    };
    "Library/Services/Open in cmux.workflow" = {
      source = ../files/workflows + "/Open in cmux.workflow";
      recursive = true;
    };
  };
}
