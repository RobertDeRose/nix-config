#!/usr/bin/env bash
# Keep the Home Manager include global and first in the writable SSH config.
set -euo pipefail

cfg="$HOME/.ssh/config"
line="Include ~/.ssh/config.d/nix.conf"

# linkGeneration retires old Home Manager links. Never edit a remaining link.
if [[ -L $cfg || (-e $cfg && ! -w $cfg) ]]; then
  echo "warning: add '$line' at the top of the externally managed $cfg" >&2
  exit 0
fi

mkdir -p "$HOME/.ssh"
tmp="$(mktemp "$cfg.XXXXXXXX")"
trap 'rm -f "$tmp"' EXIT
printf '%s\n' "$line" > "$tmp"
if [[ -f $cfg ]]; then
  # An include below Host or Match applies only inside that block.
  awk '
    tolower($1) == "include" && (NF == 2 || $3 ~ /^#/) &&
      ($2 == "~/.ssh/config.d/nix.conf" || $2 == "\"~/.ssh/config.d/nix.conf\"") { next }
    { print }
  ' "$cfg" >> "$tmp"
  if cmp -s "$cfg" "$tmp"; then
    exit 0
  fi
fi
mv "$tmp" "$cfg"
