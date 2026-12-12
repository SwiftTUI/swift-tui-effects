#!/usr/bin/env sh
# The library imports no Foundation module, as the layers of swift-tui that it
# builds on do not. A WASI app is one WebAssembly binary. One Foundation call in
# a module on its path links Foundation and its ICU data into that binary, and
# the smallest app grows from 20 MB to 62 MB (swift-tui has the measurement in
# Scripts/check_foundation_free_layers.sh). The library needs C math only, so
# its files import the platform's C library.
set -eu
repo_root=$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)
cd "$repo_root"
if rg -n --glob '*.swift' \
  '^[[:space:]]*(@[[:alnum:]_]+(\([^)]*\))?[[:space:]]+|(public|package|internal|fileprivate|private)[[:space:]]+)*import[[:space:]]+((struct|class|enum|protocol|typealias|func|var|let)[[:space:]]+)?(Foundation(Essentials|Internationalization|Networking|XML)?|CoreFoundation)\b' \
  Sources/SwiftTUIEffects; then
  echo 'Foundation imports are forbidden in the library SwiftTUIEffects.' >&2
  exit 1
else
  status=$?
  [ "$status" -eq 1 ] || exit "$status"
fi
