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
  system.activationScripts.postActivation.text = lib.mkAfter ''
    if ! ${pkgs.runtimeShell} ${./container-plugins.sh} ${
      lib.escapeShellArgs [
        prefix
        username
      ]
    }; then
      echo "warning: container-krun-runtime setup failed; run container-krun-runtime-setup --prefix ${prefix}" >&2
    fi
  '';
}
