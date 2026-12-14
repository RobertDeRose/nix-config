# home/common/core.nix
# Cross-platform CLI tools and programs — works on macOS and Linux.
{
  pkgs,
  ...
}:
{
  home.packages = with pkgs; [
    # archives
    zip
    xz
    unzip

    # utils
    bash # bash 5.x (macOS ships ancient 3.2)
    acli
    jq # lightweight and flexible command-line JSON processor
    pv # monitor data progress through a pipeline
    ripgrep # recursively searches directories for a regex pattern
    yq-go # yaml processor https://github.com/mikefarah/yq

    socat # replacement of openbsd-netcat
    nmap # utility for network discovery and security auditing

    # git tools
    git-absorb # automatic git commit --fixup
    git-filter-repo # fast git history rewriting
    git-trim # trim local tracking branches merged remotely

    # misc
    gnused
    gnutar
    gawk
    zstd

    # nix
    nixfmt
    nixd

    bitwarden-cli
  ];

  programs = {
    # cat/less replacement (aliased in shell.nix, used as the git log pager)
    bat.enable = true;

    # command-line fuzzy finder
    fzf = {
      enable = true;
      enableZshIntegration = true;
    };

    # modern replacement for 'ls'. The `ls`/`ll`/`la`/`lla` names come from
    # the `ls` wrapper in shell.nix, so Home Manager's eza aliases stay off.
    eza = {
      enable = true;
      git = true;
      icons = "auto";
      enableZshIntegration = false;
    };
  };

  home.sessionVariables = {
    VISUAL = "hx";
    EDITOR = "hx";
    GIT_EDITOR = "hx";
    GIT_SEQUENCE_EDITOR = "hx";
  };

  home.file = {
    # Global Claude Code instructions. Only this file is managed: Claude Code
    # and Orca rewrite ~/.claude/settings.json, so it stays unmanaged.
    ".claude/CLAUDE.md".text = builtins.readFile ../../dotfiles/claude/CLAUDE.md;

    ".hushlogin".text = "";
    ".sqliterc".text = ''
      .mode column
      .header on
    '';

    # Personal scripts — symlinked to ~/.local/bin/
    ".local/bin/bw-lock" = {
      source = ../../files/scripts/bw-lock;
      executable = true;
    };
    ".local/bin/bw-unlock" = {
      source = ../../files/scripts/bw-unlock;
      executable = true;
    };
    ".local/bin/rund" = {
      source = ../../files/scripts/rund;
      executable = true;
    };
  };
}
