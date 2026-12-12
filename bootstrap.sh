#!/usr/bin/env bash
# bootstrap.sh — Bootstrap a new machine from scratch.
# Usage:
#   ./bootstrap.sh [hostname]
# or, for a one-liner from the web:
#   sh -c 'curl -sSfL https://raw.githubusercontent.com/RobertDeRose/nix-config/main/bootstrap.sh | bash -s -- [hostname]'
# To test a branch or fork before merging, set BRANCH and/or REPO:
#   curl -sSfL https://raw.githubusercontent.com/RobertDeRose/nix-config/<branch>/bootstrap.sh | BRANCH=<branch> bash -s -- [hostname]
#   curl -sSfL https://raw.githubusercontent.com/<owner>/nix-config/main/bootstrap.sh | REPO=<owner>/nix-config bash -s -- [hostname]
# NIX_CONFIG_DIR sets the clone location (default: ~/workspace/personal/nix-config).

set -euo pipefail

# Identify the GitHub repository for a local checkout.
# Arguments:
#   $1: Directory in the checkout.
# Outputs:
#   Lowercase owner/repo, or nothing for a missing or unsupported origin.
# Returns:
#   Zero even when no GitHub origin can be identified.
origin_repo() {
  local url prefix
  url="$(git -C "$1" remote get-url origin 2> /dev/null)" || return 0
  case "$url" in
    https://github.com/*) prefix='https://github.com/' ;;
    ssh://git@github.com/*) prefix='ssh://git@github.com/' ;;
    git@github.com:*) prefix='git@github.com:' ;;
    *) return 0 ;;
  esac
  url="${url#"$prefix"}"
  url="${url%/}"
  url="${url%.git}"
  printf '%s' "$url" | tr '[:upper:]' '[:lower:]'
}

# The container test uses the same parser as the standalone download.
if [[ ${1:-} == --print-origin ]]; then
  origin_repo .
  exit 0
fi

# Keep this check self-contained for curl | bash. The mise tasks also use
# it to validate the native platform or an explicit cross-platform target.
OS="$(uname -s | tr '[:upper:]' '[:lower:]')"
ARCH="$(uname -m)"
if [[ ${1:-} == --print-platform ]]; then
  OS="${2:-$OS}"
  ARCH="${3:-$ARCH}"
fi
[[ $ARCH != arm64 ]] || ARCH=aarch64
case "$ARCH-$OS" in
  aarch64-darwin | aarch64-linux | x86_64-linux) ;;
  *)
    echo "ERROR: Unsupported platform '$ARCH-$OS'. Use aarch64-darwin, aarch64-linux or x86_64-linux." >&2
    exit 1
    ;;
esac
if [[ ${1:-} == --print-platform ]]; then
  printf '%s\n' "$ARCH-$OS"
  exit 0
fi

HOSTNAME="${1:-$(hostname -s)}"
BRANCH_OVERRIDE="${BRANCH:-}"
REPO="${REPO:-RobertDeRose/nix-config}"
BRANCH="${BRANCH:-main}"

if [[ $REPO != "RobertDeRose/nix-config" || $BRANCH != "main" ]]; then
  echo "==> Using repo=$REPO branch=$BRANCH"
fi
REPO_URL="https://github.com/${REPO}.git"
# Clone under ~/workspace/personal/ so home/common/git.nix's includeIf applies.
NIX_CONFIG_DIR="${NIX_CONFIG_DIR:-$HOME/workspace/personal/nix-config}"

# ------------------------------------------------------------------ #
# macOS: install Xcode Command Line Tools if missing
# ------------------------------------------------------------------ #
if [[ $OS == darwin ]] && ! xcode-select -p &> /dev/null; then
  echo "==> Installing Xcode Command Line Tools..."
  touch /tmp/.com.apple.dt.CommandLineTools.installondemand.in-progress

  PROD=$(softwareupdate -l 2> /dev/null | grep "\*.*Command Line" | tail -n 1 | sed 's/^[^C]* //')

  if [[ -n $PROD ]]; then
    softwareupdate -i "$PROD" --verbose
    rm -f /tmp/.com.apple.dt.CommandLineTools.installondemand.in-progress
    echo "    Xcode Command Line Tools installed."
  else
    rm -f /tmp/.com.apple.dt.CommandLineTools.installondemand.in-progress
    echo "ERROR: No Command Line Tools update found via softwareupdate."
    echo "       Install manually: xcode-select --install"
    exit 1
  fi
