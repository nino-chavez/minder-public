import Foundation

/// Feature-gated, deterministic construction. It only validates supplied
/// values; it has no provider client, file access, or mutation path.
enum CommitmentLifecycleProjectionBuilder {
    static func make(
        featureEnabled: Bool,
        snapshot: CommitmentLifecycleSnapshot,
        authority: CommitmentLifecycleExactOccurrenceAuthority?,
        sourceSnapshot: SourceSnapshot,
        evidence: SourceEvidence,
        minderState: CommitmentLifecycleMinderState = .init(relationship: .none, reviewReceiptID: nil)
    ) throws -> CommitmentLifecycleProjection {
        guard featureEnabled else { return .disabled }
        guard let authority else { throw CommitmentLifecycleValidationError.runtimeUnavailable }
        try CommitmentLifecycleValidator.validate(snapshot, authority: authority, sourceSnapshot: sourceSnapshot, evidence: evidence)
        return .ready(snapshot: snapshot, minderState: minderState)
    }
}
