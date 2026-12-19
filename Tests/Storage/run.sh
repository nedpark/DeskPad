#!/bin/sh
set -eu
cd "$(dirname "$0")/../.."
binary=$(mktemp -t yonder-storage-tests)
trap 'rm -f "$binary"' EXIT
swiftc -parse-as-library -warnings-as-errors Yonder/Connections/ConnectionStore.swift Tests/Storage/main.swift -o "$binary"
"$binary"
