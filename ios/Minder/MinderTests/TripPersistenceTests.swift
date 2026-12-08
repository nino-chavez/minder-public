import Foundation
import SwiftData
import Testing
@testable import Minder

@MainActor
struct TripPersistenceTests {
    private let receivedAt = Date(timeIntervalSince1970: 1_777_334_400)
    private let start = Date(timeIntervalSince1970: 1_777_420_800)

    @Test func reviewedCreateRelaunchesWithoutRawInput() throws {
        let container = try makeContainer()
        let context = ModelContext(container)
        let raw = "Do not retain this confirmation body\nUnited\nFlight UA 661\nORD -> EWR"
        let draft = try flightDraft(raw: raw)
        let ids = fixedIDs(100)

        let result = try TripReviewSubmission.submit(
            draft,
            destination: .newTrip,
            in: context,
            ids: ids,
            now: receivedAt
        )
        #expect(result == .saved(tripID: ids.tripID, segmentID: ids.segmentID))

        let relaunched = ModelContext(container)
        let trip = try #require(try TripStore.trip(id: ids.tripID, in: relaunched))
        let segment = try #require(try TripStore.segment(id: ids.segmentID, in: relaunched))
        let source = try #require(try TripStore.latestExactSourceReference(for: segment, in: relaunched))
        #expect(trip.segmentIDs == [ids.segmentID])
        #expect(source.inputFingerprint == TripTravelSourceReference.fingerprint(for: raw))
        #expect(source.exactSharedHTTPSURL?.absoluteString == "https://www.united.com/trip/one")
        #expect(!source.inputFingerprint.contains(raw))
        #expect(!source.retainedEvidenceFields.contains { $0.localizedCaseInsensitiveContains("confirmation") })
    }

    @Test func exactSelectedTripReceivesOutboundLodgingAndReturnWithoutTitleMatching() throws {
        let context = try makeContext()
        let outboundIDs = fixedIDs(110)
        _ = try TripReviewSubmission.submit(
            try flightDraft(),
            destination: .newTrip,
            in: context,
            ids: outboundIDs,
            now: receivedAt
        )
        let sameTitleOtherTrip = Trip(
            id: uuid(119),
            title: "Chicago to Newark",
            createdAt: receivedAt,
            updatedAt: receivedAt
        )
        context.insert(sameTitleOtherTrip)
        try context.save()

        let lodgingIDs = fixedIDs(120)
        let lodgingResult = try TripReviewSubmission.submit(
            try lodgingDraft(),
            destination: .existingTrip(outboundIDs.tripID),
            in: context,
            ids: lodgingIDs,
            now: receivedAt.addingTimeInterval(60)
        )
        #expect(lodgingResult == .saved(tripID: outboundIDs.tripID, segmentID: lodgingIDs.segmentID))

        let returnIDs = fixedIDs(130)
        let returnResult = try TripReviewSubmission.submit(
            try flightDraft(
                raw: "United\nFlight UA 662\nEWR -> ORD",
                number: "UA 662",
                origin: "EWR",
                destination: "ORD",
                instantOffset: 4 * 86_400,
                reviewedStart: "2026-08-30 18:00",
                reviewedEnd: "2026-08-30 20:00",
                sourceURL: "https://www.united.com/trip/return"
            ),
            destination: .existingTrip(outboundIDs.tripID),
            in: context,
            ids: returnIDs,
            now: receivedAt.addingTimeInterval(120)
        )
        #expect(returnResult == .saved(tripID: outboundIDs.tripID, segmentID: returnIDs.segmentID))

        let selectedTrip = try #require(try TripStore.trip(id: outboundIDs.tripID, in: context))
        let otherTrip = try #require(try TripStore.trip(id: sameTitleOtherTrip.id, in: context))
        #expect(try TripStore.segments(for: selectedTrip, in: context).map(\.id) == [outboundIDs.segmentID, lodgingIDs.segmentID, returnIDs.segmentID])
        #expect(try TripStore.segments(for: otherTrip, in: context).isEmpty)
    }

