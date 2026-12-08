import CryptoKit
import Foundation
import SwiftData

nonisolated struct TravelFieldChange: Equatable, Identifiable {
    let field: String
    let previousValue: String
    let proposedValue: String
    let evidenceField: String

    var id: String { field }
}

nonisolated enum TravelUpdateProposalState: String, Equatable {
    case needsReview
    case accepted
    case rejected
    case superseded
}

/// An immutable comparison. Creating one changes no persisted Trip data.
nonisolated struct TravelUpdateProposal: Equatable, Identifiable {
    let id: UUID
    let targetTripID: UUID
    let targetSegmentID: UUID
    let targetSegmentVersion: Int
    let sourceInputFingerprint: String
    let dedupeIdentity: String
    let decisionIdentity: String
    let changes: [TravelFieldChange]
    let conflicts: [String]
    let createdAt: Date
    let state: TravelUpdateProposalState
}

nonisolated enum TripReviewDecision: Equatable {
    case create
    case duplicate(segmentID: UUID)
    case update(TravelUpdateProposal)
    case rejectedUpdate(recordID: UUID)
    case ambiguousMatch(segmentIDs: [UUID])
}

nonisolated enum TripPersistenceError: Error, Equatable {
    case missingTitle
    case unresolvedSchedule
    case invalidTrip
    case expectedCreate
    case expectedUpdate
    case staleProposal
    case rejectedProposal
    case ambiguousMatch
}

nonisolated struct TripPersistenceIDs {
    let tripID: UUID
    let segmentID: UUID
    let sourceReferenceID: UUID

    static func random() -> TripPersistenceIDs {
        .init(tripID: UUID(), segmentID: UUID(), sourceReferenceID: UUID())
    }
}

@MainActor
enum TripStore {
    typealias SaveOperation = (ModelContext) throws -> Void

    static func review(
        _ draft: TripSegmentDraft,
        targetTripID: UUID? = nil,
        in context: ModelContext,
        now: Date = .now
    ) throws -> TripReviewDecision {
        let allSegments = try context.fetch(FetchDescriptor<TripSegment>())
        let existing: TripSegment?

        if let targetTripID {
            guard try trip(id: targetTripID, in: context) != nil else {
                throw TripPersistenceError.invalidTrip
            }
            let targetSegments = allSegments.filter { $0.tripID == targetTripID }
            let exactMatches = targetSegments.filter { $0.sourceIndependentDedupeIdentity == draft.dedupeIdentity }
            if exactMatches.count > 1 {
                return ambiguous(exactMatches)
            }
            if let exact = exactMatches.first {
                existing = exact
            } else {
                let updateMatches = targetSegments.filter { $0.updateMatchIdentity == draft.updateMatchIdentity }
                if updateMatches.count > 1 {
                    return ambiguous(updateMatches)
                }
                if let updateMatch = updateMatches.first {
                    existing = updateMatch
                } else {
                    let conflictingExactMatches = allSegments.filter {
                        $0.tripID != targetTripID && $0.sourceIndependentDedupeIdentity == draft.dedupeIdentity
                    }
                    guard conflictingExactMatches.isEmpty else {
                        return ambiguous(conflictingExactMatches)
                    }
                    existing = nil
                }
            }
        } else {
            let exactMatches = allSegments.filter { $0.sourceIndependentDedupeIdentity == draft.dedupeIdentity }
            if exactMatches.count > 1 {
                return ambiguous(exactMatches)
            }
            existing = exactMatches.first
        }

        guard let existing else { return .create }
        guard let trip = try trip(id: existing.tripID, in: context) else {
            throw TripPersistenceError.invalidTrip
        }

        let sources = try sourceReferences(for: existing, in: context)
        let changes = changes(from: existing, to: draft, sourceReferences: sources)
        if changes.isEmpty { return .duplicate(segmentID: existing.id) }
        let decisionIdentity = decisionIdentity(
            targetSegmentID: existing.id,
            targetSegmentVersion: existing.version,
            draft: draft,
            changes: changes
        )
        if let record = try decisionRecord(identity: decisionIdentity, in: context), record.decision == .rejected {
            return .rejectedUpdate(recordID: record.id)
        }
        return .update(.init(
            id: UUID(),
            targetTripID: trip.id,
            targetSegmentID: existing.id,
            targetSegmentVersion: existing.version,
            sourceInputFingerprint: draft.sourceInputFingerprint,
            dedupeIdentity: draft.dedupeIdentity,
            decisionIdentity: decisionIdentity,
            changes: changes,
            conflicts: [],
            createdAt: now,
            state: .needsReview
        ))
    }

