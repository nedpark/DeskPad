#!/bin/sh
set -eu
cd "$(dirname "$0")/../.."
binary=$(mktemp -t yonder-hp-auth)
trap 'rm -f "$binary"' EXIT
swiftc -parse-as-library -warnings-as-errors Yonder/HighPerformance/AppleHPAuthentication.swift Tests/HighPerformance/AuthenticationHarness.swift -o "$binary"
"$binary"
