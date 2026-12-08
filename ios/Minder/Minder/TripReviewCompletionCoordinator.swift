import Foundation

/// The durable result of one reviewed Trip submission. The receipt contains
/// only saved identities, so the UI can confirm the exact write without
/// retaining source prose or guessing which item changed.
struct TripReviewSaveReceipt: Equatable, Identifiable {
    enum Kind: Equatable {
        case createdOrAppended
        case acceptedUpdate
    }

    let tripID: UUID
    let segmentID: UUID
    let kind: Kind

    var id: UUID { segmentID }
}

/// Keeps Trip review in a saved state until the person explicitly closes the
/// receipt. This stops a committed write from leaving the save control active
/// during nested-sheet dismissal.
struct TripReviewCompletionCoordinator: Equatable {
    private(set) var receipt: TripReviewSaveReceipt?

    var canSubmit: Bool { receipt == nil }
    var canClose: Bool { receipt != nil }

    mutating func record(_ receipt: TripReviewSaveReceipt) -> Bool {
        guard self.receipt == nil else { return false }
        self.receipt = receipt
        return true
    }
}
