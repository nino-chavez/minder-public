import Foundation
import Testing
@testable import Minder

struct IntelligenceContractTests {
    private let observedAt = Date(timeIntervalSince1970: 1_800_000_000)

    @Test func versionSourceEvidenceAndTypedRecoveryRoundTrip() throws {
        #expect(TrustedDayContractVersion.current.rawValue == "v1")
        let scope = sourceScope()
        let field = FieldEvidence(meaning: .boarding, kind: .sourceField, opaqueFieldReference: "boarding-field", valueFingerprint: "boarding-v1", value: .instant(observedAt), visibility: .activeView, observedAt: observedAt, sourceVersion: "source-v1")
        let evidence = SourceEvidence(id: .init(rawValue: uuid("AAAAAAAA-AAAA-AAAA-AAAA-AAAAAAAAAAAA")), configuredSourceScopeID: scope.id, exactSourceIdentity: scope.exactSourceIdentity, occurrenceIdentity: .init(rawValue: "exact-occurrence"), recordKind: .calendarEvent, fieldEvidence: [field], observedAt: observedAt, sourceVersion: "source-v1")
        let snapshot = SourceSnapshot(id: uuid("BBBBBBBB-BBBB-BBBB-BBBB-BBBBBBBBBBBB"), adapterKind: .calendar, configuredScope: scope, permissionState: .denied, refreshState: .failed, completeness: .unavailable, observedAt: observedAt.addingTimeInterval(60), lastSuccessfulObservationAt: observedAt, retainedEvidencePolicy: .labeledLastKnown, issueReason: .permissionDenied, recoveryRoute: recoveryRoute(), sourceVersion: "snapshot-v1", evidenceIDs: [evidence.id])

        #expect(try roundTrip(evidence) == evidence)
        #expect(try roundTrip(snapshot) == snapshot)
        #expect(snapshot.lastSuccessfulObservationAt == observedAt)
        #expect(snapshot.recoveryRoute.kind == .openSettings)
        #expect(field.value == .instant(observedAt))
        #expect(field.visibility == .activeView)
    }

    @Test func dynamicAllAndExactSavedMembershipHaveSeparateValidation() throws {
        let work = sourceScope(id: "work")
        let family = sourceScope(id: "family")
        let allSources = DayView(id: .init(rawValue: uuid("CCCCCCCC-CCCC-CCCC-CCCC-CCCCCCCCCCCC")), name: "All sources", kind: .builtInAllSources, membership: .allConfigured, sortOrder: 0, createdAt: observedAt, updatedAt: observedAt)
        let saved = DayView(id: .init(rawValue: uuid("DDDDDDDD-DDDD-DDDD-DDDD-DDDDDDDDDDDD")), name: "Work", kind: .saved, membership: .exact([work.id, family.id]), sortOrder: 1, createdAt: observedAt, updatedAt: observedAt)

        try TrustedDayContractValidator.validate(allSources)
        try TrustedDayContractValidator.validate(saved)
        #expect(try roundTrip(allSources) == allSources)
        #expect(try roundTrip(saved) == saved)
        #expect(throws: TrustedDayContractValidationError.exactDayViewHasNoSources) { try TrustedDayContractValidator.validate(.exact([])) }
        #expect(throws: TrustedDayContractValidationError.dayViewHasDuplicateSourceScope) { try TrustedDayContractValidator.validate(.exact([work.id, work.id])) }
        let invalidBuiltIn = DayView(id: allSources.id, name: "All sources", kind: .builtInAllSources, membership: .exact([work.id]), sortOrder: 0, createdAt: observedAt, updatedAt: observedAt)
        #expect(throws: TrustedDayContractValidationError.invalidDayViewKindMembership) { try TrustedDayContractValidator.validate(invalidBuiltIn) }
    }

    @Test func partialViewAlsoLimitsSafetyAndAffectedCountStaysExplicit() throws {
        let partial = projection(viewCompleteness: .partial, safetyCoverage: .limited, affectedItemCount: .init(state: .unknown, value: nil))
        let healthyScoped = projection(viewCompleteness: .current, safetyCoverage: .complete, affectedItemCount: .init(state: .known, value: 2))

        #expect(partial.viewCompleteness == .partial)
        #expect(partial.safetyCoverage == .limited)
        #expect(partial.affectedItemCount.state == .unknown)
        #expect(healthyScoped.affectedItemCount.value == 2)
        try TrustedDayContractValidator.validate(partial.affectedItemCount)
        try TrustedDayContractValidator.validate(healthyScoped.affectedItemCount)
        #expect(throws: TrustedDayContractValidationError.unknownAffectedItemCountHasValue) { try TrustedDayContractValidator.validate(.init(state: .unknown, value: 1)) }
        #expect(try roundTrip(partial) == partial)
        #expect(try roundTrip(healthyScoped) == healthyScoped)
    }

