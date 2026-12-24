# Applications rewrite their own TOML. Seed defaults after Home Manager has
# retired links from the previous generation, leaving a writable regular file.
{ lib, callPackage }:
let
  python = callPackage ./python.nix { };
in
{
  path,
  defaults,
  # Hold the sibling `<path>.lock` while updating, for applications that use it.
  lock ? false,
}:
lib.hm.dag.entryAfter [ "linkGeneration" ] ''
  run ${python}/bin/python3 ${./seed_toml.py} ${
    lib.escapeShellArgs (
      [
        path
        (builtins.toJSON defaults)
      ]
      ++ lib.optional lock "--lock"
    )
  }
''
