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

- [x] Audit the local workspace, documentation, references and Swift installation. Confirm the GitHub repository is private and Actions is enabled.
- [x] Commit the documentation baseline locally. Select `com.arthurrodrigues.nummus`, iOS 17 and a stable CI toolchain for the first build.
- [x] Implement the branded SwiftUI screen, synthetic SwiftData counter, local notification probe, portable core package and tests.
- [x] Add XcodeGen, CI and a manual unsigned IPA workflow.
- [x] Pass the portable and simulator tests in CI. Produce and download the first unsigned IPA.
- [x] Install build 1 and increment the counter on a physical iPhone.
- [x] Verify an in-place update over USB with the counter preserved and the Home Screen icon replaced.
- [x] Verify launch in airplane mode and delivery of a local test notification on iPhone.
- [ ] Verify signing renewal over USB with the counter preserved.
- [ ] Verify Dynamic Type, VoiceOver and the light and dark appearances on iPhone.
- [ ] Record build/device outcomes, known constraints, and release tag only if verified. If signing fails, resolve before expanding features.

Local checks have passed for Swift formatting and workflow syntax. The Windows run of SwiftPM 6.4.3 stopped during manifest compilation because the compiler could not find `stdlib.h`. Check the MSVC and Windows SDK prerequisites before retrying local tests.

On 2026-12-10, the [Sprint 0 PR](https://github.com/arthurrgsampaio/nummus/pull/1) merged into `main`. Its [CI run](https://github.com/arthurrgsampaio/nummus/actions/runs/48601529094) passed two Linux core tests and one SwiftData persistence test on the iPhone 17 simulator (iOS 26.5, Xcode 26.6, Apple Swift 6.3.3, XcodeGen 2.49.0). The merged commit `da0f2ae` had the same file tree as the tested revision. The [IPA workflow](https://github.com/arthurrgsampaio/nummus/actions/runs/48602807128) produced `Nummus.ipa` version `0.0.1`, build `1`. The downloaded archive passed integrity checks and contained an iPhoneOS arm64 app with `com.arthurrodrigues.nummus` and minimum iOS 17.0.

On 2026-12-11, the owner reported that build 1 installed and the counter worked on an iPhone 17 running iOS 27 using iLoader directly over USB from Windows. The phone uses 5G without access to a Wi-Fi network. The owner reported the missing Home Screen icon. [PR #2](https://github.com/arthurrgsampaio/nummus/pull/2) added the icon and the [IPA workflow](https://github.com/arthurrgsampaio/nummus/actions/runs/48866732700) produced build 2 with the same source bundle identifier. The owner confirmed that installing build 2 over build 1 preserved the counter and displayed the new icon. The owner also confirmed launch in airplane mode and delivery of the local test notification. Signing renewal and the accessibility review are pending.

## Foundation ? first slice

Use a native tab bar for Home, Work, Money, Budget and Funds. Start with Home in its empty state and place Settings access there. Keep empty states truthful, using functional actions as each feature becomes available. Check navigation and both system themes before extending the SwiftData schema or implementing financial rules.

## Backlog after v1.0

Apple Wallet/Shortcuts, automatic Apple Pay capture, bank CSV import, OCR for rosters/payslips, full Irish tax engine, widgets, iCloud, Apple Watch/iPad. Prioritize after stable release. Do not silently add to v1.0.
