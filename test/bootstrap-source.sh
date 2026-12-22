#!/usr/bin/env bash
# Resolve what the disposable bootstrap tests download. Source from Bash.

# Find the pushed GitHub branch to test, from the repository root.
# The guests download it, so warn about local changes they cannot see.
# Globals:
#   REPO: Set to the lowercase owner/repo of origin.
#   BRANCH: Set to the current branch.
# Outputs:
#   Errors and warnings to stderr.
# Returns:
#   Non-zero if the branch cannot be downloaded from GitHub.
resolve_bootstrap_source() {
  BRANCH="$(git branch --show-current)"
  REPO="$(bash ./bootstrap.sh --print-origin)"

  if [[ -z $BRANCH ]]; then
    echo "ERROR: the bootstrap test must be run from a named branch." >&2
    return 1
  fi

  # GitHub raw URLs accept '/' in a branch name, but not these characters.
  if [[ $BRANCH =~ [[:space:]\?\#] ]]; then
    echo "ERROR: Branch name '$BRANCH' contains characters that break URL construction." >&2
    return 1
  fi

  if [[ -z $REPO ]]; then
    echo "ERROR: the bootstrap test requires a GitHub origin." >&2
    return 1
  fi

  if ! git rev-parse --verify --quiet "origin/$BRANCH" > /dev/null; then
    echo "ERROR: origin/$BRANCH does not exist yet, so the bootstrap test cannot exercise this branch." >&2
    echo "       Push this branch first, then rerun the bootstrap test." >&2
    return 1
  fi

  if ! git diff --quiet || ! git diff --cached --quiet; then
    echo "WARNING: Local changes are not pushed to origin and will not be tested by the bootstrap test." >&2
  fi

  if [[ "$(git rev-list --count "origin/$BRANCH..HEAD")" -gt 0 ]]; then
    echo "WARNING: This branch has local commits not pushed to origin/$BRANCH; they will not be tested." >&2
  fi
}
