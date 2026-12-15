# Architecture

Status: architecture baseline with a local Sprint 0 implementation. CI and device validation are pending. See [requirements](REQUIREMENTS.md).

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

The initial `NummusCore.Money` value stores signed `Int64` minor units and an ISO 4217 currency. The first supported set is BRL, EUR, GBP, JPY, KWD and USD. Decimal conversion rejects excess fractional precision and overflow. Addition and subtraction require matching currencies. Payroll and FX rounding policies belong at their respective use-case boundaries.

Open the synthetic SwiftData store from Diagnostics. The versioned baseline preserves the existing counter entity and store location, and the compatibility test opens a store created with the earlier schema declaration. Schema V2 adds Employer and EmploymentTerms in a lightweight migration. Keep the employer separate from the effective-dated pay terms. Store hourly rates as Decimal and retain the original currency and time zone with the effective date. Settings stores the reporting currency locally, falls back to EUR when unset, and preserves an existing selection. The new employer form suggests that preference while keeping the employer currency independently editable. Schema V3 adds a separate archive record keyed by employer ID. It preserves the V2 employer and terms models while adding the archive state. Profile edits preserve pay terms. Each additional pay term has an explicit local effective date in the employer's saved time zone. A second entry for the same day requires a different effective date. Home and the tab bar render before the store opens. Home, Work, Money, Budget, Funds and Diagnostics share one local model container. When a screen needs persisted records, load its content within its existing navigation and keep loading, empty and error states distinct.

## Payment agenda

NummusCore defines civil payroll cycles, pay estimation, payment states and exact daily totals. PaymentAgenda adapts SwiftData records for the calendar, Home, cash flow, the monthly plan, reports, Funds and reminders. Forecast generation is read-only. Saved periods take precedence over generated cycles. Unconfirmed suggestions spanning a changed payroll boundary require explicit period review. Saved payment-date overrides retain the original payroll date. Reconciliation links ledger deposits and removes only the outstanding forecast amount.

Schema V14 adds effective-dated payroll rules, rescheduling overrides and manual income installments as additive models. The existing models remain readable. The weekly backup uses the versioned SQLite archive with a persistent security-scoped Files bookmark and an atomic replacement inside a coordinated write. The app preserves the prior external archive when local storage is empty, pending restore or pending erase. The same importer reads the weekly archive after reinstallation. Background refresh is requested opportunistically and foreground entry retries overdue work.

Calendar color keys remain ordinary strings. Existing preset keys are read unchanged, and custom colors are normalized to `#RRGGBB`. SwiftUI derives a contrast-safe indicator from the recorded color. The Work tab owns activation and today selection. SwiftData retains its V14 schema.

Custom payroll intervals and optional fixed monthly paydays extend the existing schedule revision rule code. Old codes remain valid. Fixed monthly dates use the first matching day on or after cutoff, clamped to the last day in shorter months. The existing weekend convention applies afterward. Generated date overrides retain employer, cutoff and currency identity and are included in destination-window queries. Open reviewed periods refresh from assigned shifts. Periods with receipt links retain their baselines. Calendar totals use one outstanding-net calculation per currency.

## Offline and safety

Local store with explicit error handling, migration plan and versioned backup. No logging of real balances, payslips or credentials. Optional app lock is distinct from encryption. Password-protected backup exports use the versioned format specified in [ADR 0002](adr/0002-password-protected-backups.md). Verify restore before destructive replacement. FX requests carry currency codes only; cache quote and fetch dates; missing quotes yield incomplete aggregate, never fake rate. Local notification scheduling is bounded and refreshed on app launch/edits; iOS background execution is not guaranteed. Protect personal data in app-switcher and notification previews as appropriate.

Schema V4 adds ShiftRecord with an employer ID, absolute start/end times, entry time zone, unpaid minutes, status and the applied hourly rate and currency snapshot. An edit within the same employer and local work day preserves the saved pay snapshot. Moving employers or work days uses terms in effect for the new start. Calendar display can show overnight shifts on both touched days. Gross estimates stay in their original currency and never post to a ledger.

Schema V5 adds employer break rules and paid-break snapshots in separate tables. Existing unpaid minutes stay on each shift, and changes to a rule only affect shifts that use automatic breaks when saved. Start and end are stored as instants with the original entry time zone. The weekly summary splits shifts at calendar-week boundaries and shows elapsed duration and paid time for scheduled and completed shifts. Without a recorded break time, cumulative proportional allocation of unpaid minutes preserves whole minutes across adjacent weeks. Copying a week uses shifts starting in that week, keeps wall-clock start/end and saved paid or unpaid break lengths, takes applicable pay terms at the new start, and saves the batch only after duplicate and overlap validation. Payroll-period allocation is separate.

Schema V6 adds an optional deduction percentage keyed by pay term or shift. A shift snapshots the percentage with its hourly rate and currency. Same-day edits keep the saved terms and deduction. Changing the employer or local start date uses the newly applicable terms. Work uses Decimal for gross and net estimates in the original currency. Deleting a shift removes its break and deduction snapshots in the same save.

Schema V7 adds accounts and a manual actual ledger. Currency and opening balance are stable per account. Ledger dates are civil dates encoded at UTC midnight. A transfer is one record with both account IDs, the sent and received amounts, and a separately charged source-currency fee. Corrections reverse the original and insert its replacement in one save using a stable form ID. Reversal keeps the original values and excludes them from current balances. Opening balances and adjustments have no income classification. Booked entries drive account balances and separate totals by currency.

