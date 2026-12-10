# ADR 0001 — Native, offline-first application

Status: adopted for the local Sprint 0 implementation. Build and signing validation are pending. Date: 2026-12-10.

Context: owner has Windows and wants a real iPhone app for private use without a backend, reliable offline access, and readable Swift code. Data is sensitive; mandatory bank links are unacceptable. Need maintainable payroll and financial calculations.

Decision: SwiftUI + SwiftData native app, portable Swift package for domain, XcodeGen + GitHub Actions macOS for compilation, SideStore for free private signing, local reminders, optional reference FX API with cache. No app-store distribution planned. Use feature-first pragmatic MVVM / Clean Architecture, not a fully layered framework per feature.

Alternatives: PWA (simpler deployment but not preferred); cross-platform UI (unnecessary for iPhone-only); paid Apple Developer membership (possible future fallback, no present commitment).

Consequences: no Mac needed locally, but CI/device signing and updates require verification. Free signing expires roughly every seven days and renewal requires connectivity; automatic refresh not guaranteed. Private CI has quotas. Database and backups need robust migrations; financial calculations remain testable on Windows. No automatic Apple Wallet or bank sync in initial release.

Sprint 0 selects `com.arthurrodrigues.nummus`, iOS 17, Xcode 26.6 on `macos-26`, and XcodeGen 2.49.0 with the published archive checksum. The Linux job uses Swift 6.4.3 and the portable package declares Swift tools 6.0. SwiftData explicitly uses local storage for the synthetic counter. Validate the effective signed app identity before relying on upgrades and preserve it across later builds.
