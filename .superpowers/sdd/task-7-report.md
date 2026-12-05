# Task 7 Report — Secrets search / reveal / copy parity

**Status:** Complete (no commit per instruction)

## Summary

Extended the Mac mini-console secrets surface to match tray popover and iOS: case-insensitive name search, reveal→copy via API, timed clipboard clear through Kit `ClipboardClearService`, and generic copy errors that do not echo secret plaintext.

## Files changed

| Path | Change |
|------|--------|
| `VaultBreak/Console/ConsoleSecretsViewModel.swift` | `searchText`, `filteredSecrets`, `copySecret`, `copyError`, injectable clipboard |
| `VaultBreak/Console/SecretsListView.swift` | Search field, filtered table, Copy/Copied row actions, error caption |
| `VaultBreakTests/ConsoleSecretsViewModelTests.swift` | New — filter + copy error tests |
| `VaultBreakTests/PopoverSecretsViewModelTests.swift` | Added empty-search + copy-failure plaintext guard |
| `VaultBreak.xcodeproj/project.pbxproj` | Regenerated via `xcodegen generate` (includes new test file) |

## Parity audit

| Surface | Search | Copy + timed clear | Error sanitization |
|---------|--------|--------------------|--------------------|
| iOS `SecretsViewModel` | Already present | Already present | Already present |
| Mac `PopoverSecretsViewModel` | Already present | Already present | Already present |
| Mac `ConsoleSecretsViewModel` | **Added** | **Added** | **Added** |

No iOS code changes required for this task.

## Tests

```text
xcodebuild test -scheme VaultBreak -destination 'platform=macOS' -only-testing:VaultBreakTests
→ TEST SUCCEEDED — 147 tests, 0 failures
```

Relevant cases: `ConsoleSecretsViewModelTests` (filter empty/whitespace/case-insensitive; copy failure → `Copy failed` without leaked value; not signed in). `PopoverSecretsViewModelTests` (empty search; copy failure without plaintext).

## Manual verification (not automated)

- **~30s clipboard clear:** Kit default is 30 seconds. CI does not wait on clipboard; verify once on Mac (copy a secret, paste immediately, wait ~30s, paste again — should be empty or stale per OS).
- **Console lock:** Popover clears loaded secrets on lock; console list does not yet mirror `clearLoadedSecrets` — out of Task 7 scope unless design mandates it.

## Concerns

- `project.pbxproj` drift: run `xcodegen generate` after adding tests under `VaultBreakTests/`.
- Clipboard timing is environment-dependent; document in QA, do not assert in XCTest.