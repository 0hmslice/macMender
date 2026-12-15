#!/usr/bin/env bash
# Executable repository invariant linter for macMender.
# Replaces prose guidelines with mechanically enforced checks in CI and local builds.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

FAILURES=0

fail() {
  echo "INVARIANT VIOLATION: $1" >&2
  FAILURES=$((FAILURES + 1))
}

# 1. Zero third-party SwiftPM dependencies (enforces THIRD_PARTY_NOTICES.md + README.md).
if grep -qE '\.package\(' Package.swift; then
  fail "Package.swift declares external package dependencies; macMender must remain zero-dependency."
fi

# 2. No App Sandbox entitlement (AXUIElement / CGEvent requires unsandboxed direct distribution).
if grep -rn --include='*.entitlements' -A1 'com.apple.security.app-sandbox' Sources script 2>/dev/null | grep -q '<true/>'; then
  fail "App Sandbox entitlement enabled; AXUIElement window snapping and global hotkeys require unsandboxed distribution."
fi

# 3. No Obj-C NSExpression(format:) in Sources (crashes Swift with uncatchable NSInvalidArgumentException on malformed input).
if grep -rn 'NSExpression(format:' Sources/macMender >/dev/null 2>&1; then
  fail "NSExpression(format:) found in Sources/macMender; use the crash-proof MathParser instead."
fi

# 4. No hover -> select() feedback loop inside floating panel views (causes automatic scrolling on pointer rest).
for view in Sources/macMender/Views/LauncherPanelView.swift Sources/macMender/Views/ClipboardHistoryView.swift; do
  if [ -f "$view" ]; then
    if awk '/\.onHover/{flag=1} flag && /service\.select\(/{found=1} /}/{if(flag) flag=0} END{exit !found}' "$view"; then
      fail "$view mutates service.select() inside .onHover, causing hover-scroll feedback loops."
    fi
  fi
done

# 5. No unguarded NSApp.windows.first?.makeKeyAndOrderFront in AppDelegate (floating NSPanels must not steal launch focus).
if grep -rn 'NSApp\.windows\.first?\.makeKeyAndOrderFront' Sources/macMender/App/macMenderApp.swift >/dev/null 2>&1; then
  fail "AppDelegate calls NSApp.windows.first?.makeKeyAndOrderFront without filtering out NSPanel."
fi

# 6. No "Safe Mode" user-facing label regression (enforces UPGRADE.md wording rule: use 'Pause macMender').
if grep -rn '"Safe Mode"' Sources/macMender/Views >/dev/null 2>&1; then
  fail "User-facing 'Safe Mode' string found in Views; use 'Pause macMender'."
fi

# 7. No green live-dot indicator in LauncherPanelView.
if grep -rn 'Color\.green' Sources/macMender/Views/LauncherPanelView.swift >/dev/null 2>&1; then
  fail "Green dot indicator found in LauncherPanelView.swift."
fi

if [ "$FAILURES" -gt 0 ]; then
  echo "Failed with $FAILURES invariant violation(s)." >&2
  exit 1
fi

echo "ALL_REPO_INVARIANTS_PASSED (7/7 checks)"
