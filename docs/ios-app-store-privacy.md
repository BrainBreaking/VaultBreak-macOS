# iOS App Privacy (nutrition labels) — VaultBreakiOS

Align with the Mac App Store App Privacy publication for VaultBreak (`docs/asc-setup-steps.md` Step 6). ASC nutrition labels are **web-only** (cannot be set via API).

## Data types to declare (recommended)

| Type | Collected | Linked to identity | Tracking | Purpose |
|------|-----------|--------------------|----------|---------|
| **Name** (account) | Yes (from sign-in profile if present) | Yes | No | App Functionality |
| **Email Address** | Yes | Yes | No | App Functionality |
| **User ID** | Yes (account / session identifiers) | Yes | No | App Functionality |
| **Device ID** | Yes (APNs device token) | Yes | No | App Functionality (push delivery) |
| **Other User Content** | Yes (secret metadata / handoff titles — not plaintext in analytics) | Yes | No | App Functionality |
| **Product Interaction** | Optional / none beyond server audit | — | No | — |
| **Diagnostics** | None shipped in v1 (no third-party crash SDK) | — | No | — |

**Tracking:** No. Do not enable App Tracking Transparency; no advertising SDKs.

## On-device capabilities (Info.plist / entitlements)

- **Face ID / device passcode** — `NSFaceIDUsageDescription` for vault unlock (UI lock ≠ sign-out).
- **Keychain** — session tokens in app keychain access group.
- **Push Notifications** — APNs; payloads are metadata only (no secret plaintext).

## Privacy Policy URL

Same as Mac: `https://vault.brainbreaking.com/legal/privacy`

## How to publish (ASC web)

1. App Store Connect → **iOS** app (`com.brainbreaking.vaultbreak.ios`) — create the record if needed.
2. Upload at least one build (TestFlight is enough).
3. **App Privacy** → start questionnaire → enter the table above (Tracking = **No**).
4. Privacy Policy URL: `https://vault.brainbreaking.com/legal/privacy`
5. Click **Publish** (draft answers do not clear `APP_DATA_USAGES_REQUIRED`).

Mac reference (already published): `docs/asc-setup-steps.md` Step 6 / app `6823775554`. Keep iOS aligned with Mac unless iOS later adds analytics.

## Reviewer notes

Publish App Privacy in App Store Connect for the iOS app record after the first binary upload. Keep declarations consistent with Mac unless iOS later adds analytics.
