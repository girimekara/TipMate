import SwiftUI

/// Saved calculations, newest first. Tapping a row reloads every input
/// so the calculation can be reviewed or adjusted.
struct HistoryView: View {
    @EnvironmentObject private var history: HistoryStore
    @EnvironmentObject private var store: StoreManager
    @Environment(\.dismiss) private var dismiss
    @State private var showPaywall = false

    let onSelect: (HistoryRecord) -> Void

    var body: some View {
        NavigationStack {
            Group {
                if history.records.isEmpty {
                    ContentUnavailableView(
                        "No calculations yet",
                        systemImage: "clock",
                        description: Text("Your saved calculations will appear here.")
                    )
                } else {
                    List {
                        Section {
                            ForEach(history.records) { record in
                                Button {
                                    onSelect(record)
                                    dismiss()
                                } label: {
                                    recordRow(record)
                                }
                                .buttonStyle(.plain)
                            }
                            .onDelete { history.delete(at: $0) }
                        }
                        if !store.isPro {
                            Section {
                                Button {
                                    showPaywall = true
                                } label: {
                                    Label("Unlock Pro", systemImage: "lock.fill")
                                }
                                Text("Free plan keeps your last 3 calculations.")
                                    .font(.footnote)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }
            .navigationTitle("History")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                }
            }
            .sheet(isPresented: $showPaywall) {
                PaywallView()
            }
        }
    }

    private func recordRow(_ record: HistoryRecord) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(record.grandTotal, format: .currency(code: record.currencyCode))
                    .font(.headline)
                Spacer()
                Text(record.date, format: .dateTime.month().day().hour().minute())
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            HStack(spacing: 6) {
                Text(record.inputs.subtotal, format: .currency(code: record.currencyCode))
                Text("·")
                Text("Tip")
                Text(percentLabel(record.inputs.tipRatePercent))
                Text("·")
                Text("\(record.inputs.splitCount)")
                Text("People")
            }
            .font(.caption)
            .foregroundStyle(.secondary)
        }
    }

    private func percentLabel(_ value: Decimal) -> String {
        NSDecimalNumber(decimal: value).stringValue + "%"
    }
}
