# home/common/git.nix
# Cross-platform git configuration.
{
  config,
  lib,
  pkgs,
  useremail,
  fullname,
  ...
}:
{
  # `programs.git` will generate the config file: ~/.config/git/config
  # to make git use this config file, `~/.gitconfig` should not exist!
  #    https://git-scm.com/docs/git-config#Documentation/git-config.txt---global
  home.activation.removeExistingGitconfig = lib.hm.dag.entryBefore [ "checkLinkTargets" ] ''
    [ -e ~/.gitconfig ] && mv -f ~/.gitconfig ~/.gitconfig.before_nix || true
  '';

  # Allowed signers file for SSH commit signature verification.
  # Maps your email to your public key so `git log --show-signature` works.
  home.file.".config/git/allowed_signers".text =
    "${useremail} ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIMh0unYuO0QLZdrqlTx63N1NwoIpwt4BfGwQVkYbOikA";

  programs.difftastic = {
    enable = pkgs.stdenv.hostPlatform.isLinux;
    git.enable = true;
  };

  programs.git = {
    enable = true;
    ignores = [
      ".DS_Store"
      ".jj"
      ".bash_history"
      ".shell"
      ".pi-subagents"
      ".pi"
    ];
    settings = {
      core = {
        autocrlf = "input";
        editor = "hx";
        whitespace = "trailing-space,space-before-tab";
      }
      // lib.optionalAttrs pkgs.stdenv.hostPlatform.isDarwin {
        pager = "bat -l gitlog -p";
      };
      pager = lib.optionalAttrs pkgs.stdenv.hostPlatform.isDarwin {
        diff = "hunk pager";
        show = "hunk pager";
      };
      commit = {
        gpgsign = pkgs.stdenv.hostPlatform.isDarwin;
        verbose = false;
      };
      credential.helper = "cache --timeout=3600";
      grep.lineNumber = true;
      gpg.ssh.allowedSignersFile = "~/.config/git/allowed_signers";
      init.defaultBranch = "main";
      merge.conflictstyle = "zdiff3";
      pull = {
        rebase = true;
        ff = "only";
      };
      rebase.autoStash = true;
      push = {
        default = "current";
        autoSetupRemote = true;
      };
      user = {
        name = fullname;
        email = useremail;
      };
      url."git@github.com:".insteadOf = "https://github.com/";
      tar."tar.xz".command = "xz -c";

      trim.bases = "main,dev";
    };
    includes = [
      {
        path = "~/workspace/personal/.gitconfig";
        condition = "gitdir:~/workspace/personal/";
      }
    ];
    signing = {
      format = "ssh";
      key = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIMh0unYuO0QLZdrqlTx63N1NwoIpwt4BfGwQVkYbOikA";
    };
  };

  programs.gh = {
    enable = true;
    gitCredentialHelper.enable = true;
  };

  # Let gh create a writable config so `gh auth login` can update it.
  xdg.configFile."gh/config.yml".enable = false;
  # Home Manager cleans up the previous generation's link in linkGeneration.
  home.activation.ghConfig = lib.hm.dag.entryAfter [ "linkGeneration" ] ''
    ghConfigDir=${lib.escapeShellArg "${config.xdg.configHome}/gh"}
    if [[ ! -e "$ghConfigDir/config.yml" && ! -L "$ghConfigDir/config.yml" ]]; then
      run env GH_CONFIG_DIR="$ghConfigDir" ${lib.getExe config.programs.gh.package} config set git_protocol ssh
    fi
  '';
}
