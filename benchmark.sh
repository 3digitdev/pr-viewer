#!/bin/zsh
set -eu
if (( $# != 1 )); then
  echo 'Usage: ./benchmark.sh /absolute/path/to/github-contents-response.json'
  exit 1
fi
benchmark_source="${1:A}"
cd "$(dirname "$0")"
mkdir -p .build/performance-cache
CLANG_MODULE_CACHE_PATH="$PWD/.build/performance-cache" swiftc -O -parse-as-library -D VERIFY Sources/PRViewer/*.swift Tests/PerformanceBenchmarks/RenderBenchmark.swift -o .build/render-benchmark
.build/render-benchmark "$benchmark_source"
