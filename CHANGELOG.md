# Changelog

All notable changes to Nummus are documented here. Format inspired by Keep a Changelog; versioning follows SemVer.

## [Unreleased]

- Reorganize the five main tabs around daily work and money tasks, with direct actions for common entries and fund deposits.
- Group optional fields in shift and transaction forms and keep reports, settings, and record details within their relevant workflows.

- Request foreground notification banners and show pending reminders and test delivery from Home.
- Put posted activity and cash-flow charts on the main screens. Reveal Money reports directly and group Budget planning tools.
- Stack financial labels and amounts when horizontal space is limited.

- Show multiple employer markers in Work and restore today when reentering the tab.
- Offer 24 reusable category colors and custom HEX colors for employers, accounts, and funds.
- Add custom payroll intervals, fixed monthly paydays, generated payment-date overrides and monthly net totals.
- Refresh open payroll forecasts following shift and premium edits while preserving reconciled history.
- Repair damaged Portuguese characters and guard catalog encoding in CI.

- Restore current-month posted activity and the upcoming agenda on Home, with labeled shortcuts for accounts and planning.
- Apply restrained cobalt and semantic accents in light and dark mode. Use the native switch thumb position and a cobalt active fill in notification preferences.

- Add the financial calendar, effective-dated payroll cycles, payday headroom, cash scenarios and goal contribution planning.
- Reconcile partial manual income and reschedule expected deposits while preserving posted money.
- Add an optional weekly Files backup that replaces one external archive.
- Give Home shortcuts a visible button treatment and add a month-to-month review in Money.

- Add a confirmed local data reset for starting over after testing.
- Show payday-based week and month totals alongside hours worked.
- Adopt a monochrome interface and fill calendar cells for days with shifts. Group secondary tools and totals under disclosures.

### Added
- Choose the first or second occurrence of a repeated local shift time and enable an optional travel-gap warning between employers.
- Report confirmed payroll, payslip taxes and closed-period differences by month or year, with CSV export.
- Include historical balances, reservations and net fund contributions in Money reports and CSV.
- Compare monthly posted activity, dated receipts, open bills, remaining spending and savings targets.
- Pause recurring bills for a date range while retaining their schedule and existing payments.
- Export and restore optional password-protected Files backups while retaining plaintext backup compatibility.
- Add optional alerts for unconfirmed receipts, projected shortfalls, monthly savings targets and backups.
- Consolidated daily cash flow by currency with individual account shortfall warnings.
- Itemized paid time on payslips, actual gross and paid time comparisons, and manually applied shift premiums.
- English and Brazilian Portuguese interface and notifications, with a language picker in Settings.
- Indigo, cyan and violet palette for light and dark appearances, with matching app icons.
- Create, rename, archive and restore income and expense category preferences while retaining names on historical transactions.
- Configure opt-in reminders for shifts, payroll cutoff, expected payroll and manual expected income.
- Include payroll forecasts in the selected destination account's cash flow when configured.
- Move and reserve savings in one operation across tracked accounts, including actual foreign amounts and fees, and reverse from Funds.
- Show a conservative account-level safe-to-spend estimate for the selected cash-flow scenario and export Work history as CSV.
- Convert Home balances into the reporting currency using manual overrides or cached Frankfurter reference rates.
- Export the local store to Files, preview and queue a restore, and recover the previous store.
- Optional device authentication on return to Nummus, with an app switcher cover.
- Record actual shift hours while retaining the original schedule, and review monthly and annual Work totals.
- Configure employer payroll schedules, review suggested or custom pay periods, and reconcile partial and final payslips with signed adjustments.
- Model remaining monthly spending in daily cash flow, and replace a recurring bill frequency while preserving prior occurrences.
- Record, reconcile and reverse bill installments while keeping the unpaid remainder in forecasts.
- Add dated or undated expected deposits. Match existing Money income or post a new receipt, and optionally include dated expectations in cash flow.
- Add monthly and yearly Money reports by currency and account, category and income breakdowns, and local CSV export.
- Filter transactions by currency, source, employer and category. Reuse recently used categories when entering transactions.
- Optional per-bill local reminders with configurable lead time, local delivery time, weekly overdue follow-up, and snooze.
- Effective-dated revisions for recurring bill details, preserving the original cadence and saved occurrences.
- Daily bill cash-flow projection by account with the first projected shortfall and a list of unpaid bills.
- Account-backed savings funds with editable goals, deadlines and manual deposit and withdrawal history.
- Home shows actual balances by currency, reserved and unreserved money, open bills and upcoming shifts.
- Money and Budget include fund reservations in available balances and bill forecasts.
- Delete unused Money accounts or archive and restore accounts while preserving linked history.
- Filter Money transactions by this month, last month, or a custom date range.
- Set monthly essential spending, discretionary spending and savings targets. Reuse earlier targets and compare them with posted expenses and net manual fund contributions.
- Correct or remove pay terms with preserved revision history and an optional refresh of scheduled estimates.
- Save payslip drafts with actual deductions, compare net pay against an estimate and confirm or match a single Money receipt.
- Budget bills with one-time and recurring schedules, monthly views, overdue balances and a per-account forecast.
- Confirm, reverse, skip or reschedule individual bills. Confirmed payments enter Money as one linked expense.
- Money accounts with independent currencies and opening balances, plus actual income, expenses, adjustments and transfers.
- Transaction filters, corrections and reversal history. Cross-currency transfers retain both actual amounts and any separate fee.
- Account details with the opening balance, account activity and a preselected account for new transactions.
- Native Home, Work, Money, Budget, and Funds tabs with truthful empty states.
- Settings accessible from Home with a persistent System, Light, or Dark appearance preference.
- Portable currency and money types with exact minor-unit conversion and checked arithmetic.
- A reporting currency preference saved locally in Settings.
- A versioned SwiftData baseline with a compatibility test for the existing counter store.
- Employer registration from Work with calendar color, icon, hourly rate, currency, and effective date. Employers and their initial pay terms are saved locally.
- Edit employer details, add effective-dated pay terms, and archive or restore employers with their history.
- Default the reporting currency to EUR and suggest that preference when creating an employer.
- Unified Work calendar with employer filters and local shift creation, editing, duplication and cancellation.
- Overnight shifts, manual unpaid breaks, paid time and gross estimates based on saved pay terms.
- A confirmation for overlapping shifts and duplicate detection across the work calendar.
- Employer-specific automatic paid and unpaid break rules with shift overrides. Saved breaks retain their values when rules change.
- A weekly summary that separates scheduled and completed paid time.
- Copy a week's active-employer shifts to the following week, with one save and conflict detection.
- Move directly between weeks and see shift duration, unpaid breaks and paid time separately.
- Delete a shift after confirming. The shift and its snapshots are removed together.
- Estimate net pay with an optional deduction percentage in dated pay terms. Each shift retains the applied estimate inputs.

