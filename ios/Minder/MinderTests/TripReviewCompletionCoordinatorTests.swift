import Foundation
import Testing
@testable import Minder

struct TripReviewCompletionCoordinatorTests {
    @Test func savedReceiptLocksFurtherSubmissionUntilTheReceiptIsClosed() {
        var coordinator = TripReviewCompletionCoordinator()
        let first = TripReviewSaveReceipt(
            tripID: UUID(uuidString: "AAAAAAAA-AAAA-AAAA-AAAA-AAAAAAAAAAAA")!,
            segmentID: UUID(uuidString: "BBBBBBBB-BBBB-BBBB-BBBB-BBBBBBBBBBBB")!,
            kind: .createdOrAppended
        )
        let second = TripReviewSaveReceipt(
            tripID: UUID(uuidString: "CCCCCCCC-CCCC-CCCC-CCCC-CCCCCCCCCCCC")!,
            segmentID: UUID(uuidString: "DDDDDDDD-DDDD-DDDD-DDDD-DDDDDDDDDDDD")!,
            kind: .acceptedUpdate
        )

        #expect(coordinator.canSubmit)
        #expect(!coordinator.canClose)
        let didRecordFirst = coordinator.record(first)
        #expect(didRecordFirst)
        #expect(!coordinator.canSubmit)
        #expect(coordinator.canClose)
        #expect(coordinator.receipt == first)
        let didRecordSecond = coordinator.record(second)
        #expect(!didRecordSecond)
        #expect(coordinator.receipt == first)
    }

    @Test func onlyChangedTripReviewFieldsNeedDiscardConfirmation() {
        let initial = TripReviewDraftState(
            title: "Chicago travel",
            destination: .newTrip,
            startWallTime: nil,
            endWallTime: nil,
            startTimeZoneIdentifier: "",
            endTimeZoneIdentifier: ""
        )

        #expect(!initial.hasUnsavedChanges(comparedTo: TripReviewDraftState(
            title: "Chicago travel",
            destination: .newTrip,
            startWallTime: nil,
            endWallTime: nil,
            startTimeZoneIdentifier: "",
            endTimeZoneIdentifier: ""
        )))
        #expect(TripReviewDraftState(
            title: "Chicago travel",
            destination: .newTrip,
            startWallTime: Date(timeIntervalSince1970: 1_800_000_000),
            endWallTime: nil,
            startTimeZoneIdentifier: "",
            endTimeZoneIdentifier: ""
        ).hasUnsavedChanges(comparedTo: initial))
    }
}
