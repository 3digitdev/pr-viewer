#!/bin/zsh
set -eu
cd "$(dirname "$0")"
mkdir -p .build/verification-cache
CLANG_MODULE_CACHE_PATH="$PWD/.build/verification-cache" swiftc -parse-as-library -D VERIFY Sources/PRViewer/*.swift Tests/PRViewerTests/PRViewerTests.swift -o .build/verify
.build/verify