### Changed
- Dispatch release validation manually and run the test suites before packaging the same revision.
- Lead with available balances in Home, Money and account detail. Keep total and reserved money as supporting amounts.
- Replace Home month controls and detailed projections with a short upcoming preview and a shortcut to Budget cash flow. Group Money filters and add actions.
- Replace the coin mark with an angled N on a dark indigo icon in both system appearances.
- Account icons follow the account type automatically.
- Use the owner's default unpaid break thresholds when an employer has no custom rules.
- Select a complete start and end date and time when creating or editing a shift, including shifts spanning several days.
- Move the infrastructure counter and test notification to Settings > Diagnostics.
- Show Home and the tab bar immediately. Open the counter store when Diagnostics is opened.

### Fixed
- Show the latest effective hourly rate in Employers, or label the first future rate with its start date.
- Edit the default break thresholds from the employer screen while retaining the other thresholds for that employer.
- Divide paid minutes between the calendar weeks a shift actually spans.
- Center the Work add-shift button, use theme-appropriate text contrast and label the break input.
- Confirm employer archive and restore actions, then return to the employer list with the updated status.
- Render calendar color swatches in their assigned colors and mark the selection independently.

## [0.0.1] - 2026-12-11

### Added
- Initial v1.0 requirements baseline, including optional per-bill payment reminders for manual and automatic payments.
- Architecture proposal, setup guide, roadmap, engineering conventions and coding-assistant context.
- Unified visual design specification, semantic tokens, 58 individual mockups and six contact sheets in both themes, plus offline gallery.
- Integrated documentation links, initial repository hygiene configuration, Codex bootstrap prompt and baseline review.
- Branded native infrastructure screen with light and dark themes, a local SwiftData test counter and an opt-in test notification.
- Portable NummusCore package with Swift Testing smoke tests and an iOS integration test for reopening the local store.
- XcodeGen project specification, automated CI and a manual unsigned IPA workflow for SideStore.

### Fixed
- Add the Nummus coin mark to the iPhone Home Screen icon in light and dark appearances.

### Clarified
- Payroll reconciliation requires atomic actual ledger posting before a receipt changes account balances; milestone ordering now makes this dependency explicit.
- Keep planned savings, actual fund contributions and remaining lifestyle budgets separate to avoid duplicate deductions.

Builds 1 and 2 were produced after CI passed. The owner confirmed the in-place update, counter persistence, Home Screen icon, offline launch and local notification delivery on iPhone. The owner subsequently confirmed signing renewal over USB and accessibility checks. The local v0.0.1 tag points to the exact source revision for build 2.
