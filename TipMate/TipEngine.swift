import Foundation

/// Which amount the tip percentage is applied to.
/// Fixes complaint #1 of the original app: there was no pre-tax subtotal
/// field, so tipping on the pre-tax amount (the accepted etiquette) was
/// impossible.
enum TipBasis: String, Codable, CaseIterable {
    case preTax
    case postTax
}

enum RoundingMode: String, Codable, CaseIterable {
    case none
    case up
    case down
    case nearest
}

enum RoundingTarget: String, Codable, CaseIterable {
    case total
    case perPerson
}

struct TipInputs: Codable, Equatable {
    var subtotal: Decimal = 0
    /// Used when `taxAmountOverride` is nil.
    var taxRatePercent: Decimal = 0
    /// When set, this exact tax amount is used instead of rate x subtotal.
    var taxAmountOverride: Decimal? = nil
    var tipRatePercent: Decimal = 18
    var tipBasis: TipBasis = .preTax
    var splitCount: Int = 1
    var roundingMode: RoundingMode = .none
    var roundingTarget: RoundingTarget = .total
    /// Japanese-style split: everyone else pays a whole-unit rounded-up
    /// share and one person (the organizer) absorbs the remainder.
    var japaneseSplit: Bool = false
}

struct TipResults: Equatable {
    var taxAmount: Decimal
    /// subtotal + tax
    var postTaxSubtotal: Decimal
    /// Adjusted after rounding so that subtotal + tax + tip == grandTotal.
    var tipAmount: Decimal
    var grandTotal: Decimal
    /// Fixes complaint #2: per-person tip is always shown next to the
    /// per-person total, not just the total.
    var perPersonTip: Decimal
    var perPersonTotal: Decimal
    /// Japanese-style split only: what each non-organizer pays.
    var guestAmount: Decimal? = nil
    /// Japanese-style split only: what the organizer pays (absorbs remainder).
    var organizerAmount: Decimal? = nil
}

/// Money helpers tied to the device locale's currency.
enum Money {
    static var currencyCode: String {
        Locale.current.currency?.identifier ?? "USD"
    }

    static var fractionDigits: Int {
        let formatter = NumberFormatter()
        formatter.numberStyle = .currency
        formatter.currencyCode = currencyCode
        return formatter.maximumFractionDigits
    }

    /// Round to the currency's minor unit (cents / yen).
    static func roundToMinor(_ value: Decimal) -> Decimal {
        var result = Decimal()
        var copy = value
        NSDecimalRound(&result, &copy, fractionDigits, .plain)
        return result
    }

    /// Round UP to the currency's minor unit (cents / yen).
    static func ceilToMinor(_ value: Decimal) -> Decimal {
        var result = Decimal()
        var copy = value
        NSDecimalRound(&result, &copy, fractionDigits, .up)
        return result
    }

    /// Round to a whole major unit (whole dollars / whole yen).
    /// Fixes complaint #3: the original app's round up/down buttons did
    /// nothing; these modes are applied for real in `TipEngine.compute`.
    static func roundToWhole(_ value: Decimal, mode: RoundingMode) -> Decimal {
        var result = Decimal()
        var copy = value
        switch mode {
        case .up:
            NSDecimalRound(&result, &copy, 0, .up)
        case .down:
            NSDecimalRound(&result, &copy, 0, .down)
        case .nearest, .none:
            NSDecimalRound(&result, &copy, 0, .plain)
        }
        return result
    }
}

enum TipEngine {
    static func compute(_ input: TipInputs) -> TipResults {
        let subtotal = max(input.subtotal, 0)
        let taxAmount: Decimal
        if let override = input.taxAmountOverride {
            taxAmount = Money.roundToMinor(max(override, 0))
        } else {
            taxAmount = Money.roundToMinor(subtotal * input.taxRatePercent / 100)
        }
        let postTax = subtotal + taxAmount
        let tipBase = input.tipBasis == .preTax ? subtotal : postTax
        var tip = Money.roundToMinor(tipBase * max(input.tipRatePercent, 0) / 100)
        var total = postTax + tip
        let count = max(input.splitCount, 1)

        if input.japaneseSplit {
            // The split itself handles the fraction, so the rounding
            // picker is ignored in this mode.
            let shares = japaneseShares(total: total, count: count)
            return TipResults(
                taxAmount: taxAmount,
                postTaxSubtotal: postTax,
                tipAmount: tip,
                grandTotal: total,
                perPersonTip: Money.roundToMinor(tip / Decimal(count)),
                perPersonTotal: Money.roundToMinor(total / Decimal(count)),
                guestAmount: shares.guest,
                organizerAmount: shares.organizer
            )
        }

        if input.roundingMode != .none {
            switch input.roundingTarget {
            case .total:
                var rounded = Money.roundToWhole(total, mode: input.roundingMode)
                // Rounding down must never push the total below the
                // pre-tip amount, or the tip would go negative.
                if rounded < postTax { rounded = postTax }
                tip += rounded - total
                total = rounded
            case .perPerson:
                let rawPerPerson = total / Decimal(count)
                var roundedPerPerson = Money.roundToWhole(rawPerPerson, mode: input.roundingMode)
                var newTotal = roundedPerPerson * Decimal(count)
                if newTotal < postTax {
                    // Floor the per-person share at the pre-tip amount
                    // divided evenly (rounded up to the minor unit),
                    // so the tip bottoms out at zero instead of negative.
                    roundedPerPerson = Money.ceilToMinor(postTax / Decimal(count))
                    newTotal = roundedPerPerson * Decimal(count)
                }
                total = newTotal
                tip = total - postTax
            }
        }

        return TipResults(
            taxAmount: taxAmount,
            postTaxSubtotal: postTax,
            tipAmount: tip,
            grandTotal: total,
            perPersonTip: Money.roundToMinor(tip / Decimal(count)),
            perPersonTotal: Money.roundToMinor(total / Decimal(count))
        )
    }

    /// Everyone except the organizer pays the per-person share rounded UP
    /// to a whole major unit; the organizer pays whatever is left, which
    /// absorbs the fraction. If rounding up would leave the organizer at
    /// or below zero (very small totals), guests pay the rounded-DOWN
    /// share instead and the organizer absorbs the extra.
    static func japaneseShares(total: Decimal, count: Int) -> (guest: Decimal, organizer: Decimal) {
        guard count > 1 else { return (guest: 0, organizer: total) }
        let base = total / Decimal(count)
        var guest = Money.roundToWhole(base, mode: .up)
        if guest * Decimal(count - 1) >= total {
            guest = Money.roundToWhole(base, mode: .down)
        }
        let organizer = total - guest * Decimal(count - 1)
        return (guest: guest, organizer: organizer)
    }
}

/// One saved calculation. Stored locally only (UserDefaults JSON).
struct HistoryRecord: Codable, Identifiable, Equatable {
    var id: UUID = UUID()
    var date: Date = Date()
    var currencyCode: String = Money.currencyCode
    var inputs: TipInputs
    var tipAmount: Decimal
    var grandTotal: Decimal
}
