# Prefer krun for interactive run/create when the registered plugin exists.
# An option missing from the lists below leaves the command unchanged, so a
# newer CLI falls back to Apple's default runtime instead of being misparsed.
# Globals:
#   CONTAINER_DEFAULT_PLATFORM: Platform the CLI uses without --platform or --arch.
#   HOMEBREW_PREFIX: Prefix containing Apple Container and its plugins.
# Arguments:
#   Original container CLI arguments, including any command after the image.
# Returns:
#   The CLI status. Never retry a command that may already have started.
container() {
  emulate -L zsh
  # Options of `container run` and `container create` in CLI 1.7.1. Left out on
  # purpose: --runtime, --rosetta and --virtualization need the runtime the
  # caller or Apple picks, and --help and --version start nothing.
  local -a boolean_options=(
    --debug --detach -d --init --interactive -i --no-dns --read-only
    --remove --rm --ssh --tty -t
  )
  local -a value_options=(
    --arch -a --cap-add --cap-drop --cidfile --cpus -c --cwd --dns
    --dns-domain --dns-option --dns-search --entrypoint --env -e --env-file
    --gid --init-image --kernel -k --kernel-arg --label -l --masked-path
    --max-concurrent-downloads --memory -m --mount --name --network --os
    --platform --progress --publish -p --publish-socket --read-only-path
    --scheme --shm-size --tmpfs --uid --ulimit --user -u --volume -v
    --workdir -w
  )
  local -a original=("$@") global_options=()
  local plugin="$HOMEBREW_PREFIX/libexec/container-plugins/container-krun-runtime"
  local option name value letter image platform="" arch=""
  local -i i

  if [[ $1 == --debug ]]; then
    global_options=("$1")
    shift
  fi
  if [[ ($1 != run && $1 != create) || ! -x $plugin/bin/container-krun-runtime ]]; then
    command container "${original[@]}"
    return
  fi

  # Stop at the image. Skip values as a unit so a label, environment value
  # or application argument named --runtime cannot select the runtime.
  for ((i = 2; i <= $#; i++)); do
    option=${argv[i]}
    [[ $option == -- || $option != -* ]] && break
    name=${option%%=*}
    if ((${value_options[(Ie)$name]})); then
      if [[ $option == *=* ]]; then
        value=${option#*=}
      else
        value=${argv[++i]}
      fi
      case "$name" in
        --platform) platform=$value ;;
        --arch | -a) arch=$value ;;
        --network)
          # A network name alone cannot establish krun's allocationOnly requirement.
          if [[ $value != none ]]; then
            command container "${original[@]}"
            return
          fi
          ;;
      esac
    elif ((! ${boolean_options[(Ie)$option]})); then
      # Accept bundled short flags such as -it.
      for letter in "${(@s::)option#-}"; do
        if ((! ${boolean_options[(Ie)-$letter]})); then
          command container "${original[@]}"
          return
        fi
      done
    fi
  done

  platform=${platform:-$arch}
  if [[ -z $platform ]]; then
    # Apple runs an image's only platform, even if the default names another.
    # The CLI cannot list the platforms of an image that is not downloaded yet.
    image=${argv[i]}
    [[ $image == -- ]] && image=${argv[i + 1]}
    if command container image inspect "$image" 2> /dev/null |
      jq -e 'all(.[].variants[]; .platform.architecture != "arm64")' &> /dev/null; then
      platform=amd64
    else
      platform=${CONTAINER_DEFAULT_PLATFORM:-}
    fi
  fi

  # Apple enables Rosetta for amd64 on Apple Silicon, which krun rejects.
  case "/$platform/" in
    */amd64/* | */x86_64/* | */x86-64/*) command container "${original[@]}" ;;
    *) command container "${global_options[@]}" "$1" --runtime container-krun-runtime "${@:2}" ;;
  esac
}
