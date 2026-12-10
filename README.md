# Nummus

Your time. Your money. Your future.

Nummus is a private, native iOS app for tracking work, payroll, personal finances, budgets and savings funds. It is offline-first, with optional online exchange-rate updates. No bank credentials, backend or user account are required.

**Status:** v1.0 scope baseline; implementation not started. Next milestone: v0.0.1 infrastructure validation.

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

Start with [START_HERE.md](START_HERE.md), then follow [Setup](docs/SETUP.md) to prepare Windows, GitHub and SideStore. Open the repository in VS Code and give Codex the [bootstrap prompt](docs/CODEX_START.md). The project is not yet buildable: `project.yml`, the Swift package, app sources and CI workflows will be introduced in v0.0.1. Do not treat this documentation package as an IPA or source-code release.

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

Private personal project. No public distribution or license grant is intended. Reference images and gallery are documentation, not application resources.
