# Roadmap

All milestones pending. Versions are planned, not released. Scope frozen at v1.0; new features go to backlog unless a defect or necessary design correction. Each milestone includes relevant tests and documentation.

| Version | Milestone | Exit criteria |
|---|---|---|
| v0.0.1 | Infrastructure | Private repo, Swift package smoke test, XcodeGen, manual CI IPA build; first installation on actual iPhone; offline launch and local persistence across update/refresh |
| v0.1.0 | Foundation | Navigation, design system, settings, monetary types, SwiftData schema and migration/backup skeleton |
| v0.2.0 | Work | Employer CRUD/archive, terms history, shift CRUD, breaks, overnight and cross-employer conflicts, monthly calendar and totals |
| v0.3.0 | Payroll | Weekly/fortnightly/monthly/irregular, cutoff overrides, forecast, payslip comparison and signed adjustments; implement core reconciliation tests and a minimal account/ledger slice if real confirmation is enabled. Otherwise keep confirmation in draft until v0.4.0. |
| v0.4.0 | Money | Opening balances, cash/bank accounts, income including unassigned, expenses/transfers, recurring bills, atomic ledger confirmation for partial/final receipts and bills, payment states; complete all PAY-04/05/07 integration tests |
| v0.5.0 | Budget and funds | Monthly planning, lifestyle simulations, manual funds, reserved balances, daily per-account cash flow and safe-to-spend |
| v0.6.0 | FX and analytics | Currency reporting, cached rates, cross-currency transfers, historical reporting, category and employer analytics, consolidated home |
| v0.7.0 | System services | Local reminders for salary and bills (manual/direct debit), other notification types, Face ID, backup/restore, CSV |
| v0.9.0 | Quality | Integration/UI and actual device tests, migration and restore, accessibility, offline, design polish, privacy and financial correctness |
| v1.0.0 | Personal release | All in-scope acceptance criteria verified, tested IPA, backup/recovery guide, clean changelog, known limitations documented |

## Sprint 0 — first vertical slice

- [ ] Inspect existing workspace, docs, Git and Swift; prepare private repository. SideStore setup may run in parallel but is required before the physical-device gate.
- [ ] Commit docs baseline; agree bundle identifier and compatible stable toolchain.
- [ ] Create minimal app and portable core package + smoke test; simple branded screen with a persistent test counter (no real financial data).
- [ ] Add XcodeGen and CI workflow; run portable tests; produce unsigned IPA on macOS and download artifact.
- [ ] Install through SideStore, launch offline, change counter, refresh/update with same app identity; verify value persists; test a local notification.
- [ ] Record build/device outcomes, known constraints, and release tag only if verified. If signing fails, resolve before expanding features.

## Backlog after v1.0

Apple Wallet/Shortcuts, automatic Apple Pay capture, bank CSV import, OCR for rosters/payslips, full Irish tax engine, widgets, iCloud, Apple Watch/iPad. Prioritize after stable release. Do not silently add to v1.0.
