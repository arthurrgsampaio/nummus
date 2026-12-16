import NummusCore
import SwiftUI

struct AvailableBalanceView: View {
    @Environment(\.locale) private var locale

    let balance: FundBalances.Snapshot
    var prominent = true

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Available balance")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .accessibilityAddTraits(.isHeader)
            Text(balance.unreserved.displayText(locale: locale))
                .font((prominent ? Font.largeTitle : .title2).weight(.bold).monospacedDigit())
                .accessibilityIdentifier("available-balance")
            AdaptiveMetricRow {
                Text("Reserved in funds")
            } value: {
                Text(balance.reserved.displayText(locale: locale))
            }
            .font(.subheadline)
            .foregroundStyle(.secondary)
            AdaptiveMetricRow {
                Text("Total balance")
            } value: {
                Text(balance.actual.displayText(locale: locale))
            }
            .font(.subheadline)
            .foregroundStyle(.secondary)
            .accessibilityIdentifier("total-balance")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

extension AccountKind {
    var title: LocalizedStringKey {
        switch self {
        case .bank: "Bank account"
        case .cash: "Cash"
        case .other: "Other account"
        }
    }
}

extension LedgerKind {
    var title: LocalizedStringKey {
        switch self {
        case .income: "Income"
        case .expense: "Expense"
        case .transfer: "Transfer"
        case .adjustment: "Balance adjustment"
        }
    }

    var symbol: String {
        switch self {
        case .income: "arrow.down.left"
        case .expense: "arrow.up.right"
        case .transfer: "arrow.left.arrow.right"
        case .adjustment: "plusminus"
        }
    }
}

extension LedgerIssue {
    static func message(for error: any Error) -> LocalizedStringKey {
        switch error {
        case LedgerIssue.nameRequired: "Enter an account name."
        case LedgerIssue.selectAccount: "Choose an account."
        case LedgerIssue.selectDestination: "Choose a different destination account."
        case LedgerIssue.invalidDate:
            "Choose a date on or after the account opening dates and no later than today."
        case LedgerIssue.invalidAmount:
            "Enter a valid amount using your decimal separator and no grouping separators."
        case LedgerIssue.reasonRequired: "Enter a reason for the balance adjustment."
        case LedgerIssue.alreadyReversed: "This transaction has already been reversed."
        case LedgerIssue.billPayment: "Manage this bill payment from Budget."
        case LedgerIssue.payrollPayment: "Manage this receipt from Work → Payroll."
        case LedgerIssue.fundTransfer: "Manage this transfer from Funds."
        case LedgerIssue.expectedIncomePayment: "Manage this receipt from Money → Expected income."
        case LedgerIssue.archivedAccount: "Restore the account or choose an active account."
        case LedgerIssue.accountHasHistory:
            "This account has transactions, bills, funds or expected income. Archive it to keep its history."
        case MoneyError.fractionalMinorUnits:
            "Enter an amount that fits the precision of the account currency."
        case MoneyError.amountOutOfRange:
            "This amount would put an account balance outside the supported range."
        default: "Your changes are still here. Try again."
        }
    }
}

struct LedgerSaveAlert: ViewModifier {
    @Binding var error: LocalizedStringKey?

    func body(content: Content) -> some View {
        content.alert(
            "Could not save changes",
            isPresented: Binding(
                get: { error != nil }, set: { if !$0 { error = nil } }
            )
        ) {
            Button("OK", role: .cancel) {}
        } message: {
            if let error { Text(error) }
        }
    }
}
