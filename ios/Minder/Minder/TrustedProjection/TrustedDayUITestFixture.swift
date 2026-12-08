#if DEBUG
import Foundation

/// A DEBUG-only, immutable projection for the one end-to-end Today hierarchy proof.
/// It is only constructed for its explicit launch argument and never persists product or source data.
enum TrustedDayUITestFixture {
    /// Both legacy launch boundaries read this once, so their Calendar rows and
    /// trusted projection keep the same day even if a UI test starts at midnight.
    private static let legacyLaunchNow = Date.now

    /// Calendar-side facts for the legacy Today hierarchy. This contains no
    /// projection or Day view store, so DEBUG callers cannot accidentally mix
    /// two independent trusted pairs.
    struct LegacyCalendarFixture {
        let selectedCalendarIDs: Set<String>
        let attentionRoles: [String: CalendarAttentionRole]
        let calendarChoices: [CalendarChoice]
        let occurrences: [ActivityOccurrence]
    }

    private enum IDs {
        static let familyEvidence = UUID(uuidString: "0BE03FBF-1A18-4CC9-9767-56F9208A20A1")!
        static let schoolEvidence = UUID(uuidString: "9A0625E5-289B-4B4C-950D-3409B8D1B6E2")!
        static let reminderEvidence = UUID(uuidString: "BFC33CBE-1497-41E1-9D0E-24427F44D64C")!
        static let familySnapshot = UUID(uuidString: "E2D82623-CF60-41E8-B8C9-BD2F78C50E80")!
        static let schoolSnapshot = UUID(uuidString: "B8DA44FD-727C-4D99-9C98-B61B5D8EDBC7")!
        static let reminderSnapshot = UUID(uuidString: "7E4A746B-8A81-46E8-B42F-48D43EFAE88E")!
        static let candidate = UUID(uuidString: "F33BFF70-EDAA-4F0E-B6AA-CA5854E5D8E9")!
        static let proposal = UUID(uuidString: "A8E2C7B7-AAB3-455B-A8C8-A9F1F7D1A83A")!
        static let reviewedRelationship = UUID(uuidString: "ED545A56-FE17-49EE-8FC0-75F23B512BF2")!
        static let decision = UUID(uuidString: "7F8D44E4-5CE1-41B7-9DCA-BBAAB895623A")!
        static let relationship = UUID(uuidString: "A6775D1F-8E33-4512-A2BE-A8464C1F89B5")!
    }

    /// Compatibility only. New DEBUG callers should use `TrustedDayDebugRuntimeSeed` so
    /// the projection never outlives the exact Day view store that selected it.
    static func resultIfRequested() -> TrustedTodayProjector.Result? {
        let arguments = ProcessInfo.processInfo.arguments
        guard isLegacyRelationshipRequest(arguments) else {
            return nil
        }
        return resultIfRequested(
            arguments: arguments,
            day: legacyLaunchNow,
            now: legacyLaunchNow,
            calendar: .current
        )
    }

    static func resultIfRequested(
        arguments: [String],
        day: Date,
        now: Date,
        calendar: Calendar
    ) -> TrustedTodayProjector.Result? {
        guard isLegacyRelationshipRequest(arguments) else {
            return nil
        }
        return makeSeed(day: day, now: now, calendar: calendar).result
    }

