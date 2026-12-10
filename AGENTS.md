# Nummus — repository instructions

## Read before working

At the beginning of each session, inspect `git status` and read [README.md](README.md), [requirements](docs/REQUIREMENTS.md), [architecture](docs/ARCHITECTURE.md), [design](docs/DESIGN.md), [roadmap](docs/ROADMAP.md), [setup](docs/SETUP.md), [engineering standards](CONTRIBUTING.md), [changelog](CHANGELOG.md) and relevant [ADRs](docs/adr/). For UI, also read [design tokens](docs/design/tokens.json) and the [reference index](docs/design/references/INDEX.md), then open the corresponding dark and light PNGs. The repository is the durable source of truth; chat history is secondary. [Baseline review](docs/BASELINE_REVIEW.md) documents reconciliation of the planning packs, not a second requirements document.

## Product constraints

Nummus is a private native iPhone app: Swift, SwiftUI, SwiftData, Windows development, macOS CI, SideStore, offline-first. No backend, mandatory login, bank credentials or hardcoded real employers/accounts/financial data. Optional FX connection only. Apple Wallet and other deferred items remain out of v1.0. No weekly-hours-limit warnings. All jobs share the conflict detector and calendar. Income source/category optional; funds use manual deposits/withdrawals only; bill reminders are optional per bill and distinguish manual and direct debit. Preserve history and separate actual money, predictions, reservations and simulations. Never double-count linked financial operations. No production seed data; previews/tests may use synthetic values only.

## Design

Preserve the approved mint/forest, neutral, native iOS visual direction, semantic tokens, five-tab navigation, prominent monetary values and minimal forms. PNGs and HTML gallery are reference material only; never embed them as the app UI or use a WebView. Requirements win if a mockup conflicts with behavior; document any adaptation. Do not copy illustrative numbers into production. Verify both themes, Dynamic Type, VoiceOver and keyboard/safe-area behavior; compare real-device or simulator screenshots when available.

## Engineering and collaboration

Owner is a software developer learning Swift. Communicate in Brazilian Portuguese; use English for code, UI, technical docs and commits. Four-space indentation, idiomatic Swift, readable names, small functions, explicit errors, selective comments explaining why, and tests from the first code commit. Explain important Swift concepts separately. Follow feature-first, pragmatic Clean Architecture/MVVM with portable NummusCore; avoid unnecessary abstractions or dependencies. Use short-lived branches, Conventional Commits and SemVer. Read requirements relevant to every change. Preserve unrelated local changes.

Work in small vertical slices. Before implementing, identify requirement IDs, inspect current code and describe the approach for important decisions. Implement, test, review the diff, update appropriate docs and changelog, and report actual checks, assumptions and blockers. Do not claim tests/builds/release/device validation without evidence. Do not quietly drop or add scope. Confirm unresolved financial rules before relying on them for real data. Do not modify external accounts, billing, repository visibility, or perform destructive operations without explicit authorization. Never request Apple/bank secrets; do not commit pairing records, credentials, personal backups or real financial information.

## Current milestone

Documentation baseline only; no application code, pipeline, build or device tests have been completed. Start with Sprint 0 in ROADMAP.md. Inspect tooling and available CI before pinning versions. First deliver the smallest native app with persistent synthetic counter, portable core smoke tests, XcodeGen, CI and an IPA packaging workflow; validate installation, offline launch, update/refresh and persistence before expanding scope. No need to install every tool or create every planned folder in advance. Keep README concise, ROADMAP honest and ADRs current.
