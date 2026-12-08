import Foundation

/// Immutable refresh ledger for configured source snapshots. It has no provider,
/// EventKit, persistence, or mutation authority.
struct SourceRefreshLedger: Equatable, Sendable {
    let snapshots: [SourceSnapshot]

    init(results: [SourceAdapterReadResult]) throws {
        let snapshots = results.map(\.snapshot)
        let scopeIDs = snapshots.map(\.configuredScope.id)
        guard Set(scopeIDs).count == scopeIDs.count else {
            throw SourceRefreshLedgerError.duplicateConfiguredScope
        }
        self.snapshots = snapshots.sorted { $0.configuredScope.id.rawValue < $1.configuredScope.id.rawValue }
    }

    func snapshot(for scopeID: ConfiguredSourceScopeID) -> SourceSnapshot? {
        snapshots.first { $0.configuredScope.id == scopeID }
    }

    var allConfiguredSourcesCurrent: Bool {
        !snapshots.isEmpty && snapshots.allSatisfy {
            $0.permissionState == .authorized
                && $0.refreshState == .current
                && $0.completeness == .complete
                && $0.issueReason == nil
        }
    }

    var degradedScopeIDs: [ConfiguredSourceScopeID] {
        snapshots
            .filter { $0.refreshState != .current || $0.completeness != .complete || $0.permissionState != .authorized }
            .map(\.configuredScope.id)
    }
}

enum SourceRefreshLedgerError: Error, Equatable, Sendable {
    case duplicateConfiguredScope
}