    static func makeSeed(day: Date, now: Date, calendar: Calendar) -> TrustedDayDebugRuntimeSeed.Seed {
        let start = calendar.date(bySettingHour: 9, minute: 0, second: 0, of: day)!
        let family = source(id: "ui-trusted-family", name: "Family calendar")
        let school = source(id: "ui-trusted-school", name: "School calendar")
        let reference = source(id: "ui-trusted-reference", name: "Family reminders")
        let familyRecord = record(
            title: "Maya science fair",
            source: family,
            eventID: "ui-trusted-maya-family",
            start: start,
            role: .myDay,
            isAllDay: true,
            evidenceID: IDs.familyEvidence
        )
        let schoolRecord = record(
            title: "Maya science fair",
            source: school,
            eventID: "ui-trusted-maya-school",
            start: start,
            role: .myDay,
            isAllDay: true,
            evidenceID: IDs.schoolEvidence
        )
        let reminderRecord = record(
            title: "Bring poster board",
            source: reference,
            eventID: "ui-trusted-poster-board",
            start: start.addingTimeInterval(60 * 60),
            role: .reference,
            isAllDay: false,
            evidenceID: IDs.reminderEvidence
        )
        let familyEvidence = evidence(for: familyRecord, source: family, now: now)
        let schoolEvidence = evidence(for: schoolRecord, source: school, now: now)
        let reminderEvidence = evidence(for: reminderRecord, source: reference, now: now)
        let relationshipEvidence = [familyEvidence, schoolEvidence]

        let activeDayView = allSourcesView(now: now)
        let result = TrustedTodayProjector.project(.init(
            configuredSources: [family, school, reference],
            activeDayView: activeDayView,
            temporaryFilters: .init(),
            sourceInputs: [
                input(source: family, snapshotID: IDs.familySnapshot, evidence: [familyEvidence], records: [familyRecord], now: now),
                input(source: school, snapshotID: IDs.schoolSnapshot, evidence: [schoolEvidence], records: [schoolRecord], now: now),
                input(source: reference, snapshotID: IDs.reminderSnapshot, evidence: [reminderEvidence], records: [reminderRecord], now: now),
            ],
            ownedRecords: [],
            relationships: [reviewedTogetherRelationship(evidence: relationshipEvidence, now: now)],
            readinessPlans: [],
            projectionID: UUID(uuidString: "1A6705D4-9B86-4B4A-8B53-88A3BDE2C5C3")!,
            now: now
        ))
        let dayViewStore = DayViewStore(
            configuredSources: [family, school, reference],
            dayViews: [activeDayView],
            activeDayViewID: activeDayView.id
        )
        return .init(result: result, dayViewStore: dayViewStore, expected: nil, day: day, now: now, calendar: calendar)
    }

    static func legacyCalendarFixtureIfRequested() -> LegacyCalendarFixture? {
        return legacyCalendarFixtureIfRequested(
            arguments: ProcessInfo.processInfo.arguments,
            day: legacyLaunchNow,
            now: legacyLaunchNow,
            calendar: .current
        )
    }

    static func legacyCalendarFixtureIfRequested(
        arguments: [String],
        day: Date,
        now: Date,
        calendar: Calendar
    ) -> LegacyCalendarFixture? {
        guard isLegacyRelationshipRequest(arguments) else { return nil }
        let seed = makeSeed(day: day, now: now, calendar: calendar)
        let occurrences = seed.result.cards.flatMap(\.memberItems).compactMap { item -> ActivityOccurrence? in
            guard case let .calendar(activity) = item else { return nil }
            return activity
        }
        let choices = seed.dayViewStore.configuredSources.map { source in
            CalendarChoice(
                id: source.id.rawValue,
                title: source.displayName,
                sourceID: "ui-test-source-\(source.id.rawValue)",
                sourceTitle: source.displayName
            )
        }
        let roles = Dictionary(uniqueKeysWithValues: occurrences.map { activity in
            (activity.id.calendarIdentifier, activity.sourceAttentionRole)
        })
        return .init(
            selectedCalendarIDs: Set(choices.map(\.id)),
            attentionRoles: roles,
            calendarChoices: choices,
            occurrences: occurrences
        )
    }

    private static func isLegacyRelationshipRequest(_ arguments: [String]) -> Bool {
        arguments.filter { $0 == TrustedDayDebugRuntimeSeed.legacyRelationshipArgument }.count == 1
            && !arguments.contains(TrustedDayDebugRuntimeSeed.scenarioArgument)
    }

    private static func source(id: String, name: String) -> ConfiguredSourceScope {
        .init(id: .init(rawValue: id), adapterKind: .calendar, exactSourceIdentity: .init(rawValue: id), displayName: name)
    }

    private static func allSourcesView(now: Date) -> DayView {
        .init(
            id: .init(rawValue: UUID(uuidString: "A7BDB8C7-85DD-4877-A87A-8849E80A1D30")!),
            name: "All sources",
            kind: .builtInAllSources,
            membership: .allConfigured,
            sortOrder: 0,
            createdAt: now,
            updatedAt: now
        )
    }

    private static func record(
        title: String,
        source: ConfiguredSourceScope,
        eventID: String,
        start: Date,
        role: CalendarAttentionRole,
        isAllDay: Bool,
        evidenceID: UUID
    ) -> TrustedTodayProjector.Record {
        let activity = ActivityOccurrence(
            id: .init(calendarIdentifier: source.id.rawValue, sourceEventIdentifier: eventID, occurrenceStart: start),
            childName: "Maya",
            emoji: "🔬",
            color: .berry,
            title: title,
            start: start,
            end: start.addingTimeInterval(60 * 60),
            locationName: "Lincoln Middle School",
            locationAddress: nil,
            packingItems: [],
            notes: [],
            sourceCalendarTitle: source.displayName,
            sourceAttentionRole: role,
            isAllDay: isAllDay
        )
        return .init(
            item: .calendar(activity),
            evidenceID: .init(rawValue: evidenceID),
            configuredSourceScopeID: source.id,
            person: "Maya",
            category: role == .reference ? "Reference" : "School",
            kind: .calendarEvent
        )
    }

