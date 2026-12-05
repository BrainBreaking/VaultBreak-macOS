#!/usr/bin/env bash
# Launch VaultBreak iOS Simulator against a local Next.js API (Debug only).
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
DERIVED="${VAULTBREAK_DERIVED:-/tmp/VaultBreakDerived}"
BUNDLE_ID="com.brainbreaking.vaultbreak.ios"
API_BASE="${VAULTBREAK_API_BASE_URL:-http://127.0.0.1:3000}"
UDID="${SIM_UDID:-}"

if [[ -z "$UDID" ]]; then
  UDID="$(xcrun simctl list devices booted | awk -F '[()]' '/iPhone/{print $2; exit}')"
fi
if [[ -z "$UDID" ]]; then
  echo "No booted iPhone simulator. Boot one first (Xcode → Open Developer Tool → Simulator)." >&2
  exit 1
fi

APP="$DERIVED/Build/Products/Debug-iphonesimulator/VaultBreakiOS.app"
if [[ ! -d "$APP" ]]; then
  echo "Building VaultBreakiOS (Debug)…"
  xcodebuild \
    -project "$ROOT/VaultBreak.xcodeproj" \
    -scheme VaultBreakiOS \
    -configuration Debug \
    -destination "platform=iOS Simulator,id=$UDID" \
    -derivedDataPath "$DERIVED" \
    build
fi

echo "API: $API_BASE"
echo "Sim: $UDID"
xcrun simctl terminate "$UDID" "$BUNDLE_ID" 2>/dev/null || true
xcrun simctl install "$UDID" "$APP"
# simctl only forwards env vars prefixed with SIMCTL_CHILD_
SIMCTL_CHILD_VAULTBREAK_API_BASE_URL="$API_BASE" \
SIMCTL_CHILD_VAULTBREAK_MAESTRO_UNLOCK="${VAULTBREAK_MAESTRO_UNLOCK:-}" \
  xcrun simctl launch --terminate-running-process "$UDID" "$BUNDLE_ID" >/dev/null

echo "Launched. In the app: Account → Sign out (if needed) → Sign in."
echo "Approve in the in-app browser (Dev bypass on local /login)."
echo "Re-run this script after every Simulator reboot so the API override sticks."
