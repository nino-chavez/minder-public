import Foundation

/// Read-only boundary from a configured source into bounded Trusted Day evidence.
/// Deliberately contains no mutation, permission-request, or navigation operation.
protocol TrustedDaySourceReading {
    var configuredScope: ConfiguredSourceScope { get }

    func readSource(at observedAt: Date) -> SourceAdapterReadResult
}

struct SourceAdapterReadResult: Equatable, Sendable {
    let snapshot: SourceSnapshot
    let evidence: [SourceEvidence]
}
