import Foundation
import Testing
@testable import Minder

struct TrustedDayFixtureTests {
    @Test func manifestIndexesEverySyntheticCaseExactlyOnce() throws {
        let manifest = try TrustedDayFixtureLoader.manifest()
        #expect(manifest.schemaVersion == TrustedDayFixtureLoader.schemaVersion)
        #expect(manifest.syntheticData)
        #expect(manifest.contractVersion == TrustedDayContractVersion.v1.rawValue)
        #expect(manifest.files.count == 2)

        let indexed = manifest.files.flatMap(\.caseIDs)
        #expect(Set(indexed).count == indexed.count)
        #expect(Set(indexed) == Set((1 ... 14).map { String(format: "TD-FX-%02d", $0) }))
        #expect(manifest.files.allSatisfy { $0.expectedEvidenceLayer == "focused tests pass" })
    }

    @Test func corpusPreservesTrustedDaySafetyInvariants() throws {
        let manifest = try TrustedDayFixtureLoader.manifest()
        let scenarios = try TrustedDayFixtureLoader.scenarios()
        let indexedCases = Set(manifest.files.flatMap(\.caseIDs))
        let decodedCases = Set(scenarios.flatMap(\.cases).map(\.id))

        #expect(decodedCases == indexedCases)
        for scenario in scenarios {
            try validate(scenario)
        }
    }

