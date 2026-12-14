# Applications rewrite their own TOML. Seed defaults after Home Manager has
# retired links from the previous generation, leaving a writable regular file.
{
  lib,
  python3,
  worktrunkLock ? false,
}:
let
  python = python3.withPackages (p: [ p.tomlkit ]);
in
path: defaults:
lib.hm.dag.entryAfter [ "linkGeneration" ] ''
  run ${python}/bin/python3 ${./seed_toml.py} ${
    lib.escapeShellArgs (
      [
        path
        (builtins.toJSON defaults)
      ]
      ++ lib.optional worktrunkLock "--lock"
    )
  }
''
