# Prefer krun for interactive run/create when the registered plugin exists.
# Globals:
#   HOMEBREW_PREFIX: Prefix containing Apple Container and its plugins.
# Arguments:
#   Original container CLI arguments, including any command after the image.
# Returns:
#   The CLI status. Never retry a command that may already have started.
container() {
  emulate -L zsh
  local -i i
  local -a global_opts=()
  local plugin="$HOMEBREW_PREFIX/opt/container/libexec/container-plugins/container-krun-runtime"
  if [[ $1 == --debug ]]; then
    global_opts=("$1")
    shift
  fi
  if [[ ($1 == run || $1 == create) && -x $plugin/bin/container-krun-runtime ]]; then
    # Stop at the image. Skip values as a unit so a label, environment value
    # or application argument named --runtime cannot select the runtime.
    for ((i = 2; i <= $#; i++)); do
      case "${argv[i]}" in
        --runtime | --runtime=*)
          command container "${global_opts[@]}" "$@"
          return
          ;;
        --) break ;;
        -?=* | --*=*) ;;
        --debug | --interactive | --tty | --detach | --init | --no-dns | --read-only | --rm | --remove | --rosetta | --ssh | --virtualization) ;;
        -[itd]*) ;;
        -*) ((i++)) ;;
        *) break ;;
      esac
    done
    set -- "$1" --runtime container-krun-runtime "${@:2}"
  fi
  command container "${global_opts[@]}" "$@"
}