    @Test func privacySafeDisclosureContainsOnlyAllowedFieldsAndExactReviewRoute() throws {
        let disclosure = PrivacySafeConflictDisclosure(id: uuid("EEEEEEEE-EEEE-EEEE-EEEE-EEEEEEEEEEEE"), visibleTarget: .init(kind: .calendarEvent, opaqueID: "visible-work-event"), allowedSourceLabel: "Family calendar", allowedOverlapWindow: .init(start: observedAt, end: observedAt.addingTimeInterval(3_600)), reason: .overlappingTime, freshness: .current, reviewRoute: .action(kind: .openExactReview, opaqueRouteID: "compare-exact-records"))
        let renderedFields = Mirror(reflecting: disclosure).children.compactMap(\.label)

        #expect(try roundTrip(disclosure) == disclosure)
        #expect(!renderedFields.contains("excludedRecord"))
        #expect(!renderedFields.contains("rawPayload"))
        #expect(disclosure.reviewRoute.kind == .openExactReview)
        #expect(disclosure.reviewRoute.opaqueRouteID == "compare-exact-records")
    }

    @Test(arguments: RelationshipKind.allCases) func relationshipStatesRoundTrip(_ relationship: RelationshipKind) throws {
        let reviewed = ReviewedRelationship(id: uuid("FFFFFFFF-FFFF-FFFF-FFFF-FFFFFFFFFFFF"), memberEvidenceIDs: [.init(rawValue: uuid("11111111-1111-1111-1111-111111111111"))], relationship: relationship, evidenceSignature: "evidence-v1", reviewedAt: observedAt, invalidatedAt: relationship == .unresolved ? observedAt : nil)
        #expect(try roundTrip(reviewed) == reviewed)
    }

    @Test func candidateUsesPlanConfidenceAndHardExclusionVocabulary() throws {
        #expect(Set(ConfidenceBand.allCases) == [.exact, .likely, .ambiguous, .conflicting, .rejected])
        let candidate = IntelligenceCandidate(id: .init(rawValue: uuid("22222222-2222-2222-2222-222222222222")), kind: .relationship, proposedRelationship: .conflict, evidenceIDs: [.init(rawValue: uuid("33333333-3333-3333-3333-333333333333"))], exactTargets: [.init(kind: .calendarEvent, opaqueID: "exact-target")], deterministicSignals: [.conflictingField], hardExclusions: [.conflictingField, .privacyBoundary, .sourceWriteRequired, .expiredEvidence], confidenceBand: .conflicting, createdAt: observedAt, expiresAt: nil)
        #expect(try roundTrip(candidate) == candidate)
        #expect(candidate.hardExclusions.contains(.privacyBoundary))
    }

    @Test func flightFieldVocabularyIsExplicit() {
        let expected: Set<SourceFieldMeaning> = [.boarding, .gateReady, .checkInDeadline, .bagDropDeadline, .securityCheckInBuffer, .routeDuration, .parkingTransitBuffer, .personalBuffer, .departure, .airportReady, .leaveBy]
        #expect(expected.isSubset(of: Set(SourceFieldMeaning.allCases)))
    }

