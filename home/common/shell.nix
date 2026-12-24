# Cross-platform zsh setup and prompt. home/darwin and home/linux.nix add the
# platform-specific parts.
{
  config,
  pkgs,
  lib,
  ...
}:
let
  # Escaped code points survive editors, formatters and copy-paste that strip
  # the Private Use Area. JSON needs surrogate pairs above U+FFFF.
  promptIcons = lib.mapAttrs (_: escaped: builtins.fromJSON ''"${escaped}"'') {
    directory = ''\uDB83\uDDCF''; # U+F0DCF
    duration = ''\uF0E7'';
    git_branch = ''\uF417'';
    linux = ''\uF17C'';
    macos = ''\uF302'';
    time = ''\uDB82\uDD96''; # U+F0996
  };
in
{
  programs.zsh = {
    enable = true;
    enableCompletion = true;
    autosuggestion.enable = true;
    syntaxHighlighting.enable = true;
    dotDir = config.home.homeDirectory;
    history = {
      size = 50000;
      save = 50000;
      # Keep one copy of each command: drop older duplicates when a command
      # is reused, never write duplicates, and skip them when searching.
      ignoreAllDups = true;
      saveNoDups = true;
      findNoDups = true;
    };
    oh-my-zsh = {
      enable = true;
      # The pure-Zsh prompt below owns prompt rendering.
      theme = "";
      extraConfig = ''
        zstyle ':omz:alpha:lib:git' async-prompt off

        # Always retain the completion functions belonging to the configured
        # Zsh package. Long-lived terminal servers may not inherit newer Nix
        # profile variables before they launch a fresh shell.
        fpath=("${pkgs.zsh}/share/zsh/${pkgs.zsh.version}/functions" $fpath)

        # Home Manager adds completion directories from every Nix profile.
        # Canonicalize symlinked duplicates before compinit scans them, and
        # prefer the complete Nix-provided function set over macOS's duplicate.
        typeset -aU _hm_canonical_fpath
        for _hm_fpath_dir in $fpath; do
          [[ -d "$_hm_fpath_dir" ]] || continue
          [[ "$_hm_fpath_dir" == /usr/share/zsh/*/functions ]] && continue
          _hm_canonical_fpath+=("''${_hm_fpath_dir:A}")
        done
        fpath=("''${_hm_canonical_fpath[@]}")
        unset _hm_canonical_fpath _hm_fpath_dir
      '';
      plugins = [
        "git"
        "sudo"
        "colored-man-pages"
        "command-not-found"
        "extract"
        "safe-paste"
        "z"
      ];
    };
    # Platform modules use order 980, between the shared setup and the prompt.
    # Everything stays below the default (1000), so other modules load after it.
    initContent = lib.mkMerge [
      (lib.mkOrder 970 (
        lib.concatStringsSep "\n" [
          (builtins.readFile ./zsh/editing.zsh)
          ''
            if [[ -f "$HOME/.zshrc.local" ]]; then
              source "$HOME/.zshrc.local"
            fi
          ''
          (builtins.readFile ./zsh/mise.zsh)
          (builtins.readFile ./zsh/navigation.zsh)
          (builtins.readFile ./zsh/ls.zsh)
          (builtins.readFile ./zsh/terminal.zsh)
          (builtins.readFile ./zsh/zsh-z.zsh)
          (builtins.readFile ./zsh/git.zsh)
        ]
      ))
      (lib.mkOrder 990 ''
        typeset -gA __prompt_icons=(${
          lib.escapeShellArgs (
            lib.concatLists (
              lib.mapAttrsToList (name: glyph: [
                name
                glyph
              ]) promptIcons
            )
          )
        })
        ${builtins.readFile ./zsh/prompt.zsh}
      '')
    ];
  };

  home.sessionVariables = {
    # zsh/ls.zsh provides `ls` through eza, so skip Oh My Zsh's slow BSD `ls -G`
    # capability probe and preserve the intended colored listing behavior.
    DISABLE_LS_COLORS = "true";
    # Mise only needs a full environment check after `cd`; avoid rerunning it
    # after every command while retaining immediate directory-change updates.
    MISE_HOOK_ENV_CHPWD_ONLY = "true";
  };

  home.sessionPath = [
    "${config.home.homeDirectory}/bin"
    "${config.home.homeDirectory}/.local/bin"
  ];

  home.shellAliases = {
    # `ls` itself is a function in zsh/ls.zsh.
    ll = "ls -l";
    la = "ls -a";
    lla = "ls -la";
    lt = "eza --tree --icons=auto --git";
    less = "bat";
    cat = "bat";
    # Executables cannot mutate their parent shell, so evaluate only the
    # assignment/unset command emitted by these Home Manager-managed helpers.
    "bw-unlock" = ''eval "$("$HOME/.local/bin/bw-unlock" --shell)"'';
    "bw-lock" = ''eval "$("$HOME/.local/bin/bw-lock" --shell)"'';
  };
}