    @discardableResult
    static func createTrip(
        _ draft: TripSegmentDraft,
        in context: ModelContext,
        ids: TripPersistenceIDs = .random(),
        now: Date = .now,
        save: SaveOperation = { try $0.save() }
    ) throws -> TripSegment {
        guard case .create = try review(draft, targetTripID: nil, in: context, now: now) else {
            throw TripPersistenceError.expectedCreate
        }
        let trip = Trip(id: ids.tripID, title: draft.title, createdAt: now, updatedAt: now)
        return try persistNew(draft, in: trip, context: context, ids: ids, now: now, save: save)
    }

    @discardableResult
    static func append(
        _ draft: TripSegmentDraft,
        to trip: Trip,
        in context: ModelContext,
        ids: TripPersistenceIDs = .random(),
        now: Date = .now,
        save: SaveOperation = { try $0.save() }
    ) throws -> TripSegment {
        guard case .create = try review(draft, targetTripID: trip.id, in: context, now: now) else {
            throw TripPersistenceError.expectedCreate
        }
        return try persistNew(draft, in: trip, context: context, ids: ids, now: now, save: save)
    }

    @discardableResult
    static func accept(
        _ proposal: TravelUpdateProposal,
        with draft: TripSegmentDraft,
        in context: ModelContext,
        sourceReferenceID: UUID = UUID(),
        now: Date = .now,
        save: SaveOperation = { try $0.save() }
    ) throws -> TripSegment {
        guard proposal.state == .needsReview,
              proposal.dedupeIdentity == draft.dedupeIdentity,
              proposal.sourceInputFingerprint == draft.sourceInputFingerprint,
              proposal.decisionIdentity == decisionIdentity(
                  targetSegmentID: proposal.targetSegmentID,
                  targetSegmentVersion: proposal.targetSegmentVersion,
                  draft: draft,
                  changes: proposal.changes
              ) else {
            throw TripPersistenceError.expectedUpdate
        }
        if let existingDecision = try decisionRecord(identity: proposal.decisionIdentity, in: context) {
            guard existingDecision.decision == .accepted else {
                throw TripPersistenceError.rejectedProposal
            }
            guard let segment = try segment(id: proposal.targetSegmentID, in: context),
                  segment.tripID == proposal.targetTripID,
                  segment.version == existingDecision.resultSegmentVersion else {
                throw TripPersistenceError.staleProposal
            }
            return segment
        }
        guard let segment = try segment(id: proposal.targetSegmentID, in: context),
              segment.tripID == proposal.targetTripID,
              segment.version == proposal.targetSegmentVersion else {
            throw TripPersistenceError.staleProposal
        }
        guard let trip = try trip(id: proposal.targetTripID, in: context) else { throw TripPersistenceError.invalidTrip }

        do {
            apply(draft, to: segment, now: now)
            let source = sourceReference(id: sourceReferenceID, for: segment, draft: draft, reviewedAt: now)
            context.insert(source)
            segment.sourceReferenceIDs.append(source.id)
            segment.version += 1
            segment.updatedAt = now
            trip.updatedAt = now
            trip.version += 1
            context.insert(TravelUpdateDecisionRecord(
                decisionIdentity: proposal.decisionIdentity,
                proposalID: proposal.id,
                targetTripID: proposal.targetTripID,
                targetSegmentID: proposal.targetSegmentID,
                targetSegmentVersion: proposal.targetSegmentVersion,
                resultSegmentVersion: segment.version,
                sourceInputFingerprint: proposal.sourceInputFingerprint,
                dedupeIdentity: proposal.dedupeIdentity,
                decision: .accepted,
                decidedAt: now
            ))
            try rebuildSegmentIDs(for: trip, in: context)
            try persist(context, save: save)
            return segment
        } catch {
            context.rollback()
            throw error
        }
    }

