{
  description = "Rob's Nix setup for macOS and Linux";

  inputs = {
    # Core Packages — nixpkgs-unstable for latest packages
    nixpkgs.url = "github:nixos/nixpkgs/nixpkgs-unstable";

    # Flake framework
    flake-parts = {
      url = "github:hercules-ci/flake-parts";
      inputs.nixpkgs-lib.follows = "nixpkgs";
    };

    # Host management (macOS only)
    easy-hosts.url = "github:tgirlcloud/easy-hosts";

    # Darwin System Config — master branch tracks nixpkgs-unstable
    darwin = {
      url = "github:nix-darwin/nix-darwin";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # User Configuration — master branch tracks nixpkgs-unstable
    home-manager = {
      url = "github:nix-community/home-manager";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # Declarative Homebrew installation for nix-darwin
    nix-homebrew.url = "github:zhaofengli/nix-homebrew";

    nix-hex-box = {
      url = "github:RobertDeRose/nix-hex-box";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.darwin.follows = "darwin";
    };

    # Provide a default pin for system-manager so all evaluators
    # use lockfile revisions instead of GitHub HEAD lookups.
    # It keeps its own nixpkgs, which is the revision it is tested with. It
    # imports NixOS modules, so a newer nixpkgs can break Linux hosts.
    system-manager.url = "github:numtide/system-manager";
  };

  outputs =
    inputs:
    let
      lib = inputs.nixpkgs.lib;
      # Collect all Linux hosts from systems/*-linux/<hostname>/
      # Linux hosts live under systems/ (not hosts/) to avoid easy-hosts
      # auto-discovery, since easy-hosts assumes all *-linux dirs are NixOS.
      linuxHostMeta =
        let
          hostsDir = ./systems;
          allEntries = if builtins.pathExists hostsDir then builtins.readDir hostsDir else { };
          linuxArchDirs = lib.filterAttrs (
            name: type: lib.hasSuffix "-linux" name && type == "directory"
          ) allEntries;
        in
        lib.foldlAttrs (
          acc: archName: _:
          let
            archDir = hostsDir + "/${archName}";
            archEntries = builtins.readDir archDir;
            hostNames = lib.filterAttrs (_: type: type == "directory") archEntries;
          in
          lib.foldlAttrs (
            acc: hostname: _:
            let
              hostDir = archDir + "/${hostname}";
              userNix = hostDir + "/user.nix";
              hostUser =
                if builtins.pathExists userNix then
                  import userNix
                else
                  throw "Linux host '${hostname}' has no user.nix (expected ${toString userNix}). Run `mise run add-host ${hostname} linux ${lib.removeSuffix "-linux" archName}`.";
              system =
                if
                  builtins.elem archName [
                    "x86_64-linux"
                    "aarch64-linux"
                  ]
                then
                  archName
                else
                  throw "Unsupported Linux architecture directory '${archName}'. Expected 'x86_64-linux' or 'aarch64-linux'.";
            in
            if acc ? "${hostname}" then
              throw "Duplicate Linux hostname '${hostname}' found in systems/*-linux/. Hostnames must be unique across Linux architectures."
            else
              acc
              // {
                "${hostname}" = {
                  inherit
                    hostname
                    hostDir
                    hostUser
                    system
                    ;
                };
              }
          ) acc hostNames
        ) { } linuxArchDirs;

      linuxHosts = lib.mapAttrs (
        _: host:
        inputs.system-manager.lib.makeSystemConfig {
          modules = [
            { nixpkgs.hostPlatform = host.system; }
            ./modules/linux/system.nix
            {
              _module.args = host.hostUser // {
                inherit (host) hostname;
              };
            }
          ]
          ++ (
            let
              systemNix = host.hostDir + "/system.nix";
            in
            if builtins.pathExists systemNix then [ { imports = [ systemNix ]; } ] else [ ]
          );
        }
      ) linuxHostMeta;

      linuxHomeConfigs = lib.mapAttrs (
        hostname: host:
        inputs.home-manager.lib.homeManagerConfiguration {
          pkgs = import inputs.nixpkgs {
            system = host.system;
            config.allowUnfree = true;
          };

          extraSpecialArgs = host.hostUser // {
            inherit hostname;
            inherit inputs;
          };

          modules = [
            ./home/linux.nix
          ]
          ++ (
            let
              homeNix = host.hostDir + "/home.nix";
            in
            if builtins.pathExists homeNix then [ homeNix ] else [ ]
          );
        }
      ) linuxHostMeta;
    in
    inputs.flake-parts.lib.mkFlake { inherit inputs; } {
      imports = [
        inputs.easy-hosts.flakeModule
      ];

      flake.systemConfigs = linuxHosts;
      flake.homeConfigurations = linuxHomeConfigs;

      systems = [
        "aarch64-darwin"
        "aarch64-linux"
        "x86_64-linux"
      ];

      perSystem =
        { pkgs, system, ... }:
        {
          formatter = pkgs.nixfmt;
          # Used by `activate`, `nix:switch`, and CI to run system-manager.
          packages = lib.optionalAttrs (builtins.hasAttr system inputs.system-manager.packages) {
            system-manager = inputs.system-manager.packages.${system}.default;
          };
        };

      easy-hosts = {
        autoConstruct = true;
        path = ./hosts;

        # easy-hosts copies hosts/ to its own store path, so a host module cannot
        # import ../../modules. It takes shared modules from these arguments.
        shared.specialArgs = {
          darwinHost = ./modules/darwin/host.nix;
          # Hosts made from the template before darwinHost import this directly.
          hmDarwinModule = ./home/darwin.nix;
          workMac = ./modules/darwin/work-mac.nix;
        };

        perClass = class: {
          modules =
            if class == "darwin" then
              [
                ./modules/darwin/config.nix
                ./modules/darwin/system.nix
                ./modules/darwin/apps.nix
                ./modules/darwin/container.nix

                inputs."nix-hex-box".darwinModules.default
                inputs.nix-homebrew.darwinModules.nix-homebrew
                inputs.home-manager.darwinModules.home-manager
                (
                  { pkgs, ... }:
                  {
                    home-manager.useGlobalPkgs = true;
                    home-manager.useUserPackages = true;
                    home-manager.verbose = true;
                    home-manager.extraSpecialArgs.inputs = inputs;
                    home-manager.backupCommand = "${pkgs.writeShellScript "hm-backup" ''
                      set -eo pipefail
                      [ $# -ge 1 ] || exit 0
                      target="$HOME/.hm_bkup/''${1#"$HOME"/}"
                      mkdir -p "$(dirname "$target")"
                      # Keep earlier backups, and never prompt: a prompt stops activation.
                      ${pkgs.coreutils}/bin/mv -f --backup=numbered -- "$1" "$target"
                    ''}";
                  }
                )
              ]
            else
              [ ];
        };
      };
    };
}
