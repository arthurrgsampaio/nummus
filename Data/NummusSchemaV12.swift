import SwiftData

enum NummusSchemaV12: VersionedSchema {
    static var versionIdentifier: Schema.Version { Schema.Version(12, 0, 0) }

    static var models: [any PersistentModel.Type] {
        NummusSchemaV11.models + [
            ShiftPlanSnapshot.self, EmployerPayrollSchedule.self, PayrollPeriod.self,
            PayrollPeriodShift.self, PayrollPeriodReceipt.self, PayrollAdjustment.self,
            ExchangeQuote.self, FundTransfer.self, MoneyCategory.self,
        ]
    }
}