Schema V8 adds bill plans and occurrence state. A plan plus its original due date identifies an occurrence even after an override. A confirmed payment and its actual expense are saved together. Reversing the payment opens the occurrence and reverses the linked expense in the same save. Money displays linked entries and delegates their corrections to Budget. The bill forecast subtracts open amounts from posted balances in the scheduled account through the selected month, including overdue bills.

Schema V9 records shift pay-term provenance, pay term revisions and payroll receipts. Legacy shift snapshots can conservatively protect a previously used term. A correction records prior values and can refresh scheduled estimates on request. Payroll drafts preserve actual payslip values and an optional expected net in original currency. Confirmation links compatible existing income or posts a single new Money entry in the same save. Reversing a new posting reverses its income. Reversing a match leaves the original manual entry in Money.

Schema V10 stores account-backed funds and immutable signed movements as reservations outside the actual ledger. Money, Budget and Home derive the unreserved balance as actual minus reserved. Deposits must have funds available on the selected date and at present. Withdrawals preserve nonnegative fund balances throughout history. Actual expenses keep their values even when a reservation exceeds the remaining account balance.

Account archives use a marker keyed by account ID. The deletion check includes reversed ledger entries, either transfer leg, bill plans and funds. Schema V10 also introduces monthly targets keyed by civil month and currency, and optional expense classifications keyed by ledger ID. A correction stores the new classification with its replacement ledger entry. Monthly variable spending excludes bill payments linked to Budget, and savings progress counts signed fund movements only.

Schema V11 adds per-bill reminder settings and effective-dated revisions for bill details. Revisions apply by original scheduled day and leave occurrence identity and cadence intact. A revision cannot overwrite a later revision or affect an occurrence that already has an event record. The notification coordinator schedules a rolling 60-day window with a bounded queue and refreshes on foreground entry and after bill changes. Notification payloads identify the occurrence without including names or amounts on the lock screen. Bill installments retain links to their expenses and reduce the projected amount due. Legacy final payment links remain valid. Manual expected income retains an estimate separately from the received ledger entry. Payroll and expected income share the guard against reusing a linked deposit. Cash flow starts from unreserved actual balances, uses outstanding bill amounts, and can include dated manual expected income. Expenses are applied before same-day expected income. Optional variable-spending scenarios assign the remaining classified monthly targets to the selected account and split them into exact minor units over the remaining days. A cadence change stops the old rule at a boundary and creates a successor in the same save. Money reports use actual ledger entries, count transfer fees once, and export a local CSV. Historical balances omit accounts before their opening day and use reservations recorded through the report date. Payroll history uses the receipt date for actual pay and the final receipt date for closed comparisons. Comparisons include earlier installments, and only explicit net adjustments explain variances. Monthly planning includes only the unpaid portion of bills and the remaining portion of spending targets.

Schema V12 stores original shift schedules and pay-period forecasts separately from actual payroll receipts. The reviewed forecast uses unique shift assignments, rejects overlapping employer periods, allocates boundary shifts only after selection and rounds once at the period boundary. Explicit receipt links classify partial and final payments without posting the ledger again. Reversing a receipt returns its amount to the outstanding calculation. Payroll forecasts enter account cash flow only when a compatible destination is selected and expected receipts are enabled. Work and payment notification preferences use a separate bounded queue, with generic previews and links to the affected records.

The version 1 backup envelope contains a SQLite snapshot, schema version, creation date and SHA-256 integrity digest. SwiftData opens and migrates an isolated copy for the restore preview. A confirmed restore is queued for a clean launch. The SQLite backup transaction preserves the previous store on a failed copy, and a separate recovery archive is written before replacement. Fund transfers save a transfer, reservation movement and audit link together. Reversing a linked transfer records the opposite reservation movement and reverses the ledger transfer. Current safe-to-spend uses the posted unreserved balance and modeled outflows, without expected receipts.

The backup covers local SwiftData records. Device settings and signing stay on the device. App lock uses LocalAuthentication and covers background snapshots. Exchange quotes are scoped by source and reporting currencies. Frankfurter receives only currency codes when enabled. Manual overrides take precedence, reporting rounds once per total, and the original amounts are retained.

The app has English and Brazilian Portuguese localization. The language preference supplies the SwiftUI locale and a language-specific bundle for strings outside SwiftUI. Localization changes presentation and input formatting. Currency codes, stored amounts, model identifiers and the machine-readable CSV fields remain independent of the selected language.

## Build and release


The Sprint 0 CI workflow defines portable package tests and formatting checks on Linux and an app persistence test on the iOS simulator. A manual macOS workflow generates an arm64 iPhoneOS app with XcodeGen and xcodebuild, disables signing and packages `Payload/Nummus.app` as an IPA for SideStore. Workflows pin toolchain selection and action commits and log actual versions. The IPA workflow first calls the shared CI checks for the same revision. Both workflows are manually dispatched, and updating a branch or pull request does not start a run. CI uses no developer credentials or certificates. SideStore may alter signing and bundle metadata. Verify install, refresh, update, persistence and notifications on a device. Verify Face ID and a backup and recovery path before using real data.

## References

- https://developer.apple.com/documentation/swiftui
- https://developer.apple.com/documentation/swiftdata
- https://developer.apple.com/documentation/usernotifications
- https://developer.apple.com/documentation/cryptokit
- https://www.swift.org/documentation/api-design-guidelines/
- https://github.com/yonaskolb/XcodeGen
- https://docs.github.com/en/actions/reference/runners/github-hosted-runners
- https://frankfurter.dev/
