import SwiftUI

struct PaywallView: View {
    @EnvironmentObject private var store: StoreManager
    @Environment(\.dismiss) private var dismiss

    private let features: [(icon: String, text: String)] = [
        ("clock.arrow.circlepath", String(localized: "Unlimited calculation history")),
        ("percent", String(localized: "Save your own custom tip rates")),
        ("person.2.fill", String(localized: "Japanese-style split (organizer covers the remainder)"))
    ]

    var body: some View {
        NavigationStack {
            List {
                Section {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("TipMate Pro")
                            .font(.title2.bold())
                        Text("One-time purchase. No subscription, ever.")
                            .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 4)
                }
                Section("Everything in Pro") {
                    ForEach(features, id: \.text) { feature in
                        Label(feature.text, systemImage: feature.icon)
                    }
                }
                Section {
                    Button {
                        Task { await store.purchase() }
                    } label: {
                        HStack {
                            Text("Unlock Pro")
                            Spacer()
                            Text(store.product?.displayPrice ?? "$9.99")
                                .bold()
                        }
                    }
                    Button("Restore Purchase") {
                        Task { await store.restorePurchases() }
                    }
                    if let message = store.purchaseMessage {
                        Text(message)
                            .font(.footnote)
                            .foregroundStyle(.red)
                    }
                }
                Section {
                    Text("Basic calculations and splitting stay free forever. Pro just removes the limits.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Pro")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                }
            }
            .onChange(of: store.isPro) { _, isPro in
                if isPro { dismiss() }
            }
        }
    }
}
