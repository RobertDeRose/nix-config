if command -v mise > /dev/null 2>&1; then
  # Export here as well as through Home Manager session variables: a
  # long-lived terminal server can inherit the "already sourced" guard
  # while missing variables introduced by a newer generation.
  export MISE_HOOK_ENV_CHPWD_ONLY=true

  # Capture the real executable before activation replaces `mise` with a
  # shell function, then reuse generated completion until it changes.
  mise_bin="$(whence -p mise)"
  eval "$(mise activate zsh)"
  # Even with chpwd-only checks, mise's stock precmd hook still launches
  # the binary after ordinary commands. Its chpwd hook and command wrapper
  # are sufficient for this workflow.
  autoload -Uz add-zsh-hook
  add-zsh-hook -d precmd _mise_hook_precmd

  mise_completion_dir="${XDG_CACHE_HOME:-$HOME/.cache}/mise"
  mise_completion="$mise_completion_dir/completion.zsh"
  if [[ ! -s $mise_completion || $mise_bin -nt $mise_completion ]]; then
    mkdir -p "$mise_completion_dir"
    mise_completion_tmp="$mise_completion.$$"
    if mise completion zsh >| "$mise_completion_tmp"; then
      mv -f "$mise_completion_tmp" "$mise_completion"
    else
      rm -f "$mise_completion_tmp"
    fi
  fi
  if [[ -s $mise_completion ]]; then
    source "$mise_completion"
  else
    source <(mise completion zsh)
  fi
fi