    @Test func laterSameFlightIsDistinctBecauseOccurrenceDateAndWindowAreInIdentity() throws {
        let context = try makeContext()
        let first = try TripStore.createTrip(try flightDraft(), in: context, ids: fixedIDs(140), now: receivedAt)
        let trip = try #require(try TripStore.trip(id: first.tripID, in: context))
        let later = try flightDraft(
            instantOffset: 7 * 86_400,
            reviewedStart: "2026-09-02 09:00",
            reviewedEnd: "2026-09-02 12:00"
        )

        #expect(later.dedupeIdentity != first.dedupeIdentity)
        #expect(later.updateMatchIdentity != first.updateMatchIdentity)
        let result = try TripReviewSubmission.submit(
            later,
            destination: .existingTrip(trip.id),
            in: context,
            ids: fixedIDs(150),
            now: receivedAt.addingTimeInterval(60)
        )
        guard case .saved(let tripID, _) = result else {
            Issue.record("Expected a distinct later occurrence")
            return
        }
        #expect(tripID == trip.id)
        #expect(try TripStore.segments(for: trip, in: context).count == 2)
    }

    @Test func sameFlightFromDifferentProvidersBecomesOneReviewedSegmentWithBothSources() throws {
        let context = try makeContext()
        let united = try providerFlightDraft(.united, fingerprintText: "United source")
        let existing = try TripStore.createTrip(united, in: context, ids: fixedIDs(155), now: receivedAt)
        let navan = try providerFlightDraft(.navan, fingerprintText: "Navan source")

        #expect(united.dedupeIdentity == navan.dedupeIdentity)
        guard case .update(let proposal) = try TripStore.review(
            navan,
            targetTripID: existing.tripID,
            in: context
        ) else {
            Issue.record("Expected a source-provider review instead of a second segment")
            return
        }
        #expect(proposal.changes.map(\.field) == ["source provider"])

        let updated = try TripStore.accept(
            proposal,
            with: navan,
            in: context,
            sourceReferenceID: uuid(159),
            now: receivedAt.addingTimeInterval(60)
        )
        let trip = try #require(try TripStore.trip(id: updated.tripID, in: context))
        #expect(try TripStore.segments(for: trip, in: context).count == 1)
        #expect(try TripStore.sourceReferences(for: updated, in: context).map(\.provider) == [.united, .navan])
    }

