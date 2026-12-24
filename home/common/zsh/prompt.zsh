# Render the prompt in Zsh itself. Only Git status uses an external
# process; directory, time, duration, and exit status are shell-native.
# shell.nix sets __prompt_icons first, so no glyph appears in this file.
zmodload zsh/datetime
typeset -gF __prompt_command_started=0
typeset -g __prompt_os="${__prompt_icons[linux]}"
[[ $OSTYPE == darwin* ]] && __prompt_os="${__prompt_icons[macos]}"

# Record when a command starts.
# Globals:
#   __prompt_command_started: Set to the current time.
__prompt_preexec() {
  __prompt_command_started=$EPOCHREALTIME
}

# Compute the Git segment without taking optional index locks.
# Globals:
#   __prompt_icons: Read for the branch glyph.
#   psvar: Set to the branch name, for the segment's %1v escape.
#   REPLY: Set to the formatted segment, empty outside a worktree.
__prompt_git_status() {
  REPLY=""
  local status_output line branch oid xy
  local ahead=0 behind=0 stashes=0
  local staged=0 modified=0 untracked=0 conflicted=0
  local -a fields

  status_output="$(GIT_OPTIONAL_LOCKS=0 command git status \
    --porcelain=v2 --branch --show-stash 2> /dev/null)" || return

  while IFS= read -r line; do
    case "$line" in
      '# branch.head '*) branch="${line#\# branch.head }" ;;
      '# branch.oid '*) oid="${line#\# branch.oid }" ;;
      '# branch.ab '*)
        fields=(${(z)line})
        ahead="${fields[3]#+}"
        behind="${fields[4]#-}"
        ;;
      '# stash '*) stashes="${line#\# stash }" ;;
      '1 '* | '2 '*)
        fields=(${(z)line})
        xy=$fields[2]
        [[ ${xy[1]} != "." ]] && staged=1
        [[ ${xy[2]} != "." ]] && modified=1
        ;;
      'u '*) conflicted=1 ;;
      '? '*) untracked=1 ;;
    esac
  done <<< "$status_output"

  [[ -n $branch ]] || return
  [[ $branch == "(detached)" ]] && branch="@${oid[1,8]}"
  ((${#branch} > 42)) && branch="${branch[1,41]}…"
  # Oh My Zsh sets PROMPT_SUBST, so a name placed in PROMPT itself could run
  # commands. Zsh prints %1v as plain text.
  psvar=("$branch")

  local details=""
  ((staged)) && details+="+"
  ((modified)) && details+="!"
  ((untracked)) && details+="?"
  ((conflicted)) && details+="="
  ((ahead)) && details+="↑$ahead"
  ((behind)) && details+="↓$behind"
  ((stashes)) && details+="≡$stashes"

  REPLY=" %F{150}${__prompt_icons[git_branch]} %1v%f"
  [[ -n $details ]] && REPLY+=" %F{222}$details%f"
}

# Build the prompt from the last command's status and duration.
# Globals:
#   __prompt_command_started: Read, then reset to zero.
#   __prompt_icons, __prompt_os: Read for the segment glyphs.
#   PROMPT, RPROMPT: Set.
__prompt_precmd() {
  local last_status=$?
  local git_segment="" duration_segment="" prompt_character
  local -F 1 elapsed=0

  if ((__prompt_command_started > 0)); then
    elapsed=$((EPOCHREALTIME - __prompt_command_started))
    if ((elapsed >= 0.5)); then
      duration_segment=" %F{215}${__prompt_icons[duration]} ${elapsed}s%f"
    fi
  fi
  __prompt_command_started=0

  __prompt_git_status
  git_segment=$REPLY

  if ((last_status == 0)); then
    prompt_character='%F{150}$%f'
  else
    prompt_character='%F{210}$%f'
  fi

  PROMPT="%F{240}╭─%f %F{183}$__prompt_os%f %F{189}%n%f %F{111}${__prompt_icons[directory]} %2~%f$git_segment$duration_segment %F{217}${__prompt_icons[time]} %D{%H:%M}%f"$'\n'"%F{240}╰─%f $prompt_character "
  RPROMPT=""
}

autoload -Uz add-zsh-hook
add-zsh-hook preexec __prompt_preexec
add-zsh-hook precmd __prompt_precmd
# Run first so the duration excludes the other hooks, and so terminal
# integrations that wrap PROMPT see the finished one.
preexec_functions=(__prompt_preexec ${preexec_functions:#__prompt_preexec})
precmd_functions=(__prompt_precmd ${precmd_functions:#__prompt_precmd})
