#!/usr/bin/env bash
# Run the same isolated regression suite locally and on CI runners.
set -euo pipefail
cd "$(dirname "$0")/.."
# shellcheck disable=SC2016 # Nix expands builtins.currentSystem.
exec nix shell --impure --expr '
  let pkgs = (builtins.getFlake (toString ./.)).inputs.nixpkgs.legacyPackages.${builtins.currentSystem};
  in pkgs.buildEnv {
    name = "nix-config-tests";
    paths = [ pkgs.zsh (pkgs.callPackage ./home/activation/python.nix { }) ];
  }
' --command python3 -B -m unittest discover -s test -v
