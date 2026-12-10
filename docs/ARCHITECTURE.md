# Architecture

Status: proposed baseline, not implemented. See [requirements](REQUIREMENTS.md).

## Stack and boundaries

Native Swift 6 / SwiftUI, Observation (`@Observable` where warranted), SwiftData, Swift Charts, Swift Concurrency, Foundation (`Decimal`, Calendar, TimeZone), Swift Package Manager, Swift Testing for domain and integration tests, XCTest/XCUITest for device UI. URLSession/Codable for Frankfurter exchange rates. UserNotifications for local reminders; LocalAuthentication and Keychain for optional app lock/sensitive settings; CryptoKit for authenticated encryption with a vetted password KDF (choice pending). XcodeGen, GitHub Actions macOS, SideStore, VS Code on Windows. Minimum iOS 17 is a proposed baseline for SwiftData/Observation; pin a compatible stable Swift/Xcode version and deployment target after the first build. No backend or runtime third-party dependencies by default.

Use feature-first organization, pragmatic Clean Architecture + MVVM. Views render and collect input; ViewModels manage presentation state only when needed. Application use cases coordinate multi-step actions. Pure domain rules are independent of SwiftUI, SwiftData and iOS. Infrastructure implements persistence, FX, notifications, auth and backup. Dependencies point inward; the app composition root wires implementations. Prefer concrete types; introduce protocols only for useful boundaries, test seams or alternate implementations. No mandatory ViewModel or repository per entity. Avoid global mutable state.

```text
Nummus (composition root)
  Features / SwiftUI -> application use cases -> NummusCore
                         |                         ^
                         v                         |
                      repository/service contracts |
                         ^                         |
            SwiftData / iOS services / HTTP adapters
```

## Planned repository (create incrementally)

```text
nummus/
  App/                       # entry point, routing, composition
  Features/
    Home/
    Work/                    # employers, shifts, calendar, payroll
    Money/                   # accounts, income, expenses, transfers
    Budget/                  # recurring bills, scenarios, cash flow
    Funds/
    Settings/
  DesignSystem/              # shared components, semantic colors
  Data/                      # persistence, repositories, migrations
  Services/                  # FX, notifications, backup, auth
  Packages/NummusCore/
    Package.swift
    Sources/NummusCore/      # domain and platform-independent use cases
    Tests/NummusCoreTests/
  Tests/                     # app integration tests
  UITests/
  Resources/
  docs/adr/
  .github/workflows/
  project.yml
  README.md
  CONTRIBUTING.md
  CHANGELOG.md
  AGENTS.md
```

Do not create empty feature folders or boilerplate merely to match the tree. The Swift package should compile/test on Windows and CI without an Apple SDK. SwiftData adapters and iOS services build on macOS only. XcodeGen generates the Xcode project from tracked YAML; the baseline .gitignore excludes generated Nummus.xcodeproj/ and Nummus.xcworkspace/. If shared schemes or configuration must be tracked, make that choice explicitly in an ADR. Reference PNGs and HTML remain in docs, not app bundle resources. Keep one stable bundle identifier for updates.

## Domain and persistence

Suggested entities: Employer, EmploymentTerms (effective dates), BreakRule, Shift (terms snapshot), PayrollSchedule, PayPeriod, ExpectedPayment, Payslip, PaymentAdjustment, IncomeSource, Account (currency/opening balance/date), Transaction, TransactionCategory, Transfer, RecurringExpense, ExpenseOccurrence, Budget, BudgetScenario, Fund, FundMovement, ExchangeRate, Reminder, AppSettings. Use UUIDs, relationships with explicit deletion rules and archive historical entities. Separate domain value types from SwiftData models where it buys portability or testability. Design entities per milestone, not all up front.

Money: amount + ISO currency as a value object. Use integer minor units with currency-specific precision or Decimal quantized at a defined boundary; never Double for accounting. Decimal FX and hourly-rate calculations; explicit rounding policy and tests (per shift versus per period agreed with payroll). Sum only same-currency amounts unless conversion is explicit. Preserve currency, original amount, actual transfer FX/fees and historical conversion provenance. Balance comes from posted ledger entries and opening balances, not mutable independent totals. Confirm payroll/bills and their ledger links in one save; idempotency and unique occurrence keys prevent duplicates. Editing or reversing linked transactions must update associated states coherently. Account/ledger posting is a prerequisite for real payment confirmation: a standalone payroll slice may calculate and preview reconciliation but must not claim actual credit. Model installments as separate linked posted receipts with a remaining forecast; keep the original expected amount immutable after first confirmation. Use stable IDs to make repeat taps safe. Funds are reservations of existing account money or transfers to distinct tracked accounts, never new income.

Dates: store absolute instants for shift start/end and separate local calendar days for payroll, budget and bills. Persist applicable time zone (default proposal Europe/Dublin); inject clock/calendar in tests. Use half-open ranges for overlaps and period boundaries; handle overnight, DST, leap years, short months, fortnightly anchors and cutoff overrides explicitly. Store original reconciled forecast snapshots and actual receipts separately. Do not equate month worked and month paid.

## Offline and safety

Local store with explicit error handling, migration plan and versioned backup. No logging of real balances, payslips or credentials. Optional app lock is distinct from encryption. Password backup requires a reviewed KDF, random salt/nonce and authenticated encryption; defer implementation until selected, never invent cryptography. Verify restore before destructive replacement. FX requests carry currency codes only; cache quote and fetch dates; missing quotes yield incomplete aggregate, never fake rate. Local notification scheduling is bounded and refreshed on app launch/edits; iOS background execution is not guaranteed. Protect personal data in app-switcher and notification previews as appropriate.

## Build and release

GitHub Actions runs portable package tests and formatting checks, then macOS integration/UI tests and manually triggered device build. Pin runner/toolchain and action versions (SHA where appropriate); record actual toolchain in release metadata. Generate arm64 iPhoneOS app with XcodeGen/xcodebuild, signing disabled for intermediate artifact; package `Payload/Nummus.app` as IPA for SideStore signing. This workflow is planned, not tested. No developer credentials/certificates in CI. SideStore may alter signing/bundle metadata; validate install, refresh, update, persistence, Face ID and notifications. Keep backup and recovery path before using real data. GitHub private runner quotas may incur costs; use budget controls and manual macOS builds initially.

## References

- https://developer.apple.com/documentation/swiftui
- https://developer.apple.com/documentation/swiftdata
- https://developer.apple.com/documentation/usernotifications
- https://developer.apple.com/documentation/cryptokit
- https://www.swift.org/documentation/api-design-guidelines/
- https://github.com/yonaskolb/XcodeGen
- https://docs.github.com/en/actions/reference/runners/github-hosted-runners
- https://frankfurter.dev/