    @Test func rejectedUpdateIsDurableRevokedAndPrivacyMinimizedAcrossRelaunch() throws {
        let container = try makeContainer()
        let context = ModelContext(container)
        let initial = try flightDraft()
        let existing = try TripStore.createTrip(initial, in: context, ids: fixedIDs(160), now: receivedAt)
        let changed = try flightDraft(
            instantOffset: 3_600,
            reviewedStart: "2026-08-26 10:00",
            reviewedEnd: "2026-08-26 13:00"
        )
        guard case .update(let proposal) = try TripStore.review(changed, targetTripID: existing.tripID, in: context) else {
            Issue.record("Expected explicit update review")
            return
        }

        let rejected = try TripStore.reject(proposal, in: context, now: receivedAt.addingTimeInterval(60))
        #expect(rejected.decision == .rejected)
        #expect(rejected.resultSegmentVersion == nil)
        #expect(try TripStore.sourceReferences(for: existing, in: context).count == 1)
        #expect(existing.startInstant == initial.startInstant)

        let relaunched = ModelContext(container)
        guard case .rejectedUpdate(let recordID) = try TripStore.review(
            changed,
            targetTripID: existing.tripID,
            in: relaunched
        ) else {
            Issue.record("Expected durable rejected decision")
            return
        }
        #expect(recordID == rejected.id)
        #expect(throws: TripPersistenceError.rejectedProposal) {
            try TripStore.accept(proposal, with: changed, in: relaunched)
        }
        let records = try TripStore.decisionRecords(in: relaunched)
        #expect(records.count == 1)
        #expect(records[0].sourceInputFingerprint.count == 64)
        #expect(!records[0].sourceInputFingerprint.contains("United"))
    }

    @Test func acceptedUpdateIsOneUseAndIdempotent() throws {
        let context = try makeContext()
        let initial = try flightDraft()
        let existing = try TripStore.createTrip(initial, in: context, ids: fixedIDs(170), now: receivedAt)
        let changed = try flightDraft(
            raw: "United updated schedule\nFlight UA 661\nORD -> EWR",
            instantOffset: 2 * 3_600,
            reviewedStart: "2026-08-26 11:00",
            reviewedEnd: "2026-08-26 14:00"
        )
        guard case .update(let proposal) = try TripStore.review(changed, targetTripID: existing.tripID, in: context) else {
            Issue.record("Expected explicit update review")
            return
        }

        let first = try TripStore.accept(proposal, with: changed, in: context, now: receivedAt.addingTimeInterval(60))
        let second = try TripStore.accept(proposal, with: changed, in: context, now: receivedAt.addingTimeInterval(120))
        #expect(first.id == second.id)
        #expect(first.version == 2)
        #expect(try TripStore.sourceReferences(for: first, in: context).count == 2)
        #expect(try TripStore.decisionRecords(in: context).map(\.decision) == [.accepted])
    }

    @Test func newExactSourceRequiresReviewThenBecomesLatestOnlyAfterAcceptance() throws {
        let context = try makeContext()
        let initial = try flightDraft(sourceURL: "https://www.united.com/trip/one")
        let existing = try TripStore.createTrip(initial, in: context, ids: fixedIDs(180), now: receivedAt)
        let newSource = try flightDraft(sourceURL: "https://www.united.com/trip/two")

        guard case .update(let proposal) = try TripStore.review(newSource, targetTripID: existing.tripID, in: context) else {
            Issue.record("Expected source URL update review")
            return
        }
        #expect(proposal.changes.map(\.field) == ["source URL"])
        #expect(try TripStore.latestExactSourceReference(for: existing, in: context)?.exactSharedHTTPSURL?.absoluteString == "https://www.united.com/trip/one")

        let updated = try TripStore.accept(
            proposal,
            with: newSource,
            in: context,
            sourceReferenceID: uuid(189),
            now: receivedAt.addingTimeInterval(120)
        )
        #expect(try TripStore.sourceReferences(for: updated, in: context).count == 2)
        #expect(try TripStore.latestExactSourceReference(for: updated, in: context)?.exactSharedHTTPSURL?.absoluteString == "https://www.united.com/trip/two")
    }

    @Test func ambiguousExactMatchesAndFailedSaveDoNotMutate() throws {
        let context = try makeContext()
        let initial = try flightDraft()
        let first = try TripStore.createTrip(initial, in: context, ids: fixedIDs(190), now: receivedAt)
        let trip = try #require(try TripStore.trip(id: first.tripID, in: context))
        let duplicate = TripSegment(
            id: uuid(199),
            tripID: trip.id,
            draft: initial,
            sourceReferenceID: uuid(198),
            createdAt: receivedAt,
            updatedAt: receivedAt
        )
        context.insert(duplicate)
        try context.save()
        guard case .ambiguousMatch(let ids) = try TripStore.review(initial, targetTripID: trip.id, in: context) else {
            Issue.record("Expected ambiguous exact match stop")
            return
        }
        #expect(Set(ids) == Set([first.id, duplicate.id]))

        let isolated = try makeContext()
        #expect(throws: TestPersistenceFailure.injected) {
            try TripStore.createTrip(
                try flightDraft(),
                in: isolated,
                save: { _ in throw TestPersistenceFailure.injected }
            )
        }
        #expect(try isolated.fetch(FetchDescriptor<Trip>()).isEmpty)
        #expect(try isolated.fetch(FetchDescriptor<TripSegment>()).isEmpty)
    }

    @Test func tripAttentionReceiptCapturesExactSuccessfulMutation() throws {
        let context = try makeContext()
        let segment = try TripStore.createTrip(
            try flightDraft(),
            in: context,
            ids: fixedIDs(200),
            now: receivedAt
        )

        let receipt = try TripSegmentStore.setAttentionWithReceipt(
            .informational,
            for: segment,
            in: context,
            now: receivedAt.addingTimeInterval(60)
        )

        #expect(receipt.previous.segmentID == segment.id)
        #expect(receipt.previous.attention == .priority)
        #expect(receipt.previous.version == 1)
        #expect(receipt.current.attention == .informational)
        #expect(receipt.current.version == 2)
        #expect(receipt.current.updatedAt == receivedAt.addingTimeInterval(60))
        #expect(TripSegmentStore.snapshot(of: segment) == receipt.current)
    }

    @Test func tripAttentionUndoRejectsABAReceipt() throws {
        let context = try makeContext()
        let segment = try TripStore.createTrip(try flightDraft(), in: context, ids: fixedIDs(210), now: receivedAt)
        let receipt = try TripSegmentStore.setAttentionWithReceipt(
            .informational,
            for: segment,
            in: context,
            now: receivedAt.addingTimeInterval(60)
        )
        _ = try TripSegmentStore.setAttentionWithReceipt(
            .priority,
            for: segment,
            in: context,
            now: receivedAt.addingTimeInterval(120)
        )
        _ = try TripSegmentStore.setAttentionWithReceipt(
            .informational,
            for: segment,
            in: context,
            now: receivedAt.addingTimeInterval(180)
        )

        #expect(segment.attention == receipt.current.attention)
        #expect(segment.version != receipt.current.version)
        #expect(try TripSegmentStore.undo(
            receipt,
            for: segment,
            in: context,
            now: receivedAt.addingTimeInterval(240)
        ) == false)
        #expect(segment.attention == .informational)
        #expect(segment.version == 4)
    }

    @Test func tripAttentionUndoChangesNoUnrelatedTripFields() throws {
        let context = try makeContext()
        let segment = try TripStore.createTrip(try flightDraft(), in: context, ids: fixedIDs(220), now: receivedAt)
        let receipt = try TripSegmentStore.setAttentionWithReceipt(
            .informational,
            for: segment,
            in: context,
            now: receivedAt.addingTimeInterval(60)
        )
        segment.title = "Renamed flight"

        #expect(try TripSegmentStore.undo(
            receipt,
            for: segment,
            in: context,
            now: receivedAt.addingTimeInterval(120)
        ))
        #expect(segment.title == "Renamed flight")
        #expect(segment.attention == .priority)
        #expect(segment.version == 3)
    }

    @Test func tripAttentionFailedInitialSaveRestoresStateAndDoesNotLeak() throws {
        let context = try makeContext()
        let segment = try TripStore.createTrip(try flightDraft(), in: context, ids: fixedIDs(230), now: receivedAt)
        let original = TripSegmentStore.snapshot(of: segment)

        #expect(throws: TestPersistenceFailure.injected) {
            try TripSegmentStore.setAttentionWithReceipt(
                .informational,
                for: segment,
                in: context,
                now: receivedAt.addingTimeInterval(60),
                save: { _ in throw TestPersistenceFailure.injected }
            )
        }
        #expect(TripSegmentStore.snapshot(of: segment) == original)

        let trip = try #require(try TripStore.trip(id: segment.tripID, in: context))
        trip.title = "Saved after failed attention"
        try context.save()
        let relaunched = ModelContext(context.container)
        let restored = try #require(try TripStore.segment(id: segment.id, in: relaunched))
        #expect(restored.attention == .priority)
        #expect(restored.version == 1)
    }

    @Test func tripAttentionFailedUndoRestoresCurrentState() throws {
        let context = try makeContext()
        let segment = try TripStore.createTrip(try flightDraft(), in: context, ids: fixedIDs(240), now: receivedAt)
        let receipt = try TripSegmentStore.setAttentionWithReceipt(
            .informational,
            for: segment,
            in: context,
            now: receivedAt.addingTimeInterval(60)
        )

        #expect(throws: TestPersistenceFailure.injected) {
            try TripSegmentStore.undo(
                receipt,
                for: segment,
                in: context,
                now: receivedAt.addingTimeInterval(120),
                save: { _ in throw TestPersistenceFailure.injected }
            )
        }
        #expect(TripSegmentStore.snapshot(of: segment) == receipt.current)
        try context.save()
        let relaunched = ModelContext(context.container)
        let restored = try #require(try TripStore.segment(id: segment.id, in: relaunched))
        #expect(TripSegmentStore.snapshot(of: restored) == receipt.current)
    }

    @Test func tripAttentionGuardedUndoSucceedsAndAdvancesVersion() throws {
        let context = try makeContext()
        let segment = try TripStore.createTrip(try flightDraft(), in: context, ids: fixedIDs(250), now: receivedAt)
        let receipt = try TripSegmentStore.setAttentionWithReceipt(
            .informational,
            for: segment,
            in: context,
            now: receivedAt.addingTimeInterval(60)
        )

        #expect(try TripSegmentStore.undo(
            receipt,
            for: segment,
            in: context,
            now: receivedAt.addingTimeInterval(120)
        ))
        #expect(segment.attention == receipt.previous.attention)
        #expect(segment.version == receipt.current.version + 1)
        #expect(segment.updatedAt == receivedAt.addingTimeInterval(120))
    }

    private func makeContext() throws -> ModelContext {
        ModelContext(try makeContainer())
    }

    private func makeContainer() throws -> ModelContainer {
        let schema = Schema([
            Trip.self,
            TripSegment.self,
            TripTravelSourceReference.self,
            TravelUpdateDecisionRecord.self,
        ])
        return try ModelContainer(
            for: schema,
            configurations: ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)
        )
    }

    private func flightDraft(
        raw: String = "United\nFlight UA 661\nORD -> EWR",
        number: String = "UA 661",
        origin: String = "ORD",
        destination: String = "EWR",
        instantOffset: TimeInterval = 0,
        reviewedStart: String = "2026-08-26 09:00",
        reviewedEnd: String = "2026-08-26 12:00",
        sourceURL: String = "https://www.united.com/trip/one"
    ) throws -> TripSegmentDraft {
        let input = raw.contains(number) ? raw : "United\nFlight \(number)\n\(origin) -> \(destination)"
        let review = try preparedReview(text: input, sourceURL: sourceURL)
        let departure = start.addingTimeInterval(instantOffset)
        return try TripSegmentDraft(
            review: review,
            title: "\(origin) to \(destination)",
            startInstant: departure,
            endInstant: departure.addingTimeInterval(2 * 3_600),
            startTimeZoneIdentifier: origin == "EWR" ? "America/New_York" : "America/Chicago",
            endTimeZoneIdentifier: destination == "ORD" ? "America/Chicago" : "America/New_York",
            reviewedStartWallTime: reviewedStart,
            reviewedEndWallTime: reviewedEnd
        )
    }

    private func lodgingDraft() throws -> TripSegmentDraft {
        let review = try preparedReview(
            text: "Hilton\nHotel: Example Hotel\nCheck-in: Aug 26, 2026\nCheck-out: Aug 28, 2026",
            sourceURL: ""
        )
        return try TripSegmentDraft(
            review: review,
            title: "Example Hotel",
            startInstant: start.addingTimeInterval(3 * 3_600),
            endInstant: start.addingTimeInterval(2 * 86_400),
            startTimeZoneIdentifier: "America/New_York",
            endTimeZoneIdentifier: "America/New_York",
            reviewedStartWallTime: "2026-08-26 15:00",
            reviewedEndWallTime: "2026-08-28 11:00"
        )
    }

    private func providerFlightDraft(
        _ provider: TravelProvider,
        fingerprintText: String
    ) throws -> TripSegmentDraft {
        let flight = FlightProposal(
            provider: provider,
            airlineName: "United",
            flightNumber: "UA 661",
            originAirportCode: "ORD",
            destinationAirportCode: "EWR",
            scheduledDepartureText: nil,
            scheduledArrivalText: nil,
            durationText: nil,
            confirmationCode: nil,
            seat: nil,
            terminal: nil,
            gate: nil,
            baggage: nil
        )
        let proposal = TravelIntakeProposal(
            segment: .flight(flight),
            source: .init(provider: provider, sharedURL: nil, action: .none, fallback: nil),
            uncertainties: [.sourceLinkUnavailable]
        )
        let review = ManualTravelIntakeReview(
            proposal: proposal,
            draft: .new(on: receivedAt),
            sourceInputFingerprint: TripTravelSourceReference.fingerprint(for: fingerprintText),
            receivedAt: receivedAt
        )
        return try TripSegmentDraft(
            review: review,
            title: "ORD to EWR",
            startInstant: start,
            endInstant: start.addingTimeInterval(2 * 3_600),
            startTimeZoneIdentifier: "America/Chicago",
            endTimeZoneIdentifier: "America/New_York",
            reviewedStartWallTime: "2026-08-26 09:00",
            reviewedEndWallTime: "2026-08-26 12:00"
        )
    }

    private func preparedReview(text: String, sourceURL: String) throws -> ManualTravelIntakeReview {
        let prepared = ManualTravelIntakeReview.prepare(
            selectedText: text,
            sourceURLText: sourceURL,
            selectedDay: receivedAt,
            now: receivedAt
        )
        guard case .ready(let review) = prepared else {
            throw TripPersistenceError.unresolvedSchedule
        }
        return review
    }

    private func fixedIDs(_ suffix: Int) -> TripPersistenceIDs {
        .init(tripID: uuid(suffix), segmentID: uuid(suffix + 1), sourceReferenceID: uuid(suffix + 2))
    }

    private func uuid(_ suffix: Int) -> UUID {
        let tail = String(suffix).leftPadded(to: 12)
        return UUID(uuidString: "00000000-0000-0000-0000-\(tail)")!
    }
}

private enum TestPersistenceFailure: Error { case injected }

private extension String {
    func leftPadded(to length: Int) -> String {
        String(repeating: "0", count: max(0, length - count)) + self
    }
}
