import Foundation

/// A source-bound, read-only task card. The only permitted follow-up is
/// source inspection; it carries no provider handle or completion action.
struct TrustedTaskTodayCard: Equatable, Sendable {
    enum Timing: Equatable, Sendable {
        case scheduled(TaskScheduledBlock)
        case meeting(Date)
        case due(Date)
        case unscheduled

        var entersTimeline: Bool {
            switch self {
            case .scheduled, .meeting: true
            case .due, .unscheduled: false
            }
        }
    }

    let stableID: String
    let title: String
    let sourceName: String
    let configuredSourceScopeID: ConfiguredSourceScopeID
    let occurrenceIdentity: OpaqueOccurrenceIdentity
    let evidenceID: SourceEvidenceID
    let recordKind: SourceRecordKind
    let timing: Timing
    let assigneeLabel: String?
    let providerStatus: String

    var sortDate: Date {
        switch timing {
        case let .scheduled(block): block.start
        case let .meeting(start): start
        case .due, .unscheduled: .distantFuture
        }
    }

    var end: Date? {
        if case let .scheduled(block) = timing { return block.end }
        return nil
    }

    var permitsSourceInspection: Bool { true }
    var permitsMutation: Bool { false }
}
