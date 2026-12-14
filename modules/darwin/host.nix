# Wire the identity and optional home overrides from one discovered Mac.
hostDir:
{ config, lib, ... }:
let
  hostUser = import (hostDir + "/user.nix");
  home = hostDir + "/home.nix";
in
{
  _module.args = hostUser;
  home-manager.extraSpecialArgs = hostUser;
  home-manager.users.${hostUser.username}.imports = [
    ../../home/darwin.nix
  ]
  ++ lib.optional (builtins.pathExists home) home;

  networking.computerName = config.networking.hostName;
  system.defaults.smb.NetBIOSName = config.networking.hostName;
}
