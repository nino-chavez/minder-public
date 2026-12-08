import Foundation

struct ReviewedReadinessDuration: Equatable, Sendable {
    let meaning: SourceFieldMeaning
    let seconds: TimeInterval
    let evidence: FieldEvidence

    init?(evidence: FieldEvidence, expectedMeaning: SourceFieldMeaning) {
        guard evidence.meaning == expectedMeaning,
              evidence.kind == .reviewedValue || evidence.kind == .userSelectedRange,
              case let .durationSeconds(seconds) = evidence.value,
              seconds >= 0 else {
            return nil
        }

        meaning = expectedMeaning
        self.seconds = TimeInterval(seconds)
        self.evidence = evidence
    }
}
