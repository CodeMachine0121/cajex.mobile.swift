#!/usr/bin/env bash
#
# Builds TailscaleKit.xcframework (iOS device + iOS Simulator) from the official
# github.com/tailscale/libtailscale sources and installs it into
# Packages/CajexKit/Frameworks/, where Package.swift picks it up automatically
# as an iOS-only binaryTarget. Once the framework is present the embedded
# userspace Tailscale node is active; the Domain / Application / Features layers
# do not change.
#
# Requirements: Go (see go.mod of libtailscale), Xcode 16.1+ command line tools.
#
# Usage:
#   Scripts/build-libtailscale-xcframework.sh
#
# Optional environment variables:
#   LIBTAILSCALE_REF   Git ref of tailscale/libtailscale to build (default: pinned commit below)
#   LIBTAILSCALE_SRC   Reuse an existing libtailscale checkout instead of cloning
#   IOS_DEPLOYMENT_TARGET  Minimum iOS version of the framework (default: 17.0, matching Package.swift)
#   DEVELOPER_DIR      Xcode to use (default: /Applications/Xcode.app/Contents/Developer)

set -euo pipefail

LIBTAILSCALE_REPO="https://github.com/tailscale/libtailscale"
LIBTAILSCALE_REF="${LIBTAILSCALE_REF:-6e39932dde8ba75d13a79281cb0792d78e74e79f}"
IOS_DEPLOYMENT_TARGET="${IOS_DEPLOYMENT_TARGET:-17.0}"
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"

repository_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
output_directory="${repository_root}/Packages/CajexKit/Frameworks"

command -v go >/dev/null 2>&1 || { echo "error: Go toolchain not found in PATH" >&2; exit 1; }
command -v xcodebuild >/dev/null 2>&1 || { echo "error: xcodebuild not found (check DEVELOPER_DIR)" >&2; exit 1; }

if [[ -n "${LIBTAILSCALE_SRC:-}" ]]; then
    source_directory="${LIBTAILSCALE_SRC}"
else
    work_directory="$(mktemp -d "${TMPDIR:-/tmp}/cajex-libtailscale.XXXXXX")"
    trap 'rm -rf "${work_directory}"' EXIT
    source_directory="${work_directory}/libtailscale"
    git clone "${LIBTAILSCALE_REPO}" "${source_directory}"
    git -C "${source_directory}" checkout --quiet "${LIBTAILSCALE_REF}"
fi

# Upstream pins iOS 18.1; align it with this package's iOS 17 deployment target (idempotent).
sed -i '' "s/IPHONEOS_DEPLOYMENT_TARGET = [0-9.]*;/IPHONEOS_DEPLOYMENT_TARGET = ${IOS_DEPLOYMENT_TARGET};/" \
    "${source_directory}/swift/TailscaleKit.xcodeproj/project.pbxproj"

echo "::: Building libtailscale (Go) + TailscaleKit.xcframework (ios + ios-simulator) :::"
# The upstream Makefile uses the clangwrap-ios*.sh scripts (Go c-archive via Xcode clang)
# to build libtailscale_ios.a / libtailscale_ios_sim.a, then xcodebuild builds the framework.
built_framework="${source_directory}/swift/build/Build/Products/Release-iphonefat/TailscaleKit.xcframework"
# `xcodebuild -create-xcframework` refuses to overwrite an existing output, so clear stale results first.
rm -rf "${built_framework}"
make -C "${source_directory}/swift" ios-fat
[[ -d "${built_framework}" ]] || { echo "error: ${built_framework} was not produced" >&2; exit 1; }

mkdir -p "${output_directory}"
rm -rf "${output_directory}/TailscaleKit.xcframework"
cp -R "${built_framework}" "${output_directory}/TailscaleKit.xcframework"

echo "::: Installed ${output_directory}/TailscaleKit.xcframework :::"
echo "Package.swift links it automatically for iOS targets (CajexInfrastructure, #if canImport(TailscaleKit))."
