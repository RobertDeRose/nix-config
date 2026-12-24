# Search tracked files, skipping minified and vendored assets. `gg` belongs to
# the Oh My Zsh git plugin, so this uses a distinct name.
# Arguments:
#   git grep options and pattern.
# Returns:
#   The exit status of git grep.
ggrep() {
  git grep "$@" -- ':!*.svg' ':!*.min.js' ':!*.min.css' ':!*/vendor/*.css' ':!*/vendor/*.js'
}
