# Maestro smoke (iOS)

**App:** `com.brainbreaking.vaultbreak.ios`

## Preconditions

1. Build and install `VaultBreak-iOS` on a booted simulator.
2. **Signed in** (not on Sign In screen).
3. Unlock for automation (pick one):
   - **Preferred for CI/headless:** launch with `SIMCTL_CHILD_VAULTBREAK_MAESTRO_UNLOCK=1` (Debug only — skips LocalAuthentication UI).
   - **Interactive:** Simulator → **Features → Face ID → Enrolled**, then after Unlock tap **Matching Face**.

## Run

```bash
cd /path/to/VaultBreak-macOS
# Reinstall/launch with Maestro unlock (Debug):
UDID="$(xcrun simctl list devices booted | awk -F '[()]' '/iPhone/{print $2; exit}')"
APP=/tmp/VaultBreakDerived/Build/Products/Debug-iphonesimulator/VaultBreakiOS.app
SIMCTL_CHILD_VAULTBREAK_MAESTRO_UNLOCK=1 xcrun simctl launch --terminate-running-process "$UDID" com.brainbreaking.vaultbreak.ios
~/.maestro/bin/maestro test maestro/smoke-launch.yaml
~/.maestro/bin/maestro test maestro/smoke-inbox.yaml   # needs ≥1 handoff
```

Optional helper (manual Face ID menu): `maestro/scripts/sim-faceid-enroll-and-match.sh`

## Accessibility IDs

| ID | Usage |
|----|--------|
| `secrets.list` | Unlocked secrets list |
| `secrets.locked` / `secrets.unlock` | Locked gate |
| `tab.secrets` / `tab.inbox` | Tab bar |
| `inbox.list` | Inbox list (assert after switching tabs) |
| `inbox.detail` | Detail after row tap (`smoke-inbox` only) |