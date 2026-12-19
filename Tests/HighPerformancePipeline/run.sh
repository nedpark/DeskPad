#!/bin/sh
set -eu
cd "$(dirname "$0")/../.."
pipeline_test_dir=$(mktemp -d)
trap 'rm -rf "$pipeline_test_dir"' EXIT
swiftc -target "$(uname -m)-apple-macos14.0" Yonder/HighPerformance/HighPerformanceMedia.swift Yonder/HighPerformance/HighPerformancePlayback.swift Yonder/HighPerformancePCMAudio.swift Yonder/HighPerformanceNativeVideoDecoder.swift Yonder/HighPerformance/AppleHPVideoDepacketizer.swift Yonder/AppleHPHEVCDepacketizer.swift Yonder/HighPerformance/HighPerformanceMediaPipeline.swift Yonder/AppleHPHEVCReferenceGuard.swift Tests/HighPerformancePipeline/Harness.swift -o "$pipeline_test_dir/tests"
"$pipeline_test_dir/tests" Tests/HighPerformancePlayback/black.h264
"$pipeline_test_dir/tests" Tests/HighPerformancePlayback/intra-nonidr.h264
sdk=$(xcrun --sdk iphonesimulator --show-sdk-path)
xcrun swiftc -typecheck -target arm64-apple-ios26.0-simulator -sdk "$sdk" Yonder/HighPerformance/HighPerformanceMedia.swift Yonder/HighPerformance/HighPerformancePlayback.swift Yonder/HighPerformancePCMAudio.swift Yonder/HighPerformanceNativeVideoDecoder.swift Yonder/HighPerformance/AppleHPVideoDepacketizer.swift Yonder/AppleHPHEVCDepacketizer.swift Yonder/HighPerformance/HighPerformanceMediaPipeline.swift Yonder/AppleHPHEVCReferenceGuard.swift
