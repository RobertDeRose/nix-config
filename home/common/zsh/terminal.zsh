# Helix is the default (home.sessionVariables in core.nix); prefer Zed
# inside Zed's terminal.
if [[ -n ${ZED_TERM:-} || -n ${ZED_WORKTREE_ROOT:-} ]]; then
  export EDITOR="zed --wait"
  export VISUAL="zed --wait"
fi

# Ghostty/cmux already reports the working directory and terminal title.
# Avoid Oh My Zsh's duplicate OSC 7/title hooks; its URL encoder is
# particularly expensive for deeply nested working directories.
if [[ -n ${GHOSTTY_RESOURCES_DIR:-} || -n ${CMUX_SHELL_INTEGRATION:-} ]]; then
  DISABLE_AUTO_TITLE=true
  autoload -Uz add-zsh-hook
  add-zsh-hook -d precmd omz_termsupport_precmd
  add-zsh-hook -d precmd omz_termsupport_cwd
  add-zsh-hook -d preexec omz_termsupport_preexec
fi
