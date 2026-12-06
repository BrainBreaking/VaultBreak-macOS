# VaultBreak (macOS + iOS)

Menu bar companion (macOS) and free iPhone companion for [VaultBreak](https://github.com/BrainBreaking/VaultBreak). Shared session/API code lives in `Packages/VaultBreakKit`. Handles OAuth / device-auth callbacks via the `vaultbreak://` URL scheme and keychain-backed session state (CLI shared on Mac).

## Requirements

- macOS 13+ for the menu bar app; iOS 17+ for the iPhone target
- Xcode 15+ (Swift 5.9+)
- [XcodeGen](https://github.com/yonaskolb/XcodeGen) to regenerate the project from `project.yml`
- `vaultbreak` CLI installed and signed in on Mac (`vaultbreak login`)

## Open and build (macOS)

```bash
cd /path/to/VaultBreak-macOS
xcodegen generate   # if VaultBreak.xcodeproj is missing or project.yml changed
open VaultBreak.xcodeproj
```

In Xcode: select the **VaultBreak** scheme, **My Mac**, then **Product → Run** (⌘R).

Or from the command line:

```bash
make build
# or:
xcodebuild -scheme VaultBreak -destination 'platform=macOS,arch=arm64' build
```

## iOS companion + TestFlight

The **VaultBreakiOS** scheme builds the free iPhone app (`com.brainbreaking.vaultbreak.ios`, display name VaultBreak). It uses the same VaultBreakKit package as Mac: device auth with `client: ios`, secrets, handoffs (app/link delivery badge + ShareLink), inbox import, Face ID lock, 30s clipboard clear, and APNs registration.

```bash
make generate
make build-ios          # generic iOS Simulator SDK build
make test-ios           # needs a concrete simulator (default: iPhone 17 UUID in Makefile)
```

In Xcode: scheme **VaultBreakiOS**, pick a simulator or a physical device, then Run.

### TestFlight checklist

1. Apple Developer: App ID `com.brainbreaking.vaultbreak.ios` with Push Notifications; enable App Groups / Keychain only if you later share with Mac (v1 uses iOS-only keychain group).
2. Create an App Store Connect iOS app record (SKU e.g. `vaultbreak-ios`) and attach the bundle ID.
3. The distribution team is pinned in `project.yml`. **Debug** uses `VaultBreakiOS.entitlements` (`aps-environment=development`); **Release** / Archive uses `VaultBreakiOSRelease.entitlements` (`production`).
4. Create signed archives for macOS 1.0 (4) and iOS 1.0 (1):

   ```bash
   make archive-testflight
   ```

   The archives are written below `build/`. Open each archive in Xcode Organizer, then choose **Distribute App → App Store Connect → Upload**. Archive creation does not upload anything.
5. In App Store Connect → TestFlight, add internal testers; wait for processing; install via TestFlight.
6. Smoke: sign in (device code), create secret, create handoff to a member email (expect “Delivered in app”), open Inbox / Import on the recipient device, enable notifications, lock/unlock with Face ID.

Push delivers when Vercel has `APNS_KEY_P8` / `APNS_KEY_ID` / `APNS_TEAM_ID` (and usually `APNS_PRODUCTION=true` for TestFlight). See VaultBreak `docs/deploy.md`.

Universal Links (`applinks:vault.brainbreaking.com` for `/h/*`) open the app Inbox when signed in. AASA is served from the VaultBreak Next app at `/.well-known/apple-app-site-association` after that deploy. App Privacy nutrition-label guidance: `docs/ios-app-store-privacy.md`.

## App Store preflight

Run the repeatable submission suite before uploading a Mac App Store build:

```bash
make preflight
```

The preflight runs the macOS tests, creates an unsigned `ReleaseMAS` archive,
validates the sandbox and App Store build settings, and smoke-tests production
authentication and account-protection endpoints. It requires Sign in with Apple
to be advertised by production. During setup only, use
`REQUIRE_APPLE_SIGN_IN=0 make preflight` to report Apple as a warning instead.

The **App Store Preflight** GitHub Actions workflow provides the same suite as a
manual workflow dispatch. macOS logout/login, biometric prompts, third-party
credential entry, and permanent deletion of a disposable account remain manual
security gates.

## Distribution

**Mac App Store (1.0):** [VaultBreak on the Mac App Store](https://apps.apple.com/app/id6823775554?mt=12) — Apple ID `6823775554`, SKU `vaultbreak-mac`.

Developer ID / notarized builds (for CLI Keychain sharing outside the sandbox) can still be published on [GitHub Releases](https://github.com/BrainBreaking/VaultBreak-macOS/releases/latest). Build from source or follow [docs/signing-and-notarization.md](docs/signing-and-notarization.md) for that path.

The `vaultbreak` CLI opens this app when installed; if missing, it prints the App Store URL above.

## Run behavior

Menu bar companion (`LSUIElement`): Keychain-backed session (shared with CLI), popover secrets, mini-console, vault lock, handoffs attention, login item, and `vaultbreak://` deep links.

Before using the app with the CLI, authenticate:

```bash
vaultbreak login
```

## Project layout

| Path | Purpose |
|------|---------|
| `project.yml` | XcodeGen spec (bundle `com.brainbreaking.vaultbreak`, URL scheme `vaultbreak`) |
| `VaultBreak/` | SwiftUI app sources |
| `VaultBreak.xcodeproj` | Generated — do not hand-edit; regenerate with `xcodegen generate` |

## License

Same as the VaultBreak monorepo / org policy — see BrainBreaking repositories.
