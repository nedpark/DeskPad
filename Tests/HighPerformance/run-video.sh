#!/bin/sh
set -eu
cd "$(dirname "$0")/../.."
binary=$(mktemp -t yonder-hp-video)
trap 'rm -f "$binary"' EXIT
swiftc -parse-as-library -warnings-as-errors Yonder/HighPerformance/AppleHPVideoDepacketizer.swift Tests/HighPerformance/VideoDepacketizerHarness.swift -o "$binary"
"$binary"
