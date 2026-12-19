#!/bin/sh
set -eu
cd "$(dirname "$0")/../.."
srtp_test_dir=$(mktemp -d)
trap 'rm -rf "$srtp_test_dir"' EXIT
swiftc Yonder/HighPerformance/HighPerformanceMedia.swift Yonder/HighPerformance/HighPerformanceSRTP.swift Tests/HighPerformanceSRTP/main.swift -o "$srtp_test_dir/tests"
"$srtp_test_dir/tests" Tests/HighPerformanceSRTP/vectors.json
