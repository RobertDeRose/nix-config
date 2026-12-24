# Zsh-z only needs to record a directory when it changes. Tracking on
# every prompt adds avoidable file-write work after every command while
# providing no extra navigation value.
if (($+functions[_zshz_precmd])); then
  autoload -Uz add-zsh-hook
  add-zsh-hook -d precmd _zshz_precmd
  __zshz_track_directory() {
    _zshz_precmd
  }
  add-zsh-hook chpwd __zshz_track_directory
  __zshz_track_directory
fi
