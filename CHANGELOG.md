# Changelog

All notable changes to Nummus are documented here. Format inspired by Keep a Changelog; versioning follows SemVer.

## [Unreleased]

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

Builds 1 and 2 were produced after CI passed. The owner confirmed the in-place update, counter persistence, Home Screen icon, offline launch and local notification delivery on iPhone. Signing renewal and accessibility checks are pending.
