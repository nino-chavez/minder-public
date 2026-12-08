import Foundation
import Testing
@testable import Minder

struct ManualTravelIntakeReviewTests {
    private let selectedDay = Date(timeIntervalSince1970: 1_777_334_400)

    @Test func manualFlightPreservesOnlyReviewedFieldsAndNeverGeneratesProviderLink() {
        let rawConfirmation = "Sensitive confirmation body that must not persist"
        let result = ManualTravelIntakeReview.prepare(
            selectedText: """
            \(rawConfirmation)
            United
            Flight UA 661
            ORD -> EWR
            Aug 26, 2026 9:00 AM - Aug 26, 2026 12:15 PM
            Confirmation: ABC123
            """,
            sourceURLText: "",
            selectedDay: selectedDay
        )

        guard case .ready(let review) = result else { Issue.record("Expected a reviewable flight"); return }
        #expect(review.draft.title == "UA 661 · ORD → EWR")
        #expect(review.draft.scheduleKind == .unscheduled)
        #expect(review.draft.start == nil)
        #expect(review.draft.end == nil)
        #expect(review.draft.notes.contains("Flight: UA 661"))
        #expect(review.draft.notes.contains("Confirmation: ABC123"))
        #expect(!review.draft.notes.joined(separator: "\n").contains(rawConfirmation))
        #expect(TravelIntakePresentation.savedSourceAction(in: review.draft.notes) == nil)
    }

    @Test func exactHTTPSURLIsPreservedButUnsafeURLStopsReview() {
        let text = "United\nFlight UA 661\nORD -> EWR\nAug 26, 2026 9:00 AM - Aug 26, 2026 12:15 PM"
        let ready = ManualTravelIntakeReview.prepare(
            selectedText: text,
            sourceURLText: "https://www.united.com/en/us/trip-details",
            selectedDay: selectedDay
        )

        guard case .ready(let review) = ready else { Issue.record("Expected an HTTPS source to be accepted"); return }
        #expect(TravelIntakePresentation.savedSourceAction(in: review.draft.notes)?.url.absoluteString == "https://www.united.com/en/us/trip-details")
        #expect(ManualTravelIntakeReview.prepare(
            selectedText: text,
            sourceURLText: "united://trip/ABC123",
            selectedDay: selectedDay
        ) == .invalidSourceURL)
        #expect(ManualTravelIntakeReview.prepare(
            selectedText: text,
            sourceURLText: "http://www.united.com/trip-details",
            selectedDay: selectedDay
        ) == .invalidSourceURL)
    }

    @Test func incompleteOrMultipleTravelSegmentsCannotEnterReview() {
        #expect(ManualTravelIntakeReview.prepare(
            selectedText: "United\nFlight UA 661",
            sourceURLText: "",
            selectedDay: selectedDay
        ) == .unsupported)
        #expect(ManualTravelIntakeReview.prepare(
            selectedText: "AA 4321 ORD -> EWR\nUA 661 ORD -> EWR",
            sourceURLText: "",
            selectedDay: selectedDay
        ) == .unsupported)
    }
}
