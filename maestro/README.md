# Maestro smoke (iOS)

**App:** `com.brainbreaking.vaultbreak.ios`

## Preconditions

1. Build and install `VaultBreak-iOS` on a booted simulator.
2. **Signed in** (not on Sign In screen).
3. If vault is locked: Simulator → **Features → Face ID → Enrolled**. After the flow taps **Unlock**, use **Features → Face ID → Matching Face** before the 15s wait expires.

## Run

```bash
cd /path/to/VaultBreak-macOS
~/.maestro/bin/maestro test maestro/smoke-launch.yaml
~/.maestro/bin/maestro test maestro/smoke-inbox.yaml   # needs ≥1 handoff
```

Optional helper (manual, not in flow): `maestro/scripts/sim-faceid-enroll-and-match.sh`

## Accessibility IDs

| ID | Usage |
|----|--------|
| `secrets.list` | Unlocked secrets list |
| `secrets.locked` / `secrets.unlock` | Locked gate |
| `tab.secrets` / `tab.inbox` | Tab bar |
| `inbox.list` | Inbox list (assert after switching tabs) |
| `inbox.detail` | Detail after row tap (`smoke-inbox` only) |