# ADR 0001 — Native, offline-first application

Status: proposed baseline; signing/build feasibility pending. Date: 2026-12-10.

Context: owner has Windows and wants a real iPhone app for private use without a backend, reliable offline access, and readable Swift code. Data is sensitive; mandatory bank links are unacceptable. Need maintainable payroll and financial calculations.

Decision: SwiftUI + SwiftData native app, portable Swift package for domain, XcodeGen + GitHub Actions macOS for compilation, SideStore for free private signing, local reminders, optional reference FX API with cache. No app-store distribution planned. Use feature-first pragmatic MVVM / Clean Architecture, not a fully layered framework per feature.

Alternatives: PWA (simpler deployment but not preferred); cross-platform UI (unnecessary for iPhone-only); paid Apple Developer membership (possible future fallback, no present commitment).

Consequences: no Mac needed locally, but CI/device signing and updates require verification. Free signing expires roughly every seven days and renewal requires connectivity; automatic refresh not guaranteed. Private CI has quotas. Database and backups need robust migrations; financial calculations remain testable on Windows. No automatic Apple Wallet or bank sync in initial release.
