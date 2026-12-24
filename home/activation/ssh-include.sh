#!/usr/bin/env bash
# Keep the Home Manager include global and first in the writable SSH config.
# Usage: ssh-include.sh INCLUDE_PATH
# ~/.ssh must exist.
set -euo pipefail

cfg="$HOME/.ssh/config"
include="$1"
line="Include $include"

# linkGeneration retires old Home Manager links. Never edit a remaining link.
if [[ -L $cfg || (-e $cfg && ! -w $cfg) ]]; then
  echo "Skipping externally managed config $cfg; add '$line' at the top" >&2
  exit 0
fi

tmp="$(mktemp "$cfg.XXXXXXXX")"
trap 'rm -f "$tmp"' EXIT
printf '%s\n' "$line" > "$tmp"
if [[ -f $cfg ]]; then
  # An include below Host or Match applies only inside that block.
  awk -v path="$include" '
    tolower($1) == "include" && (NF == 2 || $3 ~ /^#/) &&
      ($2 == path || $2 == "\"" path "\"") { next }
    { print }
  ' "$cfg" >> "$tmp"
  if cmp -s "$cfg" "$tmp"; then
    exit 0
  fi
fi
mv "$tmp" "$cfg"
