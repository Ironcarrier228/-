#!/usr/bin/env sh
set -eu

if ! command -v rojo >/dev/null 2>&1; then
  echo "Rojo CLI is not installed or is not on PATH." >&2
  echo "Install Rojo first: https://rojo.space/docs/v7/getting-started/installation/" >&2
  exit 1
fi

rojo plugin install
