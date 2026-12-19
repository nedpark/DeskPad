#!/bin/sh
set -eu
cd "$(dirname "$0")/../.."
test_dir=$(mktemp -d)
trap 'rm -rf "$test_dir"' EXIT
swiftc Yonder/HighPerformance/HighPerformanceMedia.swift Yonder/HighPerformance/HighPerformanceSRTP.swift Yonder/AppleHPReceptionReport.swift Tests/HighPerformanceReception/Harness.swift -o "$test_dir/tests"
"$test_dir/tests"