    @Test func proposalAndReceiptBindTargetsEvidenceAndScope() throws {
        #expect(Set(ProposalChoice.allCases) == [.showTogether, .linkRelated, .keepSeparate, .chooseMinderPresentation, .reviewSource, .edit, .saveMinderDraft, .applyMinderOwnedChange, .deferProposal, .dismiss, .cancel])
        #expect(Set(ProposalVisibleEffect.allCases).isSuperset(of: [.createReviewedMinderDraft, .updateMinderOwnedActivityOrOverlay, .applyMinderRoutine, .linkMinderOwnedTask, .prepareReviewedLeavePlan]))
        let target = ExactTargetIdentity(kind: .calendarEvent, opaqueID: "exact-source-occurrence")
        let proposal = ReviewProposal(id: .init(rawValue: uuid("44444444-4444-4444-4444-444444444444")), candidateID: nil, exactTargets: [target], evidenceSignature: "evidence-v1", deterministicExplanation: .init(templateID: "relationship.conflict.v1", evidenceIDs: [.init(rawValue: uuid("55555555-5555-5555-5555-555555555555"))]), generationKind: .deterministic, choices: [.chooseMinderPresentation, .keepSeparate, .reviewSource, .deferProposal, .dismiss, .cancel], visibleEffect: .retainConflictWithLocalPresentation, scope: .minderPresentationOnly, hardExclusions: [.conflictingField], assumptions: [], uncertainty: .conflicting, state: .readyForReview, createdAt: observedAt, expiresAt: observedAt.addingTimeInterval(3_600))
        let receipt = DecisionReceipt(id: .init(rawValue: uuid("66666666-6666-6666-6666-666666666666")), proposalID: proposal.id, exactTargets: proposal.exactTargets, evidenceSignature: proposal.evidenceSignature, selectedChoice: .keepSeparate, scope: proposal.scope, reviewedAt: observedAt, appliedAt: nil, recovery: .init(kind: .openExactReview, opaqueRecoveryID: "proposal-recovery", expiresAt: nil), result: .recoveryAvailable)

        try TrustedDayContractValidator.validate(proposal)
        try TrustedDayContractValidator.validate(receipt, for: proposal)
        #expect(try roundTrip(proposal) == proposal)
        #expect(try roundTrip(receipt) == receipt)

        let mismatchedReceipt = DecisionReceipt(id: receipt.id, proposalID: proposal.id, exactTargets: receipt.exactTargets, evidenceSignature: "changed-evidence", selectedChoice: receipt.selectedChoice, scope: receipt.scope, reviewedAt: receipt.reviewedAt, appliedAt: receipt.appliedAt, recovery: receipt.recovery, result: receipt.result)
        #expect(throws: TrustedDayContractValidationError.receiptTargetMismatch) { try TrustedDayContractValidator.validate(mismatchedReceipt, for: proposal) }
        let unavailableChoiceReceipt = DecisionReceipt(id: receipt.id, proposalID: proposal.id, exactTargets: receipt.exactTargets, evidenceSignature: receipt.evidenceSignature, selectedChoice: .showTogether, scope: receipt.scope, reviewedAt: receipt.reviewedAt, appliedAt: receipt.appliedAt, recovery: receipt.recovery, result: receipt.result)
        #expect(throws: TrustedDayContractValidationError.receiptChoiceNotOffered) { try TrustedDayContractValidator.validate(unavailableChoiceReceipt, for: proposal) }
    }

    @Test func allTrustedDayFeaturesAreOffByDefault() throws {
        let flags = TrustedDayFeatureFlags()
        #expect(try roundTrip(flags) == flags)
        #expect(!flags.sourceSnapshotsEnabled && !flags.sourceHealthEnabled)
        #expect(!flags.relationshipReviewEnabled && !flags.dayViewsEnabled)
        #expect(!flags.trustedProjectionEnabled && !flags.travelReadinessEnabled)
        #expect(!flags.onDeviceUnderstandingEnabled && !flags.reviewExperienceEnabled)
        #expect(!flags.proactiveInsightsEnabled && !flags.remindersReadAdapterEnabled && !flags.systemSurfacesEnabled)
    }

    private func sourceScope(id: String = "family") -> ConfiguredSourceScope {
        .init(id: .init(rawValue: "scope-\(id)"), adapterKind: .calendar, exactSourceIdentity: .init(rawValue: "source-\(id)"), displayName: id.capitalized)
    }

    private func recoveryRoute() -> SourceRecoveryRoute {
        .action(kind: .openSettings, opaqueRouteID: "settings-calendar-family")
    }

    private func sourceStatus() -> ProjectedSourceStatus {
        .init(configuredScope: sourceScope(), permissionState: .authorized, refreshState: .current, completeness: .complete, lastSuccessfulObservationAt: observedAt, retainedEvidencePolicy: .doNotDisplay, issueReason: nil, recoveryRoute: .none)
    }

    private func projection(viewCompleteness: ViewCompleteness, safetyCoverage: SafetyCoverage, affectedItemCount: AffectedItemCount) -> TrustedProjection {
        .init(id: uuid("77777777-7777-7777-7777-777777777777"), dayViewID: .init(rawValue: uuid("88888888-8888-8888-8888-888888888888")), includedSnapshotIDs: [uuid("99999999-9999-9999-9999-999999999999")], sourceStatuses: [sourceStatus()], relationshipIDs: [], visibleEvidenceIDs: [], excludedSourceCount: 1, affectedItemCount: affectedItemCount, crossViewConflictDisclosures: [], unresolvedRelationshipIDs: [], viewCompleteness: viewCompleteness, safetyCoverage: safetyCoverage, generatedAt: observedAt, expiresAt: nil)
    }

    private func roundTrip<T: Codable & Equatable>(_ value: T) throws -> T {
        try JSONDecoder().decode(T.self, from: JSONEncoder().encode(value))
    }

    private func uuid(_ rawValue: String) -> UUID {
        UUID(uuidString: rawValue) ?? UUID()
    }
}
