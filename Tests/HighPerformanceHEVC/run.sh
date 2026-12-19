#!/bin/sh
set -eu
cd "$(dirname "$0")/../.."
test_dir=$(mktemp -d)
trap 'rm -rf "$test_dir"' EXIT
swiftc -target "$(uname -m)-apple-macos14.0" Yonder/HighPerformance/HighPerformanceMedia.swift Yonder/HighPerformance/HighPerformancePlayback.swift Yonder/HighPerformancePCMAudio.swift Yonder/HighPerformanceNativeVideoDecoder.swift Yonder/HighPerformance/AppleHPVideoDepacketizer.swift Yonder/AppleHPHEVCDepacketizer.swift Yonder/HighPerformance/HighPerformanceMediaPipeline.swift Yonder/AppleHPHEVCReferenceGuard.swift Tests/HighPerformanceHEVC/Harness.swift -o "$test_dir/tests"
"$test_dir/tests" Tests/HighPerformancePlayback/red.hevc
"$test_dir/tests" Tests/HighPerformancePlayback/red444.hevc
