# Register Apple Container plugins after Homebrew has installed their payloads.
{
  config,
  pkgs,
  lib,
  username,
  ...
}:
let
  prefix = config.homebrew.prefix;
in
{
  # Homebrew may have just installed or upgraded a plugin. The script changes
  # nothing when all are current. A failure should not block the switch.
  # Run before Home Manager, whose login agent starts Container's services.
  system.activationScripts.postActivation.text = lib.mkBefore ''
    if ! ${pkgs.runtimeShell} ${./container-plugins.sh} ${
      lib.escapeShellArgs [
        prefix
        username
      ]
    }; then
      echo "warning: Apple Container plugin setup failed; retry with mise run nix:switch" >&2
    fi
  '';
}
