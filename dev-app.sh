#!/bin/zsh
# Incremental debug build with separate app identity and no browser registration.
set -eu
cd "$(dirname "$0")"
exec ./build-app.sh --preview "$@"
