# Nummus — Design specification

**Status:** Native layout and palette specification. The PNGs are static reference mockups from the original planning. Real-device validation of the current colors and layout is pending. Product behavior is defined in `REQUIREMENTS.md`.

## Identity

Nummus — *Your time. Your money. Your future.*

Use neutral surfaces with cobalt for interaction, teal for received income, and amber and red for attention and errors. Keep monetary typography prominent and controls native. The geometric N uses angled terminals on a charcoal background. The original coin icon and green references document the initial design. The active palette is defined below and in the design tokens.

## Source of truth and handoff

- [Screen index](design/references/INDEX.md) — 29 screens, each in dark and light mode.
- [Offline HTML gallery](design/source/gallery.html) — self-contained visual reference, not a PWA or source code for the iOS app.
- [Design tokens](design/tokens.json) — suggested semantic tokens for the SwiftUI DesignSystem.
- Use the individual PNG as a composition reference when implementing each feature. Do not embed screenshots in the app or implement the HTML in a WebView.
- Screens show separate illustrative scenarios, not a single consistent financial database. Names, payment dates, tax estimates, rates and balances must **not** be hardcoded into production. The application initially has no accounts, employers or transactions.
- Adapt to the real iPhone, Dynamic Type, safe areas, orientation and native controls; screen captures show one fixed 393 × 852 point viewport (786 × 1704 px at 2x). Below-fold content is allowed. The illustrations are not exhaustive coverage of every interaction or state.
- Where visual mockups and approved business requirements differ, preserve the requirements, adjust the view, and document the decision. Do not silently add functionality or alter the frozen v1.0 scope.

## Semantic color system

| Role | Dark | Light |
|---|---|---|
| Background | `#111216` | `#F5F6F8` |
| Surface | `#1C1E24` | `#FFFFFF` |
| Elevated surface | `#292929` | `#EBEBEB` |
| Primary accent | `#A6B6FF` | `#2447CD` |
| Tinted accent surface | `#252F54` | `#E9EDFF` |
| Filled control | `#4D68EF` | `#2447CD` |
| Primary button foreground | `#FFFFFF` | `#FFFFFF` |
| Primary text | `#F4F5F8` | `#181A21` |
| Secondary text | `#B9BFCC` | `#545B69` |
| Divider | `#3A3A3A` | `#D5D5D5` |
| Negative / error | `#FF9D9D` | `#A5282F` |
| Warning | `#FFBD70` | `#624116` |
| Warning surface | `#3D2D1E` | `#FFF1DD` |
| Error surface | `#492526` | `#FCE5E5` |
| Information | `#69CFE9` | `#065A75` |
| Positive | `#77D5AF` | `#067052` |
| Violet swatch | `#D6A9FF` | `#713C9B` |
| Progress track | `#414141` | `#DCDCDC` |

Cobalt text and icons use an adaptive foreground. Filled controls use a separate cobalt with white foreground and native switch states. Notification preferences retain the native switch thumb position, neutral inactive track and VoiceOver state. Employer, account and fund colors share 24 presets and validated six-digit HEX colors. Existing identifiers retain their selections. The picker previews the accessible display color and keeps the full palette under disclosure. Pair status colors with text or symbols. Aim for 4.5:1 for text and 3:1 for control boundaries against their adjacent surfaces. Verify Increase Contrast and Differentiate Without Color on the device.

Use light/dark semantic colors through asset catalog or adaptive `Color` definitions. Do not hardcode hex values in feature views. Verify accessible contrast in the actual app, especially for custom employer colors, symbols, and secondary text. Never communicate an error or conflict through color alone; pair with text and a symbol. Employer colors are user-selectable; the rose and gold examples are not default employer assignments.

