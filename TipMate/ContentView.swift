import SwiftUI

private enum TaxInputMode: String, CaseIterable {
    case rate
    case amount
}

/// Main calculator screen. Layout is original to TipMate; it exists to
/// fix three measured complaints about the abandoned original app:
/// (1) no pre-tax subtotal field, (2) no per-person tip amount,
/// (3) round up/down buttons that did nothing.
struct ContentView: View {
    @EnvironmentObject private var store: StoreManager
    @EnvironmentObject private var history: HistoryStore

    @State private var subtotalText = ""
    @State private var taxInputMode: TaxInputMode = .rate
    @State private var taxRateText = ""
    @State private var taxAmountText = ""
    @State private var tipRate: Decimal = 18
    @State private var customTipText = ""
    @State private var tipBasis: TipBasis = .preTax
    @State private var splitCount = 1
    @State private var roundingMode: RoundingMode = .none
    @State private var roundingTarget: RoundingTarget = .total
    @State private var japaneseSplit = false
    @State private var showPaywall = false
    @State private var showHistory = false
    @State private var showSaved = false

    /// Saved custom tip rates, comma-separated percents (Pro feature).
    @AppStorage("tipmate.customTipRates") private var customRatesRaw = ""

    private let presetTipRates: [Decimal] = [15, 18, 20, 22, 25]
    private let presetTaxRates: [Decimal] = [0, 5, 8, 10]

    private var savedCustomRates: [Decimal] {
        customRatesRaw.split(separator: ",").compactMap { Decimal(string: String($0)) }
    }

    private var inputs: TipInputs {
        TipInputs(
            subtotal: parseDecimal(subtotalText),
            taxRatePercent: parseDecimal(taxRateText),
            taxAmountOverride: (taxInputMode == .amount && !taxAmountText.isEmpty)
                ? parseDecimal(taxAmountText) : nil,
            tipRatePercent: tipRate,
            tipBasis: tipBasis,
            splitCount: splitCount,
            roundingMode: roundingMode,
            roundingTarget: roundingTarget,
            japaneseSplit: japaneseSplit
        )
    }

    private var results: TipResults { TipEngine.compute(inputs) }
    private var currencyCode: String { Money.currencyCode }
    private var subtotalValue: Decimal { parseDecimal(subtotalText) }

    private var isRateSavedOrPreset: Bool {
        presetTipRates.contains(tipRate) || savedCustomRates.contains(tipRate)
    }

    private var effectiveTaxRateText: String {
        guard subtotalValue > 0 else { return "0%" }
        let rate = results.taxAmount / subtotalValue * 100
        return String(format: "%.2f%%", NSDecimalNumber(decimal: rate).doubleValue)
    }

