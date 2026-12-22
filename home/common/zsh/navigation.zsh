# Change to a parent directory: `up 3` = cd ../../..
# Arguments:
#   Number of levels, one by default.
# Returns:
#   The exit status of cd.
up() {
  local target="" i
  for ((i = 0; i < ${1:-1}; i++)); do target+="../"; done
  cd "$target" || return
}
# Oh My Zsh already provides `...`, `....`, and `.....`; retain only
# the custom `up N` helper and its one-level shorthand.
alias ..='up 1'