    private func validate(_ scenario: TrustedDayFixtureScenario) throws {
        try require(scenario.schemaVersion == TrustedDayFixtureLoader.schemaVersion, "\(scenario.scenarioID): schema version")
        try require(scenario.syntheticData, "\(scenario.scenarioID): fixture must be synthetic")

        let sourceIDs = Set(scenario.configuredSources.map(\.id))
        try require(sourceIDs.count == scenario.configuredSources.count, "\(scenario.scenarioID): duplicate configured source")
        let adapterKinds = rawValues(of: SourceAdapterKind.self)
        try require(scenario.configuredSources.allSatisfy { !$0.displayName.isEmpty && !$0.exactSourceIdentity.isEmpty && adapterKinds.contains($0.adapterKind) }, "\(scenario.scenarioID): source needs a v1 adapter kind, opaque identity, and display name")

        let snapshotIDs = Set(scenario.sourceSnapshots.map(\.id))
        try require(snapshotIDs.count == scenario.sourceSnapshots.count, "\(scenario.scenarioID): duplicate snapshot")
        let recordIDs = Set(scenario.sourceSnapshots.flatMap(\.records).map(\.id))
        try require(recordIDs.count == scenario.sourceSnapshots.flatMap(\.records).count, "\(scenario.scenarioID): duplicate record")
        let evidenceIDs = Set(scenario.sourceSnapshots.flatMap(\.records).map(\.evidenceID))
        try require(evidenceIDs.count == scenario.sourceSnapshots.flatMap(\.records).count, "\(scenario.scenarioID): duplicate evidence ID")
        for snapshot in scenario.sourceSnapshots {
            try require(sourceIDs.contains(snapshot.configuredScope.id), "\(scenario.scenarioID): snapshot \(snapshot.id) references unconfigured source")
            try require(snapshot.adapterKind == snapshot.configuredScope.adapterKind, "\(scenario.scenarioID): snapshot \(snapshot.id) adapter kind disagrees with configured scope")
            try require(rawValues(of: SourcePermissionState.self).contains(snapshot.permissionState), "\(scenario.scenarioID): snapshot \(snapshot.id) has invalid permission state")
            try require(rawValues(of: SourceRefreshState.self).contains(snapshot.refreshState), "\(scenario.scenarioID): snapshot \(snapshot.id) has invalid refresh state")
            try require(rawValues(of: SourceCompleteness.self).contains(snapshot.completeness), "\(scenario.scenarioID): snapshot \(snapshot.id) has invalid completeness")
            try require(!snapshot.observedAt.isEmpty && !snapshot.sourceVersion.isEmpty, "\(scenario.scenarioID): snapshot \(snapshot.id) lacks observed evidence")
            try require(rawValues(of: RetainedEvidencePolicy.self).contains(snapshot.retainedEvidencePolicy), "\(scenario.scenarioID): snapshot \(snapshot.id) has invalid retained-evidence policy")
            try require(rawValues(of: SourceRecoveryRouteKind.self).contains(snapshot.recoveryRoute.kind), "\(scenario.scenarioID): snapshot \(snapshot.id) has invalid recovery route")
            if snapshot.refreshState != "current" {
                try require(snapshot.issueReason != nil && snapshot.lastSuccessfulObservationAt != nil, "\(scenario.scenarioID): degraded snapshot \(snapshot.id) lacks issue and last successful observation")
            }
            try require(snapshot.issueReason.map { rawValues(of: SourceIssueReason.self).contains($0) } ?? true, "\(scenario.scenarioID): snapshot \(snapshot.id) has invalid issue reason")
            try require(Set(snapshot.evidenceIDs).isSubset(of: evidenceIDs), "\(scenario.scenarioID): snapshot \(snapshot.id) references unknown evidence")
            try require(Set(snapshot.evidenceIDs) == Set(snapshot.records.map(\.evidenceID)), "\(scenario.scenarioID): snapshot \(snapshot.id) does not retain its exact record evidence")
            for record in snapshot.records {
                try require(rawValues(of: SourceRecordKind.self).contains(record.recordKind), "\(scenario.scenarioID): record \(record.id) has invalid v1 kind")
                try require(record.fieldVisibility.values.allSatisfy { rawValues(of: FieldVisibility.self).contains($0) }, "\(scenario.scenarioID): record \(record.id) has invalid field visibility")
            }
        }

        let dayViewIDs = Set(scenario.dayViews.map(\.id))
        try require(dayViewIDs.count == scenario.dayViews.count, "\(scenario.scenarioID): duplicate Day view")
        for dayView in scenario.dayViews {
            switch (dayView.kind, dayView.membership.kind) {
            case (DayViewKind.builtInAllSources.rawValue, "allConfigured"):
                try require(dayView.membership.sourceIDs == nil || dayView.membership.sourceIDs?.isEmpty == true, "\(scenario.scenarioID): built-in All cannot pin source membership")
            case (DayViewKind.saved.rawValue, "exact"):
                let exactSources = dayView.membership.sourceIDs ?? []
                try require(!exactSources.isEmpty && Set(exactSources).count == exactSources.count, "\(scenario.scenarioID): Day view \(dayView.id) has invalid exact source membership")
                try require(Set(exactSources).isSubset(of: sourceIDs), "\(scenario.scenarioID): Day view \(dayView.id) includes unconfigured source")
            default:
                throw FixtureError("\(scenario.scenarioID): Day view \(dayView.id) has an illegal kind and membership pair")
            }
        }

        let relationshipIDs = Set(scenario.relationships.map(\.id))
        try require(relationshipIDs.count == scenario.relationships.count, "\(scenario.scenarioID): duplicate relationship")
        let relationshipStates = rawValues(of: RelationshipKind.self)
        for relationship in scenario.relationships {
            try require(relationshipStates.contains(relationship.state), "\(scenario.scenarioID): relationship \(relationship.id) has unknown state")
            try require(relationship.recordIDs.count >= 2 && Set(relationship.recordIDs).count == relationship.recordIDs.count, "\(scenario.scenarioID): relationship \(relationship.id) needs distinct records")
            try require(Set(relationship.recordIDs).isSubset(of: recordIDs), "\(scenario.scenarioID): relationship \(relationship.id) references unknown record")
            try require(!relationship.evidenceSignature.isEmpty, "\(scenario.scenarioID): relationship \(relationship.id) lacks evidence signature")
            if relationship.reviewState == "needsReview" {
                try require(relationship.state == "unresolved", "\(scenario.scenarioID): changed evidence must return relationship to unresolved")
            }
        }

        let caseIDs = Set(scenario.cases.map(\.id))
        try require(caseIDs.count == scenario.cases.count, "\(scenario.scenarioID): duplicate case")
        for fixtureCase in scenario.cases {
            try validate(fixtureCase, sourceIDs: sourceIDs, sourceSnapshots: scenario.sourceSnapshots, dayViews: scenario.dayViews, dayViewIDs: dayViewIDs, recordIDs: recordIDs, evidenceIDs: evidenceIDs, relationshipIDs: relationshipIDs, relationshipStates: relationshipStates)
        }
    }

