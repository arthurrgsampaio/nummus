# Engineering standards

## Code

Use English identifiers and English source strings. Ship interface copy, errors, accessibility labels and notifications in both English and Brazilian Portuguese. Use four spaces, LF, UTF-8, and a trailing newline. PascalCase types, lowerCamelCase properties/functions, meaningful names and labels per Swift API Design Guidelines. Prefer `let`, value semantics, early `guard`, typed errors, small focused types and functions. Avoid force unwraps, force casts, `try!`, silent catch, magic numbers, duplicated financial calculations and unnecessary abstraction. Prefer simple SwiftUI composition; use `@Observable` models only where view state warrants them. MainActor for UI state; isolate asynchronous I/O. Use Swift 6 concurrency checks and address warnings rather than suppressing them without reason.

Comments explain why, non-obvious invariants, tradeoffs, rounding or payroll policy; do not narrate syntax. Public APIs with non-obvious contracts get concise DocC documentation. Use `swift-format` where available (4-space config; confirm version in Sprint 0). Add lint checks once the toolchain is pinned. Keep code approachable to a developer learning Swift. Explain significant new language patterns in the PR/learning notes, not as pervasive inline comments.

Use `Resources/Localizable.xcstrings` for app strings and `Resources/InfoPlist.xcstrings` for system permission descriptions. Pass localized SwiftUI keys to views. Resolve strings used outside SwiftUI with `NummusLanguage`. Include placeholders and plural variations for each language. Keep data identifiers and CSV formats stable across languages.

## Workflow

1. Small issue/requirement ID and branch (`feat/payroll-periods`, `fix/overnight-conflicts`, `docs/setup`).
2. Implement a vertical slice with tests; no unrelated refactoring.
3. Run core tests locally (`swift test --package-path Packages/NummusCore` once created); run CI and relevant UI/device tests.
4. Review diff for readability, errors, duplicate accounting, privacy, accessibility and migration risks.
5. Update README only for setup/status changes, requirements for changed scope, architecture/ADR for design decisions, and changelog for user-visible changes. Update docs in same commit/PR.
6. Merge after checks; tag verified releases only.

Keep commits focused and group related commits in one PR that can be reviewed and verified together. Run the manual IPA workflow once the integrated PR is ready for an iPhone check. It runs CI before packaging the same revision. The IPA build number identifies a particular build. Tag a SemVer release after its milestone gates pass.

Use Conventional Commits (`feat(work): add shift registration`, `fix(payroll): preserve cutoff overrides`, `test(core): cover overnight conflicts`, `docs: update setup`). SemVer with pre-1.0 milestones; do not claim a version is released before a verified build. Changelog follows Keep a Changelog: Unreleased, Added, Changed, Fixed, Security, Removed as applicable; no exhaustive commit dump. No fake completed checkboxes.

## Test strategy

Swift Testing for pure core, deterministic fixtures and injected clock/rates/time zones. Unit tests for money rounding, duration/break thresholds, paid breaks, DST, overlaps incl. overnight, duplicate shifts, salary rate history, payroll frequencies, short months and overrides. Integration tests for SwiftData, migrations, ledger atomicity/idempotency, partial receipts, multiple adjustments, recurring bills, payment reminder cancellation, transfers, funds, budget and backup restore. UI/XCUITest for main flows and validation. Actual iPhone testing for notification permission/delivery, Face ID, signing and refresh, offline and upgrade. Never use real financial data in fixtures. Prioritize meaningful boundary tests and business invariants over arbitrary coverage percentages.

Definition of done: acceptance criteria met, tests pass (or explicit blocker), no known regression, updated docs, clear errors and empty states, accessible labels, no secrets. Do not claim tests ran if only written. No personal data, Apple credentials, certificates, pairing records, real payslips or backups in Git; use appropriate .gitignore and check git status before commits.

References: https://www.swift.org/documentation/api-design-guidelines/ · https://github.com/swiftlang/swift-format · https://www.conventionalcommits.org/ · https://semver.org/ · https://keepachangelog.com/
