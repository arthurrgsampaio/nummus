# Initial baseline review

Date: 2026-12-10. Status: consolidated specification, not implementation.

## Inputs reviewed

The existing Nummus_Documentacao.zip (nine documentation files), Nummus_Visual_References.zip (69 files) and the earlier consolidated specification were inspected against the product decisions in the planning conversation. Their source archives passed ZIP integrity checks. The core product requirements were already present. The consolidated baseline includes the original static reference assets unchanged; the former visual-only START_HERE was replaced with a single entry point.

## Traceability of scope

| Product decision | Canonical requirements | Visual screens |
|---|---|---|
| Dynamic employers, history, paid/unpaid breaks, different pay frequencies | EMP-01–03 | 03–04, 08 |
| Minimal shift entry, all employers together, same-day and overnight conflicts, no weekly-hours alerts | SHIFT-01–04 | 02, 05–06 |
| Variable cutoff/payday, estimated deductions, actual payslips, partial/final receipts and categorized differences | PAY-01–07 | 07–09, 26 |
| Opening balances, bank/cash, income with optional source, arbitrary extras, expenses and transfers | MONEY-01–04 | 10–14 |
| Fixed bills, manual/direct debit, optional per-bill reminders and confirmation | BILL-01–03, NOTIF-01–02 | 15–16, 23, 28 |
| Monthly savings target, lifestyle simulations, projected negative days and safe-to-spend | BUD-01–03 | 01, 17–18 |
| Manual fund deposits and withdrawals, goals and no double-counting | FUND-01–02 | 19–21 |
| Multiple currencies, online reference rates with dated offline cache | FX-01–02 | 14, 27 |
| Payment/shift/bill reminders, local permissions, analytics | NOTIF-01–02, REPORT-01–02 | 23, 26, 28 |
| Native offline, private signing, no seed records, security, backups, export and migrations | SYS-01–03 | 22, 25, 29 |
| Five tabs, quick actions, both themes, native accessible interface | Product and UX, DESIGN.md | 01–29 |

## Changes made in the consolidated package

- Cross-linked AGENTS, README, design guide, tokens, index and setup; explicitly require consultation of UI references at each feature.
- Added one START_HERE, durable Codex bootstrap prompt, `.gitignore` and `.editorconfig`. Kept all visual references and gallery as trackable documentation.
- Clarified actual-ledger dependency of payroll confirmation and milestone boundaries; clarified savings/expense budget deduplication and quick action navigation. These are consistency corrections, not extra product features.
- Preserved the scope and original references. No runtime source, generated Xcode project, workflows or claims of completed tests were added. README remains concise; requirements/architecture/design are canonical; this review only records the consolidation.

## Pending decisions and gates

- Actual pay/break terms, cutoff dates and estimated deductions are entered by user; no example values become defaults.
- Confirm payroll allocation around midnight/cutoff, period/day boundary and rounding policies, holiday/business-day adjustments, budget variable-spend timing, and currency reporting details before production use.
- Verify exact iOS version, stable Xcode/Swift toolchain, runner availability/CI budget, device installation, app identity and SideStore refresh/update. Local Swift setup may be incomplete.
- Verify local notifications, Face ID, database migrations, backup KDF/authenticated encryption, recovery and offline behavior on a device before live financial data.
- Visual references are static, synthetic examples; not a single coherent database and not pixel-exact SwiftUI captures. Actual UI contrast, layout and accessibility remain to be tested.
- Apple Wallet, automatic bank integration, OCR, full Irish tax computation, widgets and cloud sync remain deferred.

No local Windows repository or GitHub account was inspected. The first Codex task verifies that environment. No software or app has been compiled, installed or executed by this documentation review.