    private func validate(
        _ fixtureCase: TrustedDayFixtureScenario.Case,
        sourceIDs: Set<String>,
        sourceSnapshots: [TrustedDayFixtureScenario.Snapshot],
        dayViews: [TrustedDayFixtureScenario.DayView],
        dayViewIDs: Set<String>,
        recordIDs: Set<String>,
        evidenceIDs: Set<String>,
        relationshipIDs: Set<String>,
        relationshipStates: Set<String>
    ) throws {
        try require(dayViewIDs.contains(fixtureCase.activeDayViewID), "\(fixtureCase.id): active Day view missing")
        try require(!fixtureCase.capabilityIDs.isEmpty, "\(fixtureCase.id): capability IDs missing")
        try require(Set(fixtureCase.sourceStates.map(\.sourceID)).count == fixtureCase.sourceStates.count, "\(fixtureCase.id): duplicate source state")
        try require(Set(fixtureCase.sourceStates.map(\.sourceID)).isSubset(of: sourceIDs), "\(fixtureCase.id): source state for unconfigured source")
        for sourceState in fixtureCase.sourceStates where sourceState.refreshState != "current" {
            try require(sourceState.lastSuccessfulObservationAt != nil && sourceState.issueReason != nil, "\(fixtureCase.id): degraded source state lacks last successful observation or issue")
            try require(rawValues(of: RetainedEvidencePolicy.self).contains(sourceState.retainedEvidencePolicy), "\(fixtureCase.id): degraded source state lacks retained-evidence policy")
            try require(rawValues(of: SourceRecoveryRouteKind.self).subtracting([SourceRecoveryRouteKind.none.rawValue]).contains(sourceState.recoveryRoute.kind), "\(fixtureCase.id): degraded source state lacks typed recovery route")
            try require(sourceState.issueReason.map { rawValues(of: SourceIssueReason.self).contains($0) } == true, "\(fixtureCase.id): degraded source state has invalid issue reason")
        }
        // Projection IDs assert expected presentation; raw snapshot records remain
        // the authority for outside-view counts and need not be representable cards.
        try require(Set(fixtureCase.expected.projectionRecordIDs).isSubset(of: recordIDs), "\(fixtureCase.id): projection references unknown record")
        try require(Set(fixtureCase.expected.relationshipStates).isSubset(of: relationshipStates), "\(fixtureCase.id): expected unknown relationship state")
        try require(fixtureCase.expected.excludedSourceCount >= 0, "\(fixtureCase.id): excluded source count cannot be negative")

        let hasUnavailableSource = fixtureCase.sourceStates.contains { $0.refreshState == "stale" || $0.refreshState == "failed" || $0.refreshState == "removed" || $0.permissionState == "denied" || $0.permissionState == "revoked" || $0.permissionState == "unavailable" }
        if fixtureCase.featureEnabled {
            try require(rawValues(of: ViewCompleteness.self).contains(fixtureCase.expected.viewCompleteness), "\(fixtureCase.id): invalid view completeness")
            try require(rawValues(of: SafetyCoverage.self).contains(fixtureCase.expected.safetyCoverage), "\(fixtureCase.id): invalid safety coverage")
        }
        if fixtureCase.expected.viewCompleteness == "partial" || fixtureCase.expected.safetyCoverage == "limited" {
            try require(fixtureCase.expected.affectedItemCount == .unknown, "\(fixtureCase.id): partial view or limited safety coverage must make affected count unknown")
            try require(hasUnavailableSource, "\(fixtureCase.id): partial or limited state needs an unavailable source")
        }
        if fixtureCase.featureEnabled,
           fixtureCase.expected.viewCompleteness == "current",
           fixtureCase.expected.safetyCoverage == "complete" {
            let activeView = try required(dayViews.first { $0.id == fixtureCase.activeDayViewID }, "\(fixtureCase.id): active Day view missing")
            let includedSourceIDs: Set<String>
            switch activeView.membership.kind {
            case "allConfigured":
                includedSourceIDs = sourceIDs
            case "exact":
                includedSourceIDs = Set(activeView.membership.sourceIDs ?? [])
            default:
                throw FixtureError("\(fixtureCase.id): active Day view has unknown membership")
            }
            let currentOutsideViewCount = sourceSnapshots
                .filter {
                    $0.refreshState == "current"
                        && $0.permissionState == "authorized"
                        && $0.completeness == "complete"
                        && !includedSourceIDs.contains($0.configuredScope.id)
                }
                .reduce(0) { $0 + $1.records.count }
            try require(fixtureCase.expected.affectedItemCount == .known(currentOutsideViewCount), "\(fixtureCase.id): affected item count must equal current bounded raw source records outside the active Day view")
        }

        let warningIDs = fixtureCase.expected.crossViewWarnings.map(\.id)
        try require(Set(warningIDs).count == warningIDs.count, "\(fixtureCase.id): duplicate conflict disclosure")
        for warning in fixtureCase.expected.crossViewWarnings {
            try require(UUID(uuidString: warning.id) != nil, "\(fixtureCase.id): conflict disclosure ID is not a UUID")
            try require(recordIDs.contains(warning.visibleTarget.opaqueID), "\(fixtureCase.id): warning lacks visible target")
            try require(rawValues(of: SourceRecordKind.self).contains(warning.visibleTarget.kind), "\(fixtureCase.id): warning has invalid visible target kind")
            try require(rawValues(of: ConflictDisclosureReason.self).contains(warning.reason), "\(fixtureCase.id): invalid conflict disclosure reason")
            try require(rawValues(of: SourceRefreshState.self).contains(warning.freshness), "\(fixtureCase.id): invalid conflict disclosure freshness")
            try require(rawValues(of: SourceRecoveryRouteKind.self).contains(warning.reviewRoute.kind), "\(fixtureCase.id): invalid conflict disclosure review route")
        }

        for review in fixtureCase.expected.reviews ?? [] {
            try require(relationshipIDs.contains(review.relationshipID), "\(fixtureCase.id): review references missing relationship")
            try require(!review.choices.isEmpty && Set(review.choices).isSubset(of: rawValues(of: ProposalChoice.self)), "\(fixtureCase.id): invalid proposal choices")
            try require(review.choices.contains(review.selectedChoice), "\(fixtureCase.id): decision choice was not offered")
            try require(!review.evidenceSignature.isEmpty && !review.deterministicExplanation.templateID.isEmpty && Set(review.deterministicExplanation.evidenceIDs).isSubset(of: evidenceIDs), "\(fixtureCase.id): review lacks deterministic evidence explanation")
            try require(!review.exactTargets.isEmpty && Set(review.exactTargets.map(\.opaqueID)).isSubset(of: recordIDs), "\(fixtureCase.id): review target is not exact")
            try require(review.exactTargets.allSatisfy { rawValues(of: SourceRecordKind.self).contains($0.kind) }, "\(fixtureCase.id): review target has invalid kind")
            try require(rawValues(of: ProposalVisibleEffect.self).contains(review.visibleEffect), "\(fixtureCase.id): invalid visible effect")
            try require(rawValues(of: ProposalScope.self).contains(review.scope), "\(fixtureCase.id): invalid proposal scope")
            try require(Set(review.hardExclusions).isSubset(of: rawValues(of: HardExclusion.self)), "\(fixtureCase.id): invalid hard exclusion")
            try require(rawValues(of: DecisionResult.self).contains(review.decisionResult), "\(fixtureCase.id): invalid decision result")
            try require(rawValues(of: RecoveryKind.self).contains(review.recovery.kind), "\(fixtureCase.id): invalid review recovery route")
        }

        if let travel = fixtureCase.expected.travelReadiness {
            try require(recordIDs.contains(travel.recordID), "\(fixtureCase.id): travel references unknown record")
            if travel.operationalTarget == "airportReady" {
                let departure = try required(travel.departureMinute, "\(fixtureCase.id): flight departure missing")
                let boarding = try required(travel.boardingMinute, "\(fixtureCase.id): flight boarding missing")
                let checkIn = try required(travel.checkInDeadlineMinute, "\(fixtureCase.id): flight check-in deadline missing")
                let airportReady = try required(travel.airportReadyMinute, "\(fixtureCase.id): airport-ready target missing")
                let securityBuffer = try required(travel.securityCheckInBufferMinute, "\(fixtureCase.id): flight security/check-in buffer missing")
                try require(departure > boarding && boarding > checkIn && checkIn > airportReady, "\(fixtureCase.id): flight milestones are not ordered")
                try require(checkIn - airportReady == securityBuffer, "\(fixtureCase.id): security/check-in buffer does not match reviewed milestones")
                try require(travel.leaveMinute + travel.routeMinute + travel.parkingTransitBufferMinute + travel.personalBufferMinute == airportReady, "\(fixtureCase.id): leave time must work backward from airport-ready target")
                let requiredMeanings: Set<String> = [
                    SourceFieldMeaning.departure.rawValue,
                    SourceFieldMeaning.boarding.rawValue,
                    SourceFieldMeaning.checkInDeadline.rawValue,
                    SourceFieldMeaning.airportReady.rawValue,
                    SourceFieldMeaning.securityCheckInBuffer.rawValue,
                    SourceFieldMeaning.routeDuration.rawValue,
                    SourceFieldMeaning.parkingTransitBuffer.rawValue,
                    SourceFieldMeaning.personalBuffer.rawValue,
                    SourceFieldMeaning.leaveBy.rawValue
                ]
                try require(requiredMeanings.isSubset(of: Set(travel.fieldMeanings)), "\(fixtureCase.id): flight omits a distinct operational field meaning")
            } else {
                let eventStart = try required(travel.eventStartMinute, "\(fixtureCase.id): ordinary event start missing")
                let arriveBy = try required(travel.arriveByMinute, "\(fixtureCase.id): ordinary arrive-by missing")
                try require(eventStart >= arriveBy, "\(fixtureCase.id): ordinary arrive-by cannot follow event start")
                try require(travel.leaveMinute + travel.routeMinute + travel.parkingTransitBufferMinute + travel.personalBufferMinute == arriveBy, "\(fixtureCase.id): ordinary leave time must work backward from arrive-by")
            }
        }

        if !fixtureCase.featureEnabled {
            let featureOff = try required(fixtureCase.expected.featureOff, "\(fixtureCase.id): feature-off expectation missing")
            try require(featureOff.legacyPath == "existingToday" && featureOff.migration == "none" && featureOff.sourceMutation == "none", "\(fixtureCase.id): feature-off case must retain legacy Today without migration or source mutation")
            try require(fixtureCase.expected.viewCompleteness == "notEvaluated" && fixtureCase.expected.safetyCoverage == "notEvaluated", "\(fixtureCase.id): feature-off state cannot claim Trusted Day coverage")
        }
    }

    private func required<T>(_ value: T?, _ message: String) throws -> T {
        guard let value else { throw FixtureError(message) }
        return value
    }

    private func require(_ condition: @autoclosure () -> Bool, _ message: String) throws {
        guard condition() else { throw FixtureError(message) }
    }

    private func rawValues<T: CaseIterable & RawRepresentable>(of _: T.Type) -> Set<String> where T.RawValue == String {
        Set(T.allCases.map(\.rawValue))
    }
}

private struct FixtureError: Error, CustomStringConvertible {
    let description: String

    init(_ description: String) {
        self.description = description
    }
}
