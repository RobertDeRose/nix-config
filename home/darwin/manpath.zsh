# cmux/Ghostty can preseed MANPATH too narrowly, which makes macOS `man`
# lose the system manuals. Keep Homebrew's path without invoking
# `manpath` unless the terminal-provided value is missing / incomplete.
if [[ -n ${HOMEBREW_PREFIX:-} && -d "${HOMEBREW_PREFIX}/share/man" ]]; then
  case ":${MANPATH:-}:" in
    *:"${HOMEBREW_PREFIX}/share/man":*) ;;
    *) export MANPATH="${HOMEBREW_PREFIX}/share/man${MANPATH:+:$MANPATH}" ;;
  esac
fi
if [[ -n ${HOMEBREW_PREFIX:-} && -d "${HOMEBREW_PREFIX}/share/info" ]]; then
  case ":${INFOPATH:-}:" in
    *:"${HOMEBREW_PREFIX}/share/info":*) ;;
    *) export INFOPATH="${HOMEBREW_PREFIX}/share/info${INFOPATH:+:$INFOPATH}" ;;
  esac
fi
if [[ -n ${MANPATH:-} && ":$MANPATH:" != *:/usr/share/man:* ]]; then
  typeset -aU default_manpath extra_manpath manpath
  default_manpath=(${(s/:/)$(env -u MANPATH manpath 2> /dev/null)})
  extra_manpath=(${(s/:/)MANPATH})
  manpath=($default_manpath $extra_manpath)
fi
