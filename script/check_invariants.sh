#!/usr/bin/env bash
# Checks that a build or a test cannot make: promises the project has made about itself.
set -euo pipefail

cd "$(dirname "$0")/.."
failures=0

fail() {
  echo "error: $1" >&2
  failures=$((failures + 1))
}

# THIRD_PARTY_NOTICES.md and the README say there are no third-party dependencies.
if grep -q '\.package(' Package.swift; then
  fail "Package.swift declares an external dependency."
fi

# Accessibility, event taps, and window capture do not work in the sandbox.
if grep -rqs --include='*.entitlements' 'com.apple.security.app-sandbox' Sources script; then
  fail "An entitlements file mentions the App Sandbox."
fi

# NSExpression raises an Objective-C exception Swift cannot catch on input like "1++2".
if grep -rq 'NSExpression(format:' Sources; then
  fail "NSExpression(format:) crashes on malformed input; use LauncherSearchEngine's parser."
fi

# The switch that turns everything off has one name: "Pause macMender".
if grep -rq '"Safe Mode"' Sources/macMender/Views; then
  fail "\"Safe Mode\" is shown to people somewhere; it is called Pause macMender."
fi

# actool ignores strokes when it flattens the icon for macOS 15 and earlier, and fills the path.
if grep -rq 'stroke' Design/AppIcon.icon/Assets; then
  fail "The app icon uses an SVG stroke; convert it to an outline."
fi

if (( failures > 0 )); then
  exit 1
fi
echo "All project checks passed."
