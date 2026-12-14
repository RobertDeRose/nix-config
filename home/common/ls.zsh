unalias ls 2> /dev/null || true

# Translate BSD time sorting to eza, where -t takes a timestamp field.
# Arguments:
#   eza arguments, with -lt for newest first and -ltr for oldest first.
# Returns:
#   The exit status of eza.
ls() {
  emulate -L zsh
  local arg flags suffix
  local -i long=0 bytime=0 reverse=0
  local -a args defaults=(--icons=auto --git)
  while (($#)); do
    arg=$1
    shift
    case "$arg" in
      --)
        args+=("--" "$@")
        break
        ;;
      --long) long=1 ;;
      --reverse)
        reverse=1
        continue
        ;;
      -[^-]*)
        # Everything from the first value-taking flag belongs to eza.
        flags=${arg%%[FILsw]*}
        suffix=${arg#"$flags"}
        [[ $flags == *l* ]] && long=1
        [[ $flags == *t* ]] && bytime=1
        [[ $flags == *r* ]] && reverse=1
        arg=${flags//[tr]/}$suffix
        [[ $arg == - ]] && continue
        ;;
    esac
    args+=("$arg")
  done
  ((long || bytime)) && defaults+=(--sort=modified)
  ((bytime != reverse)) && defaults+=(--reverse)
  command eza "${defaults[@]}" "${args[@]}"
}
