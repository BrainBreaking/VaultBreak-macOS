# Task 8 Report — Lock polish + Mac APNs

## Done
- **Mac APNs:** `VaultBreak/Push/MacPushRegistrationModel.swift` — UN permission, `registerForRemoteNotifications()`, Kit `registerApnsDevice(token:platform: "macos")`; token stored on `AppSessionModel.lastApnsToken`.
- **Lifecycle:** `VaultBreakApp` + `VaultBreakAppDelegate` forward device token/errors; `MenuBarContentView` calls `requestAndRegister()` when signed in.
- **Sign-out:** `AppSessionModel.clearSession()` unregisters APNs with `platform: "macos"` before keychain clear.
- **Entitlements:** `aps-environment` (development) on `VaultBreak.entitlements` and `VaultBreakMAS.entitlements`.
- **iOS:** Explicit `platform: "ios"` on APNs unregister (polish).
- **Lock:** `testLockDoesNotClearKeychainSession` in `VaultLockStateTests` (lock does not call keychain delete).

## Tests
- `xcodebuild -scheme VaultBreak -destination 'platform=macOS' test` — **148 tests, 0 failures**.

## Not verified
- Physical Mac push delivery (requires signed build + backend + user permission on device).
- iOS Face ID copy unchanged (no issues found).

## Commit
- **None** (per task instruction).