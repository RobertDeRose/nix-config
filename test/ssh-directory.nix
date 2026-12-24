# Switch two homes to home/darwin/ssh.nix with Home Manager's own link step: an
# empty one, and one that holds only the config link of an older generation. The
# output lists the resulting mode of each ~/.ssh.
let
  inherit (builtins.getFlake (toString ../.)) inputs;
  inherit (inputs.home-manager.lib) hm homeManagerConfiguration;
  pkgs = inputs.nixpkgs.legacyPackages.${builtins.currentSystem};
  configure =
    module:
    (homeManagerConfiguration {
      inherit pkgs;
      modules = [
        module
        {
          home.username = "tester";
          home.homeDirectory = "/home/tester";
          home.stateVersion = "25.05";
        }
      ];
    }).config;
  old = configure { home.file.".ssh/config".text = "Host example"; };
  new = configure ../home/darwin/ssh.nix;
  steps = hm.dag.topoSort {
    inherit (new.home.activation)
      writeBoundary
      sshDirectory
      linkGeneration
      sshConfigInclude
      ;
  };
in
pkgs.runCommand "ssh-directory-modes" { } ''
  ${new.lib.bash.initHomeManagerLib}
  umask 022
  mkdir -p old new fresh upgraded/.ssh
  ln -s ${old.home-files} old/home-files
  ln -s ${new.home-files} new/home-files
  ln -s ${old.home-files}/.ssh/config upgraded/.ssh/config
  chmod 750 upgraded/.ssh
  oldGenPath=$PWD/old newGenPath=$PWD/new
  for home in fresh upgraded; do
    (
      export HOME=$PWD/$home
      ${pkgs.lib.concatMapStringsSep "\n" (step: step.data) steps.result}
      # The old link must be gone, or nothing was upgraded.
      [[ -f $HOME/.ssh/config && ! -L $HOME/.ssh/config ]]
      stat -c "$home %a" "$HOME/.ssh" >> $out
    )
  done
''
