# Ghostty terminal emulator — declarative config via home-manager.
{ lib, ... }:
{
  programs.zsh.initContent = lib.mkOrder 980 (builtins.readFile ./ghostty.zsh);

  programs.ghostty = {
    enable = true;
    package = null; # installed via Homebrew cask, not nixpkgs

    # Disabled: cmux sets GHOSTTY_RESOURCES_DIR to a non-standard path that
    # breaks the generated source line. ghostty.zsh handles both layouts.
    # Revert when upstream fixes: https://github.com/manaflow-ai/cmux/issues/1309
    enableZshIntegration = false;

    settings = {
      theme = "Ayu Mirage";
      font-family = "DejaVu SansM Nerd Font";
      font-size = 16;

      # Quick terminal (drop-down)
      quick-terminal-position = "top";
      quick-terminal-size = "35%,60%";
      quick-terminal-screen = "macos-menu-bar";

      # Shell integration
      shell-integration-features = "sudo,title,ssh-env";

      # Behaviour
      app-notifications = "clipboard-copy,config-reload";
      copy-on-select = "clipboard";
    };
  };
}