    var body: some View {
        NavigationStack {
            Form {
                billSection
                tipSection
                splitSection
                resultsSection
                saveSection
            }
            .navigationTitle("TipMate")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        showHistory = true
                    } label: {
                        Label("History", systemImage: "clock")
                    }
                }
                if !store.isPro {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("Unlock Pro") { showPaywall = true }
                    }
                }
            }
            .sheet(isPresented: $showHistory) {
                HistoryView(onSelect: load)
            }
            .sheet(isPresented: $showPaywall) {
                PaywallView()
            }
            .onChange(of: store.isPro) { _, isPro in
                history.enforceLimit(isPro: isPro)
                if !isPro { japaneseSplit = false }
            }
        }
    }

    // MARK: - Bill (complaint #1: pre-tax subtotal + tax separation)

    private var billSection: some View {
        Section("Bill") {
            LabeledContent("Subtotal (pre-tax)") {
                TextField("0", text: $subtotalText)
                    .keyboardType(.decimalPad)
                    .multilineTextAlignment(.trailing)
            }
            Picker("Tax Input", selection: $taxInputMode) {
                Text("Rate").tag(TaxInputMode.rate)
                Text("Amount").tag(TaxInputMode.amount)
            }
            .pickerStyle(.segmented)

            if taxInputMode == .rate {
                HStack {
                    Text("Tax Rate")
                    Spacer()
                    TextField("0", text: $taxRateText)
                        .keyboardType(.decimalPad)
                        .multilineTextAlignment(.trailing)
                        .frame(width: 80)
                    Text("%")
                        .foregroundStyle(.secondary)
                }
                rateChips(presetTaxRates, selected: parseDecimal(taxRateText)) { rate in
                    taxRateText = plain(rate)
                }
                LabeledContent("Tax Amount") {
                    Text(results.taxAmount, format: .currency(code: currencyCode))
                }
            } else {
                LabeledContent("Tax Amount") {
                    TextField("0", text: $taxAmountText)
                        .keyboardType(.decimalPad)
                        .multilineTextAlignment(.trailing)
                }
                LabeledContent("Effective Rate") {
                    Text(effectiveTaxRateText)
                }
            }

            Picker("Tip Basis", selection: $tipBasis) {
                Text("Pre-tax amount").tag(TipBasis.preTax)
                Text("Post-tax amount").tag(TipBasis.postTax)
            }
            .pickerStyle(.segmented)
        }
    }

    // MARK: - Tip

    private var tipSection: some View {
        Section("Tip") {
            rateChips(presetTipRates + savedCustomRates, selected: tipRate) { rate in
                tipRate = rate
                customTipText = ""
            }
            HStack {
                Text("Custom")
                Spacer()
                TextField("0", text: $customTipText)
                    .keyboardType(.decimalPad)
                    .multilineTextAlignment(.trailing)
                    .frame(width: 80)
                    .onChange(of: customTipText) { _, newValue in
                        let parsed = parseDecimal(newValue)
                        if parsed > 0 { tipRate = parsed }
                    }
                Text("%")
                    .foregroundStyle(.secondary)
                if !isRateSavedOrPreset {
                    Button {
                        saveCustomRate()
                    } label: {
                        HStack(spacing: 4) {
                            if !store.isPro {
                                Image(systemName: "lock.fill")
                                    .font(.caption)
                            }
                            Text("Save")
                        }
                    }
                }
            }
            LabeledContent("Tip") {
                Text(results.tipAmount, format: .currency(code: currencyCode))
            }
        }
    }

    // MARK: - Split (complaint #3: rounding that actually works)

    private var splitSection: some View {
        Section("Split") {
            Stepper(value: $splitCount, in: 1...30) {
                HStack {
                    Text("People")
                    Spacer()
                    Text("\(splitCount)")
                        .foregroundStyle(.secondary)
                }
            }
            Picker("Rounding", selection: $roundingMode) {
                Text("None").tag(RoundingMode.none)
                Text("Round Up").tag(RoundingMode.up)
                Text("Round Down").tag(RoundingMode.down)
                Text("Nearest").tag(RoundingMode.nearest)
            }
            .disabled(japaneseSplit)
            Picker("Apply Rounding To", selection: $roundingTarget) {
                Text("Total").tag(RoundingTarget.total)
                Text("Per Person").tag(RoundingTarget.perPerson)
            }
            .disabled(japaneseSplit)
            Toggle(isOn: $japaneseSplit) {
                HStack(spacing: 6) {
                    Text("Japanese-style split")
                    if !store.isPro {
                        Image(systemName: "lock.fill")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .onChange(of: japaneseSplit) { _, newValue in
                if newValue && !UnlockLimits.canUseJapaneseSplit(isPro: store.isPro) {
                    japaneseSplit = false
                    showPaywall = true
                }
            }
            if japaneseSplit {
                Text("One person (the organizer) covers the remainder. Rounding is handled by the Japanese-style split.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
    }

    // MARK: - Results (complaint #2: per-person tip next to per-person total)

    private var resultsSection: some View {
        Section("Results") {
            LabeledContent("Tax") {
                Text(results.taxAmount, format: .currency(code: currencyCode))
            }
            LabeledContent("Tip") {
                Text(results.tipAmount, format: .currency(code: currencyCode))
            }
            if japaneseSplit && splitCount > 1, let guest = results.guestAmount, let organizer = results.organizerAmount {
                LabeledContent("Each Guest Pays") {
                    Text(guest, format: .currency(code: currencyCode))
                }
                LabeledContent("Organizer Pays") {
                    Text(organizer, format: .currency(code: currencyCode))
                }
            } else {
                LabeledContent("Tip per Person") {
                    Text(results.perPersonTip, format: .currency(code: currencyCode))
                }
                LabeledContent("Total per Person") {
                    Text(results.perPersonTotal, format: .currency(code: currencyCode))
                }
            }
            HStack {
                Text("Total")
                    .font(.headline)
                Spacer()
                Text(results.grandTotal, format: .currency(code: currencyCode))
                    .font(.title3.bold())
            }
        }
    }

    private var saveSection: some View {
        Section {
            Button {
                saveToHistory()
            } label: {
                Label(showSaved ? "Saved" : "Save to History",
                      systemImage: showSaved ? "checkmark" : "square.and.arrow.down")
            }
            .disabled(subtotalValue <= 0)
        }
    }

    // MARK: - Helpers

    private func rateChips(_ rates: [Decimal], selected: Decimal, action: @escaping (Decimal) -> Void) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(rates, id: \.self) { rate in
                    Button {
                        action(rate)
                    } label: {
                        Text(percentLabel(rate))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(
                                selected == rate ? Color.accentColor : Color.secondary.opacity(0.15),
                                in: Capsule()
                            )
                            .foregroundStyle(selected == rate ? Color.white : Color.primary)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private func saveCustomRate() {
        guard UnlockLimits.canSaveCustomRate(isPro: store.isPro) else {
            showPaywall = true
            return
        }
        var rates = savedCustomRates
        guard !rates.contains(tipRate) else { return }
        rates.append(tipRate)
        customRatesRaw = rates.map(plain).joined(separator: ",")
    }

    private func saveToHistory() {
        let record = HistoryRecord(
            currencyCode: currencyCode,
            inputs: inputs,
            tipAmount: results.tipAmount,
            grandTotal: results.grandTotal
        )
        history.add(record, isPro: store.isPro)
        showSaved = true
        Task {
            try? await Task.sleep(for: .seconds(1.5))
            showSaved = false
        }
    }

    private func load(_ record: HistoryRecord) {
        let saved = record.inputs
        subtotalText = plain(saved.subtotal)
        taxInputMode = saved.taxAmountOverride != nil ? .amount : .rate
        taxRateText = plain(saved.taxRatePercent)
        taxAmountText = saved.taxAmountOverride.map(plain) ?? ""
        tipRate = saved.tipRatePercent
        customTipText = isRateSavedOrPreset ? "" : plain(saved.tipRatePercent)
        tipBasis = saved.tipBasis
        splitCount = saved.splitCount
        roundingMode = saved.roundingMode
        roundingTarget = saved.roundingTarget
        japaneseSplit = saved.japaneseSplit && store.isPro
    }

    private func parseDecimal(_ text: String) -> Decimal {
        let cleaned = text
            .trimmingCharacters(in: .whitespaces)
            .replacingOccurrences(of: ",", with: ".")
        return Decimal(string: cleaned) ?? 0
    }

    private func plain(_ value: Decimal) -> String {
        NSDecimalNumber(decimal: value).stringValue
    }

    private func percentLabel(_ value: Decimal) -> String {
        plain(value) + "%"
    }
}