    @discardableResult
    static func reject(
        _ proposal: TravelUpdateProposal,
        in context: ModelContext,
        now: Date = .now,
        save: SaveOperation = { try $0.save() }
    ) throws -> TravelUpdateDecisionRecord {
        guard proposal.state == .needsReview else {
            throw TripPersistenceError.expectedUpdate
        }
        if let existingDecision = try decisionRecord(identity: proposal.decisionIdentity, in: context) {
            guard existingDecision.decision == .rejected else {
                throw TripPersistenceError.staleProposal
            }
            return existingDecision
        }
        guard let segment = try segment(id: proposal.targetSegmentID, in: context),
              segment.tripID == proposal.targetTripID,
              segment.version == proposal.targetSegmentVersion else {
            throw TripPersistenceError.staleProposal
        }

        let record = TravelUpdateDecisionRecord(
            decisionIdentity: proposal.decisionIdentity,
            proposalID: proposal.id,
            targetTripID: proposal.targetTripID,
            targetSegmentID: proposal.targetSegmentID,
            targetSegmentVersion: proposal.targetSegmentVersion,
            resultSegmentVersion: nil,
            sourceInputFingerprint: proposal.sourceInputFingerprint,
            dedupeIdentity: proposal.dedupeIdentity,
            decision: .rejected,
            decidedAt: now
        )
        do {
            context.insert(record)
            try persist(context, save: save)
            return record
        } catch {
            context.rollback()
            throw error
        }
    }

    static func trip(id: UUID, in context: ModelContext) throws -> Trip? {
        try context.fetch(FetchDescriptor<Trip>()).first(where: { $0.id == id })
    }

    static func segment(id: UUID, in context: ModelContext) throws -> TripSegment? {
        try context.fetch(FetchDescriptor<TripSegment>()).first(where: { $0.id == id })
    }

    static func segments(for trip: Trip, in context: ModelContext) throws -> [TripSegment] {
        try context.fetch(FetchDescriptor<TripSegment>())
            .filter { $0.tripID == trip.id }
            .sorted(by: ordering)
    }

    static func sourceReferences(for segment: TripSegment, in context: ModelContext) throws -> [TripTravelSourceReference] {
        try context.fetch(FetchDescriptor<TripTravelSourceReference>())
            .filter { $0.segmentID == segment.id }
            .sorted(by: TripTravelSourceReference.isEarlier)
    }

    static func latestExactSourceReference(
        for segment: TripSegment,
        in context: ModelContext
    ) throws -> TripTravelSourceReference? {
        TripTravelSourceReference.latestExact(
            in: try sourceReferences(for: segment, in: context),
            allowedIDs: Set(segment.sourceReferenceIDs)
        )
    }

    static func decisionRecords(in context: ModelContext) throws -> [TravelUpdateDecisionRecord] {
        try context.fetch(FetchDescriptor<TravelUpdateDecisionRecord>())
            .sorted {
                if $0.decidedAt != $1.decidedAt { return $0.decidedAt < $1.decidedAt }
                return $0.id.uuidString < $1.id.uuidString
            }
    }

    private static func persistNew(
        _ draft: TripSegmentDraft,
        in trip: Trip,
        context: ModelContext,
        ids: TripPersistenceIDs,
        now: Date,
        save: SaveOperation
    ) throws -> TripSegment {
        do {
            let isNewTrip = trip.modelContext == nil
            if isNewTrip { context.insert(trip) }
            let segment = TripSegment(
                id: ids.segmentID,
                tripID: trip.id,
                draft: draft,
                sourceReferenceID: ids.sourceReferenceID,
                createdAt: now,
                updatedAt: now
            )
            let source = sourceReference(id: ids.sourceReferenceID, for: segment, draft: draft, reviewedAt: now)
            context.insert(segment)
            context.insert(source)
            try rebuildSegmentIDs(for: trip, in: context)
            trip.updatedAt = now
            if !isNewTrip { trip.version += 1 }
            try persist(context, save: save)
            return segment
        } catch {
            context.rollback()
            throw error
        }
    }

    private static func sourceReference(
        id: UUID,
        for segment: TripSegment,
        draft: TripSegmentDraft,
        reviewedAt: Date
    ) -> TripTravelSourceReference {
        .init(
            id: id,
            segmentID: segment.id,
            provider: draft.provider,
            inputKind: .manualPaste,
            inputFingerprint: draft.sourceInputFingerprint,
            receivedAt: draft.sourceReceivedAt,
            reviewedAt: reviewedAt,
            retainedEvidenceFields: draft.evidenceFields,
            exactSharedHTTPSURL: draft.exactSharedHTTPSURL
        )
    }

