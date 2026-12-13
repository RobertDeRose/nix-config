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
  local platform="" arch="" option
  local plugin="$HOMEBREW_PREFIX/libexec/container-plugins/container-krun-runtime"
  if [[ $1 == --debug ]]; then
    global_opts=("$1")
    shift
  fi
  if [[ ($1 == run || $1 == create) && -x $plugin/bin/container-krun-runtime ]]; then
    # Stop at the image. Skip values as a unit so a label, environment value
    # or application argument named --runtime cannot select the runtime.
    for ((i = 2; i <= $#; i++)); do
      option=${argv[i]}
      if [[ $option == --network ]]; then
        option="--network=${argv[++i]}"
      fi
      case "$option" in
        # A network name alone cannot establish krun's allocationOnly requirement.
        --network=none) ;;
        --runtime | --runtime=* | --rosetta | --virtualization | --network=*)
          command container "${global_opts[@]}" "$@"
          return
          ;;
        --) break ;;
        --platform) platform=${argv[++i]} ;;
        --platform=*) platform=${option#*=} ;;
        --arch | -a) arch=${argv[++i]} ;;
        --arch=* | -a=*) arch=${option#*=} ;;
        -?=* | --*=*) ;;
        --debug | --interactive | --tty | --detach | --init | --no-dns | --read-only | --rm | --remove | --ssh) ;;
        -[itd]*) ;;
        -*) ((i++)) ;;
        *) break ;;
      esac
    done
    # Apple also enables Rosetta implicitly for amd64 on Apple Silicon.
    local target=${platform:-${arch:-${CONTAINER_DEFAULT_PLATFORM:-}}}
    case "/$target/" in
      */amd64/* | */x86_64/*) ;;
      *) set -- "$1" --runtime container-krun-runtime "${@:2}" ;;
    esac
  fi
  command container "${global_opts[@]}" "$@"
}
