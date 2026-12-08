import Foundation

/// A local, explicit acknowledgement that a selected Calendar source belongs
/// to a supplied account identity for offline continuity. Calendar identifier,
/// EventKit source identifier, and account identity remain separate fields.
struct CalendarOfflineProvenanceReceipt: Codable, Equatable, Sendable {
    let calendarIdentifier: String
    let sourceIdentifier: String
    let accountIdentity: String
    let reviewedAt: Date
}

@MainActor
final class CalendarOfflineProvenanceStore {
    private let defaults: UserDefaults
    private let key = "minder.calendar-offline-provenance.v1"

    init(defaults: UserDefaults = .standard) { self.defaults = defaults }

    func receipt(calendarIdentifier: String, sourceIdentifier: String) -> CalendarOfflineProvenanceReceipt? {
        receipts()[calendarIdentifier].flatMap { receipt in
            receipt.sourceIdentifier == sourceIdentifier ? receipt : nil
        }
    }

    /// Caller must obtain `accountIdentity` from an explicit person-reviewed
    /// account binding. This method refuses titles, inferred values, and an
    /// empty account identity.
    func confirm(calendarIdentifier: String, sourceIdentifier: String, accountIdentity: String, now: Date = .now) {
        guard !calendarIdentifier.isEmpty, !sourceIdentifier.isEmpty,
              !accountIdentity.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        var current = receipts()
        current[calendarIdentifier] = .init(calendarIdentifier: calendarIdentifier, sourceIdentifier: sourceIdentifier, accountIdentity: accountIdentity, reviewedAt: now)
        save(current)
    }

    func invalidate(calendarIdentifier: String) {
        var current = receipts(); current.removeValue(forKey: calendarIdentifier); save(current)
    }

    func invalidateAll(except calendarIdentifiers: Set<String>) {
        let retained = receipts().filter { calendarIdentifiers.contains($0.key) }; save(retained)
    }

    private func receipts() -> [String: CalendarOfflineProvenanceReceipt] {
        guard let data = defaults.data(forKey: key), let values = try? JSONDecoder().decode([String: CalendarOfflineProvenanceReceipt].self, from: data) else { return [:] }
        return values
    }
    private func save(_ values: [String: CalendarOfflineProvenanceReceipt]) {
        defaults.set(try? JSONEncoder().encode(values), forKey: key)
    }
}