fi

# ------------------------------------------------------------------ #
# Linux: install git if missing
# ------------------------------------------------------------------ #
if [[ $OS == linux ]] && ! command -v git &> /dev/null; then
  echo "==> Installing git..."
  command=("apt-get")
  [[ $(id -u) -ne 0 ]] && command=("sudo" "${command[@]}")
  "${command[@]}" update -qq && "${command[@]}" install -yqq git
fi

# ------------------------------------------------------------------ #
# Ensure we're inside the nix-config repo
# ------------------------------------------------------------------ #
WANT_REPO="$(printf '%s' "$REPO" | tr '[:upper:]' '[:lower:]')"

_repo_top="$(git rev-parse --show-toplevel 2> /dev/null || true)"
if [[ -n $_repo_top && "$(origin_repo "$_repo_top")" == "$WANT_REPO" ]]; then
  cd "$_repo_top"
  if [[ ${CI:-false} == true && -n ${GITHUB_WORKSPACE:-} && ! . -ef $GITHUB_WORKSPACE ]]; then
    echo "ERROR: Expected the CI checkout at $GITHUB_WORKSPACE." >&2
    exit 1
  fi
elif [[ ${CI:-false} == true && -n ${GITHUB_WORKSPACE:-} ]]; then
  echo "ERROR: CI checkout does not match $REPO. Refusing to clone a different revision." >&2
  exit 1
elif [[ -e "$NIX_CONFIG_DIR/.git" ]]; then
  if ! _repo_prefix="$(git -C "$NIX_CONFIG_DIR" rev-parse --show-prefix 2> /dev/null)" ||
    [[ -n $_repo_prefix || "$(origin_repo "$NIX_CONFIG_DIR")" != "$WANT_REPO" ]]; then
    echo "ERROR: $NIX_CONFIG_DIR is not a checkout of $REPO (origin: $(git -C "$NIX_CONFIG_DIR" remote get-url origin 2> /dev/null || echo none))."
    echo "       Set REPO to match it, or NIX_CONFIG_DIR to another location."
    exit 1
  fi
  echo "==> Using existing clone at $NIX_CONFIG_DIR"
  cd "$NIX_CONFIG_DIR"
else
  echo "==> Cloning nix-config into $NIX_CONFIG_DIR (branch: $BRANCH)..."
  mkdir -p "$(dirname "$NIX_CONFIG_DIR")"
  git clone -b "$BRANCH" "$REPO_URL" "$NIX_CONFIG_DIR"
  cd "$NIX_CONFIG_DIR"
fi
unset _repo_top

# Check the requested revision before add-host can create a host branch.
if [[ -n $BRANCH_OVERRIDE ]]; then
  if [[ "$(git symbolic-ref --quiet HEAD)" != "refs/heads/$BRANCH_OVERRIDE" ]]; then
    echo "ERROR: $PWD is not on the requested branch '$BRANCH_OVERRIDE'."
    echo "       Check out '$BRANCH_OVERRIDE' there first, or unset BRANCH."
    exit 1
  fi
fi

export MISE_TRUSTED_CONFIG_PATHS="${PWD}"
MISE_CEILING_PATHS="$(dirname "$PWD")"

# ------------------------------------------------------------------ #
# Install mise if missing
# ------------------------------------------------------------------ #
if ! command -v mise &> /dev/null; then
  if [[ ! -e "$HOME/.local/bin/mise" ]]; then
    echo "==> Installing mise..."
    curl https://mise.run | sh
  fi
  export PATH="$HOME/.local/bin:$PATH"
  echo
fi

# ------------------------------------------------------------------ #
# Install mise-nix plugin if missing
# ------------------------------------------------------------------ #
if ! mise plugin ls 2> /dev/null | grep -q '^nix$'; then
  echo "==> Installing mise-nix plugin..."
  mise plugin install nix https://github.com/jbadeau/mise-nix.git
fi

echo "==> Handing off to mise..."
export MISE_CEILING_PATHS
export MISE_AUTO_INSTALL=false
mise run nix:init "$HOSTNAME"
