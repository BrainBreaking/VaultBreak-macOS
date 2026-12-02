# VaultBreak (macOS)

Menu bar companion for [VaultBreak](https://github.com/BrainBreaking/VaultBreak). Handles OAuth callbacks via the `vaultbreak://` URL scheme and (in later tasks) keychain-backed session state shared with the `vaultbreak` CLI.

## Requirements

- macOS 13 or later
- Xcode 15+ (Swift 5.9)
- [XcodeGen](https://github.com/yonaskolb/XcodeGen) to regenerate the project from `project.yml`
- `vaultbreak` CLI installed and signed in (`vaultbreak login`)

## Open and build

```bash
cd /path/to/VaultBreak-macOS
xcodegen generate   # if VaultBreak.xcodeproj is missing or project.yml changed
open VaultBreak.xcodeproj
```

In Xcode: select the **VaultBreak** scheme, **My Mac**, then **Product → Run** (⌘R).

Or from the command line:

```bash
xcodebuild -scheme VaultBreak -destination 'platform=macOS' build
```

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
