# Nummus

Your time. Your money. Your future.

Nummus is a native iOS app for tracking work, payroll, personal finances, budgets and savings funds. It is offline-first, with optional online exchange-rate updates. No bank credentials, backend or user account are required.

**Status:** v0.0.1 infrastructure was verified on iPhone. Foundation and the Work milestone are in progress. Employer registration, currency, colors and editing have been exercised on iPhone. Work includes a local shift calendar, multi-day scheduling, employer break rules, weekly, monthly and yearly summaries, week copying, and actual hours with an original schedule snapshot. Money includes local accounts, account archiving and deletion for unused accounts, actual income and expenses, adjustments, transfers, and balances by currency. Money also tracks expected income, provides monthly and yearly reports, and exports actual activity as CSV. Budget includes recurring bills, upcoming payment forecasts, linked payment confirmation and installments, monthly spending and savings targets, opt-in bill reminders, recurring schedule revisions, and daily bill cash flow. Payroll records payslip drafts, actual deductions and confirmed or matched deposits. Payroll also supports configured schedules, reviewed pay periods and partial or final reconciliation. Funds reserves existing money for goals. Home leads with available money, summarizes recorded income and spending for the current month, and previews upcoming bills, receipts and shifts. Budget owns monthly planning and cash flow.

## Core capabilities

- Dynamic employers, shifts, unpaid breaks, integrated calendar and scheduling conflicts.
- Weekly, fortnightly, monthly or irregular payroll; editable cutoffs and paydays; payslip reconciliation.
- Manual bank and cash accounts, income (including unassigned income), expenses and transfers.
- Recurring bills with optional payment reminders, monthly budgets, cash-flow forecasts and manual savings funds.
- Multi-currency balances, cached exchange rates, analytics, local notifications, optional Face ID and backup/restore.

Apple Wallet automation, bank statement import, OCR, full Irish tax computation, widgets and cloud sync are deferred.

## Stack

Swift 6, SwiftUI, SwiftData, Swift Charts, Swift Package Manager, Swift Testing, XCTest, XcodeGen, GitHub Actions, SideStore and Frankfurter. Develop on Windows; build iOS on a macOS CI runner. No third-party runtime libraries initially.

## Getting started

Follow [Setup](docs/SETUP.md) to run the portable tests, build an IPA in GitHub Actions and validate it with local signing. Settings includes diagnostics for checking local counter persistence and notification delivery. The manual iOS workflow runs portable and simulator tests before building the IPA from the same commit. It generates the Xcode project from `project.yml` on macOS CI.

Settings includes an English and Brazilian Portuguese language picker, local backup and restore with optional password protection, and optional Face ID or device-passcode authentication.

## Documentation

- [Requirements](docs/REQUIREMENTS.md): functional scope and acceptance criteria.
- [Architecture](docs/ARCHITECTURE.md): boundaries, data, money, dates and security.
- [Design](docs/DESIGN.md): approved UI direction and interaction patterns; [tokens](docs/design/tokens.json), [screen index](docs/design/references/INDEX.md), [offline gallery](docs/design/source/gallery.html).
- [Baseline review](docs/BASELINE_REVIEW.md): what was reconciled and remaining validation gates.
- [Roadmap](docs/ROADMAP.md): milestones and release gates.
- [Setup](docs/SETUP.md): Windows, CI and device provisioning.
- [Contributing](CONTRIBUTING.md): code, tests, commits and review standards.
- [Changelog](CHANGELOG.md): actual changes, not planned features.
- [ADR 0001](docs/adr/0001-offline-native.md): native offline-first architecture decision.
- [AGENTS.md](AGENTS.md): context and working rules for coding assistants.

## Development workflow

Create a short-lived branch, implement a small vertical slice, add tests, update the relevant docs, run checks, then merge into `main`. Tag tested releases using SemVer (`v0.0.1`, etc.). Keep financial data, credentials, signing files and personal backups out of Git.

Personal project. The source repository is public. Device records and signing material are local. No App Store distribution or license grant is intended. Reference images and gallery are documentation, not application resources.
