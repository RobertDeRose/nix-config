# templates/darwin/default.nix
# Host template for a macOS machine.
# Copy this directory to hosts/aarch64-darwin/<hostname>/ to register a new Mac.
# easy-hosts sets networking.hostName automatically from the directory name.
#
# ── Per-host packages ────────────────────────────────────────────────────────
# These merge with the global lists in modules/darwin/apps.nix:
#   environment.systemPackages = with pkgs; [ ... ];  # nix packages (system-wide)
#   homebrew.brews = [ ... ];                         # Homebrew formulae
#   homebrew.casks = [ ... ];                         # Homebrew casks (GUI apps)
#   homebrew.masApps = { Name = appId; };             # Mac App Store apps
# For per-host user packages, add them in ./home.nix instead (see template).
{ darwinHost, ... }:
{
  imports = [ (import darwinHost ./.) ];
}