Platform guidance: [Color](https://developer.apple.com/design/human-interface-guidelines/color), [Toggles](https://developer.apple.com/design/human-interface-guidelines/toggles), [Testing system accessibility features](https://developer.apple.com/documentation/accessibility/testing-system-accessibility-features-in-your-app).

## Typography and layout

Use native SF Pro via SwiftUI system fonts (`.font(.largeTitle)`, `.title2`, `.headline`, `.body`, `.caption`) and native SF Symbols. Prefer native text styles and Dynamic Type, not fixed point sizes everywhere. The reference scale is approximately: 40 pt hero balances, 28 pt page title, 21–29 pt secondary financial amounts, 15–17 pt section labels/body, 12–13 pt metadata. Use `.monospacedDigit()` for time and amounts where alignment helps. The mockups were generated with substitute system typography and vector icons; reproduce the design with native SF Pro/SF Symbols, not imported icon images.

Spacing scale: 4, 8, 12, 16, 24, 32 pt. Main horizontal inset: 20 pt. Cards: 16–20 pt radius, 12–16 pt padding. Controls: 12–14 pt radius. Aim for 44 × 44 pt minimum tappable areas (including icons and calendar days) and respect accessibility settings. Use scrollable content when needed; never reduce text or clip the interface just to fit the reference frame. Sheets keep a clear primary action reachable with keyboard and safe-area handling. Use native tab/navigation semantics, sheets, date/time pickers, toggles, keyboard behaviors, and subtle optional haptics. Keep motion restrained and respect Reduce Motion.

## Navigation

Lead each tab with the information needed for its frequent task. Use native navigation for reading a detail and a focused sheet for editing. A bottom action bar uses written action names and stacks its buttons at accessibility text sizes. Keep reporting, history and advanced configuration near the records they describe.

| Area | First view | Direct actions |
|---|---|---|
| Home | Available balance, upcoming events, then posted activity | Open the financial calendar or Budget, and check reminders from the toolbar |
| Work | Calendar and selected day's shifts | Add the first employer or a shift, select a shift to edit it, and open Payroll from the toolbar |
| Money | Primary currency, recent transactions and accounts | Add income or expenses directly. Open reports from the toolbar. |
| Budget | Bills due, forecast chart and planning | Add a bill from the bottom action bar. Open the financial calendar from the same tab. |
| Funds | Reserved total and goal progress | Add to a fund directly from its card or create a goal from the bottom action bar |
| Settings | Notifications, appearance, language and data | Change theme and reporting currency with native menus. Open diagnostics under Advanced settings. |

Transaction forms begin with amount, account and date. Details expand on demand when creating a record. Shift forms begin with employer and times, and the summary shows the automatic break. Existing shift status and the action to record actual hours remain directly visible when editing.

Use the platform guidance for [tab bars](https://developer.apple.com/design/human-interface-guidelines/tab-bars) and [charts](https://developer.apple.com/design/human-interface-guidelines/charts).

Five primary tabs: **Home, Work, Money, Budget, Funds**. Settings is accessible from Home. Quick actions should also be reachable from relevant tabs without adding a sixth tab or obscuring native navigation. Quick actions include Add shift, Add income, Add expense, Transfer money, Confirm payment, Add to fund. Provide a clear path to actions in each module without creating an additional main tab. Secondary screens use native push or sheet navigation, with a proper back or dismiss action. The mock navigation is illustrative; do not show redundant root tabs on modal forms. Use a consistent native tab bar and actual iOS status/home indicator rather than recreating system chrome.

## Screen-specific composition

| Screen IDs | Key visual requirements |
|---|---|
| 01, 25, 29 | Home: prominent available balance, smaller reserved and total values, current-month posted income and spending, an upcoming preview and labeled shortcuts to accounts, the financial calendar and cash flow. Keep month navigation and scenarios in Budget. The empty state offers account setup. |
| 02–06 | Work: compact monthly calendar with filled working days, shift glyphs and an outlined selected day, shift cards, clear gap between shifts; simple form with employer/date/start/end and automatic totals. Two employers same day = non-blocking notice; actual overlap = explicit conflict. Overnight state visible. No weekly-hours-limit warnings. |
| 07–09 | Payroll: expected vs received, date cards, weekly/monthly context, per-period editable cutoff/payday, confirmation and signed adjustments. Show partial versus final status and unexplained amount; detailed payslip fields optional. |
| 10–14 | Money: available balances lead the summary and account detail, with total and reserved amounts below. Keep recent transactions in view and place their filters in one disclosure. Group account creation and transaction actions in one menu. Preserve amount-first forms and actual transfer amounts. |
| 15–16 | Bills: remaining/paid totals, due date, manual/direct debit label and optional reminder. Configure per-bill frequency, lead time, reminder time and follow-up. Confirming payment is distinct from assuming a direct debit has happened. |
| 17–18 | Budget: savings and lifestyle simulation controls, monthly surplus/deficit and projected free balance. Cash-flow chart with zero line, negative segments and shortfall date. Real transactions and simulations remain separate. |
| 19–21 | Funds: progress cards, currency-specific goal, manual deposit/withdrawal and movement history; never infer a contribution or double-count existing money. |
| 22–23, 27–28 | Settings: native controls for theme, reporting currency, FX refresh, backups, Face ID and notifications. Show cached/stale rates and date. iOS controls actual notification rendering. |
| 24 | Quick actions: small grid of common actions, consistent symbols and concise names. |
| 26 | Income analysis: actual vs expected totals, positive additions and unexpected deductions, explained/unknown differences with text labels and chart accessibility. |

## Integrated history and planning

Home exposes notification preferences in the toolbar and shows a compact current-month income and spending chart alongside the posted amounts. Budget leads with a labeled projection chart and bills. Monthly plans and scenarios stay under Planning tools. Money reports are directly visible on the Money tab. Monetary rows on compact screens or at larger text sizes can stack their labels above their values.

Tinted working days show up to two employer-colored shapes with an overflow count. The monthly legend pairs the shapes and colors with employer names, and VoiceOver reads the day?s employers. An underline marks today and an outline marks the selected day. The day agenda leads with employer, time and status. Earnings by payday and hours are separate disclosures. Money tools, historical skipped bills and aggregate fund reserves are secondary disclosures. Settings puts the reset beside local backup and restore.

Work shows a first/second occurrence choice only for repeated local shift times and a nonblocking travel warning when configured. The normal shift form keeps its two native date and time controls. Payroll history opens from Work history using the selected interval and employer. Money reports keep reserve and wealth summaries alongside actual activity. Budget places monthly assumptions in a disclosure and groups recurring schedule actions in one menu.

Home gives financial shortcuts a bordered treatment and a chevron. Compared with reference 01, the overview summarizes the existing ledger in its displayed currency, while interactive projections stay in Budget. Recorded spending includes transfer fees. Opening balances, transfers and expected receipts are excluded from income. Keep next-payday headroom below the posted balance. The financial calendar groups entries and expenses by day, with details opening from labeled rows. Budget places scenarios in Planning tools. Funds opens payday contributions from goal detail. Money reports place comparisons in a disclosure. Weekly backup lives inside Backup and restore.

## Reusable SwiftUI components

Start small and extract only when reuse becomes concrete. Suggested naming: `NummusTheme`, `MetricCard`, `MoneyText`, `SectionHeader`, `AccountRow`, `TransactionRow`, `PaymentRow`, `ShiftRow`, `FundProgressCard`, `FormField`, `PrimaryButton`, `StatusLabel`, `EmptyStateView`, `QuickActionSheet`, `CashFlowChart`.

Use Swift Charts for actual charts; provide a useful accessible text summary (e.g. lowest projected balance and date). Use native pickers, `NavigationStack`, `TabView`, sheets, `Form` or grouped layout where appropriate; retain the clean visual direction. Avoid over-abstraction. Use `#Preview` with synthetic fixtures only, and real-device verification for appearance and behavior.

## Sprint 0 screen

The infrastructure screen uses the current Nummus mark and the vertical hierarchy of reference 25. One counter card and an opt-in notification action take the place of account and employer onboarding. The infrastructure screen remains available in Settings > Diagnostics. It uses the same native mark and appearance as Home. The Home Screen icon uses the same monogram in a dedicated catalog with near-black standard and dark variants. iOS supplies the icon mask. Review the rendered layout and icon on a device.

## Foundation navigation

The first Foundation slice uses a native tab bar and starts Home in its empty state. Accounts and employer onboarding actions appear when their forms are available. The other tabs display their own empty states until a feature is available. Settings follows reference 22 with working appearance and reporting currency pickers. Review both themes and the navigation stack before adding more controls. Home and the tab bar render immediately. For screens that load records, retain the navigation and show a skeleton only in the loading regions. Use a concise accessible loading status, and replace the skeleton with the real content, empty state or error when the load finishes.

## Employer registration

Work opens on the calendar. Its Employers destination follows reference 03. The native form follows reference 04 with name, color, icon, hourly rate, currency, and an effective date. Payroll frequency, cutoffs, deductions and breaks will get controls in their own slices. Employer rows open a detail screen with profile editing, dated pay history, and archive and restore actions. The form shows labeled, individually colored swatches with a visible and accessible selection. The list shows the latest rate effective today. If only future terms exist, it labels the first upcoming rate. Effective dates remain in pay history.

The archive and restore actions ask for confirmation, then return to the employer list. Archived employers have a visible status in their detail view.

## Work calendar and shift entry

The native calendar follows references 02, 05 and 06. It fills working days, shows an accessible shift count, and places the selected day's shifts directly below. A shift appears on each date it touches. The native form uses two date-and-time pickers, a labeled break section with paid and unpaid overrides, duration, paid time, and an estimated gross amount when pay terms apply. Weekly scheduled and completed paid time appear separately and include the portion of a shift inside the selected week. The weekly summary offers a confirmed copy to the next week. Employer break settings show editable default unpaid thresholds. The weekly view shows elapsed duration alongside paid time and labels the unpaid break deduction. The shift form shows estimated net when a deduction percentage is saved with the applied pay terms. Editing a shift offers deletion with confirmation. Week and month payment totals appear under Earnings by payday. Cross-cutoff shifts can be assigned explicitly in the pay-period editor. Overlap warnings use text, identify the affected employer and let the user correct the times or explicitly confirm the overlap.

## Money ledger

Money follows references 10–14 with prominent per-currency balances, native account and amount-first entry forms, and a transaction history. A bank, cash or wallet symbol follows the account type. Account details show the opening balance and each signed movement in that account. The opening date marks the start of the account balance. Transfers accept actual received and sent amounts in both currencies when they differ and keep fees separate. Reserved balances, recurring expenses and consolidated FX totals will appear when their underlying flows are available.

## Bills and monthly forecast

Budget follows references 15–17 with monthly outstanding and confirmed bill totals, per-account forecasts, and distinct overdue, paid and skipped sections. Recurring bills use the configured date anchor. Direct debit stays in the forecast until the user confirms the actual amount and account. The forecast covers recorded bills. Reminder controls and broader monthly spending plans are pending.

## Payroll receipts

Work includes a Payroll list, with confirmed totals per currency, a payslip draft form, and linked or posted receipt confirmation. The native screens use references 07 and 09 for amount hierarchy and status. Expected net is optional and user-entered. Actual PAYE, USC, PRSI and other deductions are separate fields. Payroll adds a reviewed pay-period flow based on references 07–09. The period editor gives boundary-crossing shifts a separate label and asks the user to select them explicitly. The detail screen shows forecasts and actual receipt amounts, with gross-only and net explanations labeled separately. Shift editing keeps the original planned interval visible after completion.

## Bill management

References 15, 16 and 28 inform the optional reminder indicator and reminder form. Reminder previews use generic manual-payment or direct-debit text to keep financial details private. The cash-flow screen follows reference 18 with an account picker, projected month-end balance, shortfall date, daily chart and included events. Dated expected income and remaining variable-spending targets can be included explicitly. Forecast assumptions are visible with the chart. The Money report follows reference 26 with actual income and expense summaries and breakdown bars. It labels posted activity separately from forecasts and uses the native file export sheet.

## Data and exchange rates

Settings follows references 22 and 27 with local backup, privacy and exchange-rate screens. Recovery requires a file preview and explicit confirmation. Converted balances are labeled as estimates and missing rates leave original amounts visible.

## Funds and Home overview

Funds follows references 19–21 with native goal cards, linked account details, and manual deposit and withdrawal forms. Home retains the balance-first composition from reference 01. The main figure uses posted balances after fund reservations. Total and reserved values are secondary, and other currencies and exchange-rate estimates open on demand. A short list shows the next relevant bills, receipts and shift. The cash-flow shortcut opens the current month in Budget. Budget owns month navigation, optional scenarios and account-level headroom using posted balances and unpaid bills. Work retains shift, employer and payroll management. Funds retains manual savings movements and goal history.

Money adds an Archived accounts section and groups date filters with transaction filters. Budget exposes the monthly planner from reference 17 as a native detail screen for essential spending, discretionary spending and savings. Bill totals and the bill forecast remain visible at the month level. The planner uses actual classified expenses and signed manual fund movements for progress.

## State and accessibility checklist

For each view implement relevant empty, populated, loading, offline, unavailable, error, and confirmation states. In financial contexts distinguish actual from estimated with words, not just colors. Unavailable exchange rates must be explicitly identified. Do not display fabricated totals. Forms offer clear validation and preserve unsaved input where appropriate. Test large accessibility text sizes, VoiceOver order/labels, contrast, keyboard interactions, Reduce Motion and both themes. Every critical action must have clear feedback; destructive actions need confirmation as appropriate.

## Review process

1. Read `AGENTS.md`, `REQUIREMENTS.md`, `ARCHITECTURE.md`, and this file before implementing UI.
2. Implement only the milestone in `ROADMAP.md`; Sprint 0 establishes the minimal app and visual foundation, not every screen.
3. Use the corresponding image in `design/references/{dark,light}/` as a reference.
4. Review native screenshots on simulator/real device when available. Compare composition, hierarchy, colors and accessibility, rather than demanding pixel-perfect reproduction of HTML mockups.
5. Update this document and relevant reference assets only after an approved design change. Keep the README concise; link to DESIGN.md instead of duplicating it.
