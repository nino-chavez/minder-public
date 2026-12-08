import Foundation

/// Exact local-snapshot recovery command. It cannot refer to or restore a
/// provider record, and a failed attempt leaves the caller's Undo available.
struct IntelligenceReviewUndoCommand: Equatable {
    let receiptID: UUID
    let localEffectID: UUID
    let target: IntelligenceReviewTarget
    let expectedCurrentVersion: Int
    let evidenceSignature: String
}
