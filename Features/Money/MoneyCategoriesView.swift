import SwiftData
import SwiftUI

struct MoneyCategoriesView: View {
    @Environment(\.modelContext) private var context
    @Query private var preferences: [MoneyCategory]
    @Query private var entries: [LedgerEntry]
    @State private var kind: LedgerKind = .expense
    @State private var original: String?
    @State private var name = ""
    @State private var edits = false
    @State private var error: LocalizedStringKey?

    var body: some View {
        List {
            Picker("Transaction type", selection: $kind) {
                Text("Expenses").tag(LedgerKind.expense)
                Text("Income").tag(LedgerKind.income)
            }
            Section("Available categories") {
                if active.isEmpty { Text("No categories yet").foregroundStyle(.secondary) }
                ForEach(active, id: \.self) { item in
                    HStack {
                        Text(item)
                        Spacer()
                        Menu {
                            Button("Rename") { begin(item) }
                            Button("Archive") { update(item, archived: true) }
                        } label: {
                            Label("Actions for \(item)", systemImage: "ellipsis.circle")
                                .labelStyle(.iconOnly)
                                .frame(minWidth: 44, minHeight: 44)
                        }
                    }
                }
            }
            if !archived.isEmpty {
                Section("Archived categories") {
                    ForEach(archived, id: \.self) { item in
                        HStack {
                            Text(item)
                            Spacer()
                            Button("Restore") { update(item, archived: false) }.buttonStyle(
                                .borderless)
                        }
                    }
                }
            }
        }
        .navigationTitle("Money categories")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    begin(nil)
                } label: {
                    Label("Add category", systemImage: "plus")
                }
            }
        }
        .alert(original == nil ? "New category" : "Rename category", isPresented: $edits) {
            TextField("Name", text: $name)
            Button("Cancel", role: .cancel) {}
            Button("Save", action: save)
        } message: {
            Text("Existing transactions keep their original category.")
        }
        .modifier(LedgerSaveAlert(error: $error))
    }

    private var active: [String] {
        MoneyCategory.names(kind: kind, entries: entries, preferences: preferences, archived: false)
    }

    private var archived: [String] {
        MoneyCategory.names(kind: kind, entries: entries, preferences: preferences, archived: true)
    }

    private func begin(_ item: String?) {
        original = item
        name = item ?? ""
        edits = true
    }

    private func save() {
        let renamed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !renamed.isEmpty else {
            error = "Enter a category name."
            return
        }
        let key = MoneyCategory.identity(renamed, kind: kind)
        if active.contains(where: {
            $0 != original && MoneyCategory.identity($0, kind: kind) == key
        }) {
            error = "This category already exists."
            return
        }
        do {
            if let original, MoneyCategory.identity(original, kind: kind) != key {
                try MoneyCategory.set(original, kind: kind, archived: true, in: context)
            }
            try MoneyCategory.set(renamed, kind: kind, archived: false, in: context)
            try LedgerDraft.commit(in: context)
        } catch {
            context.rollback()
            self.error = LedgerIssue.message(for: error)
        }
    }

    private func update(_ name: String, archived: Bool) {
        do {
            try MoneyCategory.set(name, kind: kind, archived: archived, in: context)
            try LedgerDraft.commit(in: context)
        } catch { self.error = LedgerIssue.message(for: error) }
    }
}
