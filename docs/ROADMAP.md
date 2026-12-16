# Roadmap

Sprint 0 is verified on iPhone. Foundation is in progress. Later release milestones are planned. Scope frozen at v1.0; new features go to backlog unless a defect or necessary design correction. Each milestone includes relevant tests and documentation.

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
- [x] Verify signing renewal over USB with the counter preserved.
- [x] Verify Dynamic Type, VoiceOver and the light and dark appearances on iPhone.
- [x] Record build and device outcomes and tag the verified build 2 source revision locally as `v0.0.1`.

Local checks have passed for Swift formatting and workflow syntax. The Windows run of SwiftPM 6.4.3 stopped during manifest compilation because the compiler could not find `stdlib.h`. Check the MSVC and Windows SDK prerequisites before retrying local tests.

On 2026-12-10, the [Sprint 0 PR](https://github.com/arthurrgsampaio/nummus/pull/1) merged into `main`. Its [CI run](https://github.com/arthurrgsampaio/nummus/actions/runs/48601529094) passed two Linux core tests and one SwiftData persistence test on the iPhone 17 simulator (iOS 26.5, Xcode 26.6, Apple Swift 6.3.3, XcodeGen 2.49.0). The merged commit `da0f2ae` had the same file tree as the tested revision. The [IPA workflow](https://github.com/arthurrgsampaio/nummus/actions/runs/48602807128) produced `Nummus.ipa` version `0.0.1`, build `1`. The downloaded archive passed integrity checks and contained an iPhoneOS arm64 app with `com.arthurrodrigues.nummus` and minimum iOS 17.0.

On 2026-12-11, the owner reported that build 1 installed and the counter worked on an iPhone 17 running iOS 27 using iLoader directly over USB from Windows. The phone uses 5G without access to a Wi-Fi network. The owner reported the missing Home Screen icon. [PR #2](https://github.com/arthurrgsampaio/nummus/pull/2) added the icon and the [IPA workflow](https://github.com/arthurrgsampaio/nummus/actions/runs/48866732700) produced build 2 with the same source bundle identifier. The owner confirmed that installing build 2 over build 1 preserved the counter and displayed the new icon. The owner also confirmed launch in airplane mode and delivery of the local test notification. The owner subsequently confirmed signing renewal over USB and the device accessibility checks. Local tag `v0.0.1` identifies build 2 source commit `103481c`.

## Foundation — first slice

- [x] Implement the five native tabs, the empty Home screen and Settings access.
- [x] Add a local appearance preference with System, Light and Dark options. Keep the existing SwiftData counter available in Settings > Diagnostics for upgrade checks.
- [x] Run the appearance and SwiftData integration tests on macOS CI.
- [x] Install build 3 for the five-tab and appearance smoke check on iPhone.
- [ ] Complete the Foundation Dynamic Type and VoiceOver review on iPhone.
- [x] Add portable, exact monetary types and load the diagnostics store only when needed.
- [x] Add an optional reporting currency preference and version the current SwiftData schema.
- [x] Run the monetary, preference, previous-store and employer persistence tests for the registration PR. Verify launch, reporting currency, the diagnostic counter and employer creation in one iPhone build.
- [x] Add a versioned backup envelope, local export, preview and recoverable restore, and optional device authentication.
- [ ] Validate backup and recovery through Files, app lock and app switcher privacy on iPhone. Password-protected backups still require a vetted KDF choice.

### Employer registration preview (EMP-01)

- [x] Add the Work employer list and registration form. Save the employer and the initial effective-dated terms together.
- [x] Add a lightweight migration for employers and terms, retaining the existing counter.
- [x] The owner confirmed that an employer created in [build 4](https://github.com/arthurrgsampaio/nummus/actions/runs/48881569953) remained after closing and reopening the app.
- [x] Implement EUR defaults, individual color swatches, profile editing, dated pay history, and archive and restore.
- [x] The owner confirmed the currency, colors and editing worked in build 5. Tapping Archive employer appeared to do nothing.
- [ ] Verify archive and restore on iPhone after adding confirmation and navigation back to the updated employer list.

### Work calendar and shift entry (SHIFT-01–04)

- [x] Browse a monthly calendar across employers and filter by employer.
- [x] Save, edit, duplicate or cancel individual shifts, including explicit overnight ends and manual unpaid breaks.
- [x] Show paid time and an estimated gross amount based on saved pay terms. Check overlaps across employers and dates. Require confirmation for an overlap and reject exact duplicates.
- [ ] Verify the shift and employer lifecycle on iPhone, including updating in place from build 5.
- [x] Add full start and end dates, employer-specific paid and unpaid break rules, shift overrides, and a weekly view of scheduled and completed paid time.
- [ ] Verify multi-day dates, automatic breaks and their overrides on iPhone.
- [x] Split weekly hours at week boundaries, add the owner's default unpaid breaks, and copy a week's shifts to the following week as a single save.
- [x] Show duration and deducted unpaid breaks alongside weekly paid time. Add week navigation and per-employer editing of the default break thresholds.
- [ ] Verify week boundaries, default breaks and week copy on iPhone.
- [x] Add confirmed shift deletion and per-shift net estimates from optional effective-dated employer deduction percentages.
- [ ] Verify shift deletion and estimated net on iPhone.
- [x] Record actual hours with the original schedule retained. Review monthly and yearly history using the same prorated paid-time allocation as the weekly view.
- [ ] Review the calendar time zone and overnight allocations on iPhone.

### Payroll receipts (EMP-01, PAY-04, PAY-07)

- [x] Correct dated pay terms, retain previous values, and delete unused terms. Allow an explicit refresh of scheduled shift estimates.
- [x] Record payslip drafts with optional period, gross, actual itemized deductions and expected net.
- [x] Confirm a new Money receipt or match existing income, with duplicate detection and an auditable reversal.
- [ ] Verify payslip entry, linked income and corrections on iPhone using [build 13](https://github.com/arthurrgsampaio/nummus/actions/runs/48911089321), packaged from merged PR #15.
- [x] Generate date suggestions from employer payroll rules, review shift allocations, snapshot the estimate, and reconcile confirmed payslips as partial or final payments.
- [x] Record signed adjustment categories with explicit net effect.
- [x] Record actual paid time, compare gross and paid time at final reconciliation, and include explicitly entered shift premiums in saved forecasts.
- [ ] Verify configured payroll schedules, cutoff selection and reconciliation on iPhone.

[PR #3](https://github.com/arthurrgsampaio/nummus/pull/3) passed both CI jobs. The [build 3 workflow](https://github.com/arthurrgsampaio/nummus/actions/runs/48875991331) packaged the merged source revision `7e354b4` with the same bundle identifier as build 2. The owner confirmed build 3 worked on iPhone and noticed a brief delay when opening the app. Launch time and the first-launch versus repeat-launch behavior were not measured.

### Money ledger foundation (MONEY-01–04)

- [x] Add bank, cash and other accounts with opening balances, currencies and appearance.
- [x] Record actual income with optional employer/source/category, expenses, balance adjustments and same- or cross-currency transfers with separately charged fees.
- [x] Derive account and per-currency balances. Add transaction filters and preserve original entries on correction or reversal.
- [x] Open a dedicated account history and derive account icons from the selected type.
- [ ] Verify Money on iPhone, including updating in place from the prior Work build.
- [x] Add one-time and recurring bills, occurrence changes and skips, linked bill payments and reversals, monthly totals and a per-account bill forecast.
- [ ] Verify bill and Money reconciliation together on iPhone.
- [x] Add full-date transaction filters and account deletion, archiving and restoration with dependency guards.
- [x] Add monthly spending and savings targets with prior-month defaults, per-expense classifications, and net manual fund contributions (BUD-01).
- [ ] Verify account lifecycle and monthly plan reconciliation on iPhone.
- [x] Add per-bill reminder preferences, local delivery, snooze, and an occurrence route (BILL-02).
- [x] Add recurring bill revisions for name, amount, payment method and category without changing the recurrence anchor (BILL-01).
- [x] Add a daily bill-only cash-flow view with per-account shortfall dates (BUD-02/03).
- [ ] Validate alert delivery, opening a bill from a notification, and snoozing on iPhone.
- [x] Add bill installments and restore the outstanding amount on reversal (BILL-03).
- [x] Add dated and undated expected income, receipt matching and optional dated income in cash flow (PAY-06, MONEY-04).
- [x] Add remaining transaction filters, recent category reuse, and monthly and yearly Money reports with local CSV export (MONEY-04, REPORT-02).
- [x] Add recurrence cadence changes and opt-in variable spending scenarios (BILL-01, BUD-03).
- [x] Add reporting-currency conversion with manual overrides, optional Frankfurter refresh and offline fallback (FX-01/02).
- [x] Include saved payroll estimates in cash flow when a matching destination account is selected and expected receipts are enabled.
- [x] Add opt-in reminders for shifts, payroll cutoff, expected payroll and manual expected income.
- [x] Add opt-in reminders for unconfirmed receipts, projected shortfalls, monthly savings targets and backups.
- [ ] Validate non-bill reminder timing, cancellation, snooze and navigation on iPhone.
- [x] Add category lifecycle management without rewriting historical transactions.

### Funds and Home overview (FUND-01/02, REPORT-01)

- [x] Add account-backed funds with goals, deadlines and manual contributions and withdrawals.
- [x] Show actual, reserved and unreserved balances in Home and Money, with reserves reflected in the Budget bill forecast.
- [x] Show upcoming shifts and unpaid bills through month-end in Home.
- [ ] Verify reservations and the Home overview on iPhone using [build 14](https://github.com/arthurrgsampaio/nummus/actions/runs/49020337716), packaged from merged PR #16.
- [x] Show outstanding expected payroll on Home separately from actual balances.
- [x] Move savings into a separate tracked account with a linked transfer and reservation, including foreign amounts and a fee.
- [x] Show an account-level safe-to-spend estimate in the selected budget scenario without including expected receipts.
- [x] Consolidate daily projections by currency while showing every account shortfall. Variable spending is assigned to one explicitly selected account.
- [x] Prioritize available balances in Home and Money, group transaction filters, and keep month navigation and safe-to-spend estimates in Budget.
- [x] Replace the coin icon with the dark Nummus N monogram.
- [ ] Verify the simplified layout and icon on iPhone in both languages and appearances.
- [ ] Validate cash-flow assumptions and the overview on iPhone.

## Integrated validation batch

- [x] Add DST occurrence selection, safe week copying across clock changes, and optional short travel-gap warnings (SHIFT-04).
- [x] Add received and reconciled payroll history with CSV, and period-end balances and net fund contributions to Money reports (REPORT-02).
- [x] Add a monthly outlook after bills, variable spending and savings targets (BUD-02).
- [x] Add date-range pauses for recurring bills without changing the recurrence anchor or payment history (BILL-01).
- [x] Consolidate cloud validation and packaging behind the manual IPA workflow (SYS-03).
- [x] Run integrated validation on macOS and package [build 25](https://github.com/arthurrgsampaio/nummus/actions/runs/49429552134) before the appearance refresh.

- [x] Add an explicit local data reset, monochrome app chrome, filled calendar days and payday-based week and month totals.
- [ ] Verify data reset on an installation populated with synthetic records, along with payday totals and both appearances.

- [x] Add a shared payment agenda, new payroll cycles, cash-flow and payday planning, manual partial receipts and a single rolling weekly backup.
- [ ] Verify V13 to V14 migration, agenda consistency, reconciliation, and weekly Files backup recovery after reinstall on iPhone.
- [x] Restore monthly posted activity and a visible agenda on Home, and use adaptive accent, filled-control, and status colors across the five tabs and Settings.
- [ ] Check the revised Home and planning destinations, calendar selection, chart legends, swatches and notification switch states on iPhone in both languages and appearances. Repeat with larger text, Increase Contrast, Differentiate Without Color and VoiceOver.

### Consolidated calendar and payment refinement (EMP-01/03, SHIFT-03/04, PAY-08, SYS-03)

- [x] Add an expanded palette and custom HEX input using existing color keys. Show employer markers, a legend, and today-on-entry in Work.
- [x] Add custom payroll intervals and fixed monthly paydays, generated date overrides, monthly receipt totals and scheduled-shift labels.
- [x] Correct literal character corruption in the string catalog and add an automated UTF-8 and localization check.
- [x] Validate [build 29](https://github.com/arthurrgsampaio/nummus/actions/runs/49641916488) with 21 portable tests, 58 app tests and 5 UI tests. Verify the downloadable iPhone IPA, its bundle identifier and its Brazilian Portuguese strings.
- [ ] Verify on the iPhone with a backup and an in-place update. Check a multi-employer day, an overnight shift, date reset after a tab switch, a sheet edit, and custom colors in both appearances.
- [ ] Verify one weekly payment a week after cutoff and one monthly fixed payday, a moved prediction, a partial receipt, and month-end totals with the phone offline. Review both languages at an accessibility text size.

## v1.0 release checks

- [ ] Verify the daily-flow redesign on an iPhone. Onboard an employer, save a shift with automatic breaks, post an expense and income, confirm a bill and add to a fund from its list. Check the same paths in English and Brazilian Portuguese, light and dark themes, and at accessibility text sizes.

- [ ] Verify the daily-use revision on iPhone. Open a notification while Nummus is active and from the lock screen. Compare the next pending reminder in Nummus with the delivery and icon shown by iOS after signing. Check the home and Budget charts and long labels in both languages and large Dynamic Type.

- [x] Add English and Brazilian Portuguese to the app and introduce the updated indigo palette.
- [x] The owner confirmed build 18 worked on iPhone and accepted the palette for v1. The iOS simulator verified switching in both directions.
- [ ] Review Dynamic Type and decimal entry in both languages and appearances on iPhone.

- [ ] Verify the integrated build on iPhone, including upgrading existing data, offline launch, signing renewal, Files backup and recovery, device authentication, notification delivery, and accessibility.
- [ ] Confirm real employer cutoff conventions, holiday overrides, and optional overtime and premium rules before relying on estimates.
- [x] Add optional password protection for Files backups and support restoring older plaintext archives.
- [ ] Verify remaining v1 acceptance criteria, including encrypted backup and recovery on device, reporting and Work calendar behavior. Keep original currencies, dates and historical records authoritative.

## Backlog after v1.0

Apple Wallet/Shortcuts, automatic Apple Pay capture, bank CSV import, OCR for rosters/payslips, full Irish tax engine, widgets, iCloud, Apple Watch/iPad. Prioritize after stable release. Do not silently add to v1.0.
