#!/bin/sh
set -eu
cd "$(dirname "$0")/../.."
binary=$(mktemp -t yonder-hp-udp)
trap 'rm -f "$binary"' EXIT
swiftc -parse-as-library -warnings-as-errors Yonder/HighPerformance/AppleHPUDPSocket.swift Tests/HighPerformance/UDPSocketHarness.swift -o "$binary"
"$binary"
