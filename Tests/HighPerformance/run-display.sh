#!/bin/sh
set -eu
cd "$(dirname "$0")/../.."
binary=$(mktemp -t yonder-hp-display)
trap 'rm -f "$binary"' EXIT
swiftc -parse-as-library -warnings-as-errors Yonder/HighPerformance/AppleHPDisplayConfiguration.swift Tests/HighPerformance/DisplayConfigurationHarness.swift -o "$binary"
"$binary"
