#!/bin/sh
set -eu
cd "$(dirname "$0")/../.."
test_dir=$(mktemp -d)
trap 'rm -rf "$test_dir"' EXIT
swiftc -target "$(uname -m)-apple-macos14.0" Yonder/HighPerformance/HighPerformanceMedia.swift Yonder/HighPerformance/HighPerformancePlayback.swift Yonder/HighPerformanceNativeVideoDecoder.swift Yonder/HighPerformancePCMAudio.swift Tests/HighPerformancePCMAudio/Harness.swift -o "$test_dir/tests"
"$test_dir/tests" Tests/HighPerformancePlayback/tone-sequence.aac-au
