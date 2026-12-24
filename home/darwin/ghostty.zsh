# Source Ghostty's shell integration here because cmux sets a non-standard
# GHOSTTY_RESOURCES_DIR layout. Return to enableZshIntegration in ghostty.nix
# once cmux fixes it: https://github.com/manaflow-ai/cmux/issues/1309
if [[ -n ${GHOSTTY_RESOURCES_DIR:-} ]]; then
  source "${GHOSTTY_RESOURCES_DIR}/shell-integration/zsh/ghostty-integration" 2> /dev/null ||
    source "${GHOSTTY_RESOURCES_DIR%/ghostty}/shell-integration/ghostty-integration.zsh" 2> /dev/null
fi
