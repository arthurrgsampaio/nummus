#!/usr/bin/env bash
set -euo pipefail

version='2.49.0'
checksum='ae5598b33a19ad1e23e775d6648f97375c3529c970905f489358a21055b65e53'
tool_dir="${RUNNER_TEMP:?RUNNER_TEMP must be set}/nummus-xcodegen"
mkdir -p "$tool_dir"
cd "$tool_dir"

curl --fail --silent --show-error --location \
    "https://github.com/yonaskolb/XcodeGen/releases/download/$version/xcodegen.zip" \
    --output xcodegen.zip
printf '%s  %s\n' "$checksum" xcodegen.zip | shasum -a 256 -c -
unzip -oq xcodegen.zip
test -x "$tool_dir/xcodegen/bin/xcodegen"
printf '%s\n' "$tool_dir/xcodegen/bin" >> "${GITHUB_PATH:?GITHUB_PATH must be set}"
