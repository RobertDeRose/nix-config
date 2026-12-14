#!/usr/bin/env bash
# Resolve the pushed GitHub branch for both disposable bootstrap tests.
BRANCH="$(git branch --show-current)"
REPO="$(bash ./bootstrap.sh --print-origin)"

if [ -z "$BRANCH" ]; then
  echo "ERROR: the bootstrap test must be run from a named branch."
  exit 1
fi

# Validate branch name doesn't contain URL-breaking characters.
# Note: '/' in branch names is fine — GitHub raw URLs resolve them correctly.
if [[ $BRANCH =~ [[:space:]\?\#] ]]; then
  echo "ERROR: Branch name '$BRANCH' contains characters that break URL construction."
  exit 1
fi

if [[ -z $REPO ]]; then
  echo "ERROR: the bootstrap test requires a GitHub origin." >&2
  exit 1
fi

if ! git rev-parse --verify --quiet "origin/$BRANCH" > /dev/null; then
  echo "WARNING: origin/$BRANCH does not exist yet, so the bootstrap test cannot exercise this branch."
  echo "         Push this branch first, then rerun the bootstrap test."
  exit 1
fi

if ! git diff --quiet || ! git diff --cached --quiet; then
  echo "WARNING: Local changes are not pushed to origin and will not be tested by the bootstrap test."
fi

if [ "$(git rev-list --count "origin/$BRANCH..HEAD")" -gt 0 ]; then
  echo "WARNING: This branch has local commits not pushed to origin/$BRANCH; they will not be tested."
fi

BOOTSTRAP_URL="https://raw.githubusercontent.com/$REPO/$BRANCH/bootstrap.sh"
export REPO BRANCH BOOTSTRAP_URL
