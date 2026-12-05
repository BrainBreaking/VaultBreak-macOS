# Task 10 report — Phase 3 Maestro + device QA

**Brief:** `VaultBreak/.superpowers/sdd/task-10-brief.md`  
**Date:** 2026-12-04 | **Commits:** none

## Deliverables

| Artifact | Path |
|----------|------|
| Launch smoke | `maestro/smoke-launch.yaml` |
| Inbox smoke | `maestro/smoke-inbox.yaml` |
| Sim helper (manual) | `maestro/scripts/sim-faceid-enroll-and-match.sh` |
| Maestro docs | `maestro/README.md` |
| Device checklist | `docs/device-qa-checklist-v2.md` |

## Accessibility identifiers

`secrets.list`, `secrets.locked`, `secrets.unlock`, `tab.secrets`, `tab.inbox`, `inbox.list`, `inbox.detail`, `inbox.detail.import` — SwiftUI in `RootView`, `SecretsListView`, `InboxListView`, `InboxDetailView`.

## Maestro run (honest)

| Item | Value |
|------|--------|
| Maestro | 2.6.1 (`~/.maestro/bin/maestro`) |
| Simulator | iPhone 17, UDID `524C4584-C75A-447D-9DF5-DB0915B1531A` |
| Latest | **FAIL** `2026-12-04_002209` → `secrets.list` not visible within 15s after `secrets.unlock` |
| Note | Inline `runScript` bash failed (GraalJS); removed from flow |
| `smoke-inbox.yaml` | Not executed (depends on launch + handoff data) |

**Precondition:** Manual Simulator → Face ID → Matching Face when LA prompt appears.

## Physical QA (Step 5)

Not run on physical iPhone + Mac — checklist boxes left unchecked; see `docs/device-qa-checklist-v2.md`.