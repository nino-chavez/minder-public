import Foundation

struct TravelInstantFact: Equatable, Sendable {
    let meaning: SourceFieldMeaning
    let value: Date
    let evidenceIDs: [SourceEvidenceID]
    let observedAt: Date
    let sourceVersions: [String]

    func isStale(at date: Date, after interval: TimeInterval) -> Bool {
        date.timeIntervalSince(observedAt) >= interval
    }
}