    private static func apply(_ draft: TripSegmentDraft, to segment: TripSegment, now: Date) {
        segment.title = draft.title
        segment.dedupeIdentity = draft.dedupeIdentity
        segment.startInstant = draft.startInstant
        segment.endInstant = draft.endInstant
        segment.startTimeZoneIdentifier = draft.startTimeZoneIdentifier
        segment.endTimeZoneIdentifier = draft.endTimeZoneIdentifier
        segment.reviewedStartWallTime = draft.reviewedStartWallTime
        segment.reviewedEndWallTime = draft.reviewedEndWallTime
        segment.providerRaw = draft.provider?.rawValue
        segment.flightNumber = draft.flightNumber
        segment.originAirportCode = draft.originAirportCode
        segment.destinationAirportCode = draft.destinationAirportCode
        segment.propertyName = draft.propertyName
        segment.lodgingAddress = draft.lodgingAddress
        segment.lodgingPhone = draft.lodgingPhone
        segment.updatedAt = now
    }

    private static func rebuildSegmentIDs(for trip: Trip, in context: ModelContext) throws {
        trip.segmentIDs = try segments(for: trip, in: context).map(\.id)
    }

    private static func persist(_ context: ModelContext, save: SaveOperation) throws {
        do {
            try save(context)
        } catch {
            context.rollback()
            throw error
        }
    }

    private static func ordering(_ lhs: TripSegment, _ rhs: TripSegment) -> Bool {
        if lhs.startInstant != rhs.startInstant { return lhs.startInstant < rhs.startInstant }
        if lhs.endInstant != rhs.endInstant { return lhs.endInstant < rhs.endInstant }
        return lhs.id.uuidString < rhs.id.uuidString
    }

    private static func changes(
        from existing: TripSegment,
        to draft: TripSegmentDraft,
        sourceReferences: [TripTravelSourceReference]
    ) -> [TravelFieldChange] {
        var values: [(String, String, String, String)] = [
            ("title", existing.title, draft.title, "reviewedManualValue"),
            ("source provider", existing.providerRaw ?? "Unknown", draft.provider?.rawValue ?? "Unknown", "sourceProvider"),
            ("start", existing.startInstant.ISO8601Format(), draft.startInstant.ISO8601Format(), "schedule"),
            ("end", existing.endInstant.ISO8601Format(), draft.endInstant.ISO8601Format(), "schedule"),
            ("start timezone", existing.startTimeZoneIdentifier, draft.startTimeZoneIdentifier, "schedule"),
            ("end timezone", existing.endTimeZoneIdentifier, draft.endTimeZoneIdentifier, "schedule"),
            ("property", existing.propertyName ?? "", draft.propertyName ?? "", "propertyName"),
            ("address", existing.lodgingAddress ?? "", draft.lodgingAddress ?? "", "reviewedManualValue"),
            ("phone", existing.lodgingPhone ?? "", draft.lodgingPhone ?? "", "reviewedManualValue"),
        ]
        let latestExactSource = TripTravelSourceReference.latestExact(
            in: sourceReferences,
            allowedIDs: Set(existing.sourceReferenceIDs)
        )?.exactSharedHTTPSURL?.absoluteString
        if let proposedSource = draft.exactSharedHTTPSURL?.absoluteString,
           proposedSource != latestExactSource {
            values.append(("source URL", latestExactSource ?? "None", proposedSource, "exactSharedHTTPSURL"))
        }
        return values.compactMap { field, previous, proposed, evidence in
            previous == proposed ? nil : .init(field: field, previousValue: previous, proposedValue: proposed, evidenceField: evidence)
        }
    }

    private static func ambiguous(_ matches: [TripSegment]) -> TripReviewDecision {
        .ambiguousMatch(segmentIDs: matches.map(\.id).sorted { $0.uuidString < $1.uuidString })
    }

    private static func decisionRecord(
        identity: String,
        in context: ModelContext
    ) throws -> TravelUpdateDecisionRecord? {
        try context.fetch(FetchDescriptor<TravelUpdateDecisionRecord>())
            .first { $0.decisionIdentity == identity }
    }

    private static func decisionIdentity(
        targetSegmentID: UUID,
        targetSegmentVersion: Int,
        draft: TripSegmentDraft,
        changes: [TravelFieldChange]
    ) -> String {
        let changeIdentity = changes
            .sorted { $0.field < $1.field }
            .map { "\($0.field)|\($0.proposedValue)|\($0.evidenceField)" }
            .joined(separator: "\n")
        let material = [
            targetSegmentID.uuidString,
            String(targetSegmentVersion),
            draft.dedupeIdentity,
            changeIdentity,
        ].joined(separator: "\n")
        return SHA256.hash(data: Data(material.utf8))
            .map { String(format: "%02x", $0) }
            .joined()
    }
}
