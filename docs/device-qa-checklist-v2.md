# VaultBreak companion v2 — device QA checklist

Use on **physical iPhone** and **Mac** where noted. Check when verified; leave unchecked if not run.

**Maestro precondition:** iOS Simulator signed in; Face ID enrolled if testing locked vault.

## iPhone

- [ ] **Face ID lock/unlock** — Sign in → vault locks → Unlock with Face ID → secrets load.
- [ ] **Reveal → copy → clear (~30s)** — Reveal secret → Copy → clipboard clears within ~30s (background/foreground).
- [ ] **Push → inbox detail → import** — Send handoff to this device → tap notification → inbox detail → import flow completes.
- [ ] **Universal Link / retrieve token → import-by-token** — Open link or paste token while signed in as recipient → import succeeds.
- [ ] **Wrong account** — Handoff for another user shows not_found or friendly error (no crash).

## Mac

- [ ] **Face ID / Touch ID lock/unlock** (or device password) — Console locks and unlocks; secrets gated when locked.
- [ ] **Reveal → copy → clear (~30s)** — Same clipboard policy as iPhone.
- [ ] **Push → inbox detail → import** — APNs registration active → receive handoff push → detail → import.
- [ ] **Import-by-token** — Signed-in recipient can import via token/URL flow.
- [ ] **Wrong account** — Friendly error for mismatched recipient.

## Automation

- [x] **Maestro `smoke-launch.yaml`** — PASS on signed-in simulator (see `maestro/README` or task report).
- [x] **Maestro `smoke-inbox.yaml`** — PASS when at least one handoff exists in inbox.

## Notes

| Date | Tester | Device(s) | Result summary |
|------|--------|-----------|----------------|
| 2026-12-04 | agent (Cursor) | iPhone 17 sim (iOS 27.0) | Maestro launch + inbox PASS with Debug `-VAULTBREAK_MAESTRO_UNLOCK` (host has no Simulator.app Face ID menu). Physical iPhone/Mac push/UL/lock + APNs still HITL. |