    private static func evidence(
        for record: TrustedTodayProjector.Record,
        source: ConfiguredSourceScope,
        now: Date
    ) -> SourceEvidence {
        guard let evidenceID = record.evidenceID,
              case let .calendar(activity) = record.item else {
            fatalError("Trusted Day UI fixture must bind Calendar records to exact evidence.")
        }
        return .init(
            id: evidenceID,
            configuredSourceScopeID: source.id,
            exactSourceIdentity: source.exactSourceIdentity,
            occurrenceIdentity: .init(rawValue: activity.id.occurrenceKey),
            recordKind: .calendarEvent,
            fieldEvidence: [],
            observedAt: now,
            sourceVersion: "ui-test-v1"
        )
    }

    private static func input(
        source: ConfiguredSourceScope,
        snapshotID: UUID,
        evidence: [SourceEvidence],
        records: [TrustedTodayProjector.Record],
        now: Date
    ) -> TrustedTodayProjector.SourceInput {
        .init(
            snapshot: .init(
                id: snapshotID, adapterKind: .calendar, configuredScope: source,
                permissionState: .authorized, refreshState: .current, completeness: .complete,
                observedAt: now, lastSuccessfulObservationAt: now,
                retainedEvidencePolicy: .doNotDisplay, issueReason: nil, recoveryRoute: .none,
                sourceVersion: "ui-test-v1", evidenceIDs: evidence.map(\.id)
            ),
            evidence: evidence,
            records: records
        )
    }

    private static func reviewedTogetherRelationship(
        evidence: [SourceEvidence],
        now: Date
    ) -> TrustedTodayProjector.RelationshipInput {
        let evidenceIDs = evidence.map(\.id).sorted { $0.rawValue.uuidString < $1.rawValue.uuidString }
        let targets = evidence.map { ExactTargetIdentity(kind: $0.recordKind, opaqueID: $0.occurrenceIdentity!.rawValue) }
        let signature = RelationshipPolicy.evidenceSignature(for: evidence)
        let candidate = IntelligenceCandidate(
            id: .init(rawValue: IDs.candidate), kind: .relationship, proposedRelationship: .sameCommitment,
            evidenceIDs: evidenceIDs, exactTargets: targets, deterministicSignals: [.matchingTimeWindow],
            confidenceBand: .likely, createdAt: now, expiresAt: nil
        )
        let proposalID = ReviewProposalID(rawValue: IDs.proposal)
        let proposal = ReviewProposal(
            id: proposalID, candidateID: candidate.id, exactTargets: targets, evidenceSignature: signature,
            deterministicExplanation: .init(templateID: "ui-test.trusted-day.together", evidenceIDs: evidenceIDs),
            generationKind: .deterministic, choices: [.showTogether, .deferProposal, .dismiss],
            visibleEffect: .showTogetherInMinder, scope: .minderPresentationOnly,
            hardExclusions: [], assumptions: [], uncertainty: .likely, state: .accepted,
            createdAt: now, expiresAt: nil
        )
        let reviewed = ReviewedRelationship(
            id: IDs.reviewedRelationship, memberEvidenceIDs: evidenceIDs, relationship: .sameCommitment,
            evidenceSignature: signature, reviewedAt: now, invalidatedAt: nil
        )
        let decision = DecisionReceipt(
            id: .init(rawValue: IDs.decision), proposalID: proposalID, exactTargets: targets,
            evidenceSignature: signature, selectedChoice: .showTogether, scope: .minderPresentationOnly,
            reviewedAt: now, appliedAt: now,
            recovery: .init(kind: .undo, opaqueRecoveryID: "ui-test-trusted-day-together", expiresAt: nil),
            result: .minderOwnedChangeApplied
        )
        return .init(
            id: IDs.relationship, memberEvidenceIDs: evidenceIDs,
            policyInput: .init(
                evidence: evidence, candidate: candidate, reviewedRelationship: reviewed,
                reviewedProposal: proposal, reviewedDecision: decision, now: now
            )
        )
    }
}
#endif
