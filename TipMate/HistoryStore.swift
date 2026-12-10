import Foundation

/// Local-only calculation history (UserDefaults + JSON). No server.
/// Free plan keeps the last 3 calculations; Pro keeps them all
/// (see `UnlockLimits.historyLimit`).
@MainActor
final class HistoryStore: ObservableObject {
    @Published private(set) var records: [HistoryRecord] = []

    private let storageKey = "tipmate.history.v1"
    /// Safety cap even for Pro, far above any realistic use.
    private let proCap = 500

    init() {
        load()
    }

    func add(_ record: HistoryRecord, isPro: Bool) {
        records.insert(record, at: 0)
        trim(isPro: isPro)
        save()
    }

    func delete(at offsets: IndexSet) {
        records.remove(atOffsets: offsets)
        save()
    }

    func clear() {
        records = []
        save()
    }

    /// Re-apply the free limit immediately after a refund / entitlement loss.
    func enforceLimit(isPro: Bool) {
        trim(isPro: isPro)
        save()
    }

    private func trim(isPro: Bool) {
        let limit = UnlockLimits.historyLimit(isPro: isPro) ?? proCap
        if records.count > limit {
            records = Array(records.prefix(limit))
        }
    }

    private func load() {
        guard let data = UserDefaults.standard.data(forKey: storageKey),
              let decoded = try? JSONDecoder().decode([HistoryRecord].self, from: data) else {
            records = []
            return
        }
        records = decoded
    }

    private func save() {
        guard let data = try? JSONEncoder().encode(records) else { return }
        UserDefaults.standard.set(data, forKey: storageKey)
    }
}
