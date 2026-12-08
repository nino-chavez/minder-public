import Foundation

/// The editable values that can be lost when an unfinished Trip review closes.
struct TripReviewDraftState: Equatable {
    let title: String
    let destination: TripDestinationSelection
    let startWallTime: Date?
    let endWallTime: Date?
    let startTimeZoneIdentifier: String
    let endTimeZoneIdentifier: String

    func hasUnsavedChanges(comparedTo initial: Self) -> Bool {
        self != initial
    }
}
