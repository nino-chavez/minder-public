import Foundation
import Testing
@testable import Minder

struct TrustedDayCapacityTests {
    private let engine = TrustedDayCapacityEngine()
    private let dayStart = Date(timeIntervalSince1970: 1_800_000_000)

    @Test func feasibleDayUsesOnlyExplicitEstimatesAndPreservesTaskSemantics() throws {
        let task = task(
            "write-brief",
            estimate: .init(duration: hours(2)),
            due: dayStart.addingTimeInterval(hours(8)),
            doAt: dayStart.addingTimeInterval(hours(2)),
            deadline: dayStart.addingTimeInterval(hours(10)),
            priority: .high,
            project: "Minder",
            context: "desk",
            assignee: "Nino",
            authority: .sourceOwned
        )
        let result = try engine.evaluate(input(tasks: [task]))

        #expect(result.state == .feasible)
        #expect(result.availableDuration == hours(8))
        #expect(result.estimatedWorkDuration == hours(2))
        #expect(result.taskReports[0].task == task)
        #expect(result.taskReports[0].risks.isEmpty)
        #expect(result.evidence.taskIdentities == [task.identity])
    }

    @Test func fixedCommitmentsMakeAnOtherwiseKnownLoadOverloaded() throws {
        let result = try engine.evaluate(input(
            tasks: [task("brief", estimate: .init(duration: hours(7)))],
            commitments: [commitment("school", start: 1, end: 3)]
        ))

        #expect(result.availableDuration == hours(6))
        #expect(result.state == .overloaded)
        #expect(result.risks.contains(.overloaded(required: hours(7), available: hours(6))))
    }

    @Test func missingEstimateStaysVisibleAndDoesNotInventDurationOrPriority() throws {
        let task = task("unknown", estimate: nil, priority: nil)
        let result = try engine.evaluate(input(tasks: [task]))

        #expect(result.state == .indeterminate)
        #expect(result.estimatedWorkDuration == 0)
        #expect(result.taskReports[0].task.estimate == nil)
        #expect(result.taskReports[0].task.priority == nil)
        #expect(result.taskReports[0].risks == [.missingEstimate(task.identity)])
    }

    @Test func unavailableAndPartialSourcesMakeCapacityIndeterminate() throws {
        let unavailable = source("calendar", permission: .unavailable, refresh: .failed, completeness: .unavailable, issue: .unavailable)
        let partial = source("tasks", completeness: .partial)
        let result = try engine.evaluate(input(
            sources: [unavailable, partial],
            tasks: [task("work", source: "tasks", estimate: .init(duration: hours(1)))],
            commitments: [commitment("meeting", source: "calendar", start: 1, end: 2)]
        ))

        #expect(result.state == .indeterminate)
        #expect(result.risks.contains(.unavailableSource(unavailable.identity)))
        #expect(result.risks.contains(.partialSource(partial.identity)))
    }

    @Test func dueTimeDoTimeAndHardDeadlineRemainDistinct() throws {
        let due = dayStart.addingTimeInterval(hours(7))
        let doAt = dayStart.addingTimeInterval(hours(1))
        let deadline = dayStart.addingTimeInterval(hours(11))
        let task = task("passport", estimate: .init(duration: hours(1)), due: due, doAt: doAt, deadline: deadline)
        let result = try engine.evaluate(input(tasks: [task]))

        #expect(result.taskReports[0].task.dueAt == due)
        #expect(result.taskReports[0].task.doAt == doAt)
        #expect(result.taskReports[0].task.hardDeadline == deadline)
    }

    @Test func unknownPredecessorAndDependencyCycleAreAtRiskWithoutDroppingTasks() throws {
        let missing = TrustedDayCapacityExternalIdentity(sourceID: "tasks", objectID: "missing", revision: "1")
        let first = task("first", estimate: .init(duration: hours(1)), dependencies: [missing])
        let second = task("second", estimate: .init(duration: hours(1)), dependencies: [identity("third")])
        let third = task("third", estimate: .init(duration: hours(1)), dependencies: [second.identity])
        let result = try engine.evaluate(input(tasks: [first, second, third]))

        #expect(result.state == .indeterminate)
        #expect(result.taskReports.count == 3)
        #expect(result.risks.contains(.unknownPredecessor(first.identity, missing)))
        #expect(result.risks.contains(.dependencyCycle(second.identity)))
        #expect(result.risks.contains(.dependencyCycle(third.identity)))
    }

    @Test func travelPreparationAndPersonalBoundariesConsumeAvailableTime() throws {
        let result = try engine.evaluate(input(
            tasks: [task("pack", estimate: .init(duration: hours(5)))],
            travel: [reserved("drive", start: 1, end: 2)],
            boundaries: [reserved("dinner", start: 4, end: 6)]
        ))

        #expect(result.availableDuration == hours(5))
        #expect(result.state == .feasible)
        #expect(result.evidence.reservationIdentities.count == 2)
    }

    @Test func overlappingBlockedTimeIsCountedOnlyOnce() throws {
        let result = try engine.evaluate(input(
            commitments: [commitment("meeting", start: 1, end: 3)],
            travel: [reserved("transfer", start: 2, end: 4)]
        ))

        #expect(result.availableDuration == hours(5))
    }

    @Test func overlappingAvailabilityWindowsAreNormalizedBeforeCapacityIsCalculated() throws {
        let result = try engine.evaluate(input(windows: [
            .init(start: dayStart, end: dayStart.addingTimeInterval(hours(5))),
            .init(start: dayStart.addingTimeInterval(hours(3)), end: dayStart.addingTimeInterval(hours(8))),
        ]))

        #expect(result.availableDuration == hours(8))
    }

    @Test func duplicateSourceIdentityFailsClosed() {
        let duplicated = task("same", estimate: .init(duration: hours(1)))
        #expect(throws: TrustedDayCapacityError.duplicateIdentity) {
            _ = try engine.evaluate(input(tasks: [duplicated, duplicated]))
        }
    }

    @Test func invalidChronologyAndMalformedInputsFailClosed() {
        let invalidWindow = TrustedDayCapacityTimeRange(start: dayStart.addingTimeInterval(hours(3)), end: dayStart.addingTimeInterval(hours(2)))
        #expect(throws: TrustedDayCapacityError.invalidChronology) {
            _ = try engine.evaluate(input(windows: [invalidWindow]))
        }
        #expect(throws: TrustedDayCapacityError.invalidEstimate(identity("bad"))) {
            _ = try engine.evaluate(input(tasks: [task("bad", estimate: .init(duration: 0))]))
        }
        let missingCoverage = try? engine.evaluate(input(tasks: [task("foreign", source: "unconfigured", estimate: .init(duration: hours(1)))]))
        #expect(missingCoverage?.state == .indeterminate)
    }

    @Test func explicitTimezoneAndDSTSpanningDatesRemainAnAbsoluteDurationCalculation() throws {
        let calendar = Calendar(identifier: .gregorian)
        let zone = TimeZone(identifier: "America/Chicago")!
        let start = calendar.date(from: DateComponents(timeZone: zone, year: 2026, month: 3, day: 8, hour: 1))!
        let end = calendar.date(from: DateComponents(timeZone: zone, year: 2026, month: 3, day: 8, hour: 4))!
        let input = TrustedDayCapacityInput(
            featureEnabled: true,
            clock: .init(now: start, day: .init(start: start, end: end), timeZoneIdentifier: zone.identifier),
            authority: authority([source("tasks", now: start)], now: start),
            tasks: [task("dst", estimate: .init(duration: hours(1)), now: start)],
            commitments: [],
            availableWindows: [.init(identity: .init(sourceID: "tasks", objectID: "availability", revision: "1"), time: .init(start: start, end: end))],
            travelAndPreparation: [],
            boundaries: [],
            unknowns: []
        )

        let result = try engine.evaluate(input)
        #expect(result.availableDuration == hours(2))
        #expect(result.state == .feasible)
    }

    @Test func disabledFeatureCannotProduceAnAssessment() {
        #expect(throws: TrustedDayCapacityError.featureDisabled) {
            _ = try engine.evaluate(input(featureEnabled: false))
        }
    }

    @Test func emptyOrUntrustedSnapshotCoverageCannotClaimFeasibility() throws {
        let empty = try engine.evaluate(input(sources: []))
        let validSource = source("tasks")
        let expired = try engine.evaluate(TrustedDayCapacityInput(
            featureEnabled: true,
            clock: .init(now: dayStart, day: .init(start: dayStart, end: dayStart.addingTimeInterval(hours(12))), timeZoneIdentifier: "America/Chicago"),
            authority: authority([validSource], now: dayStart, expiresAt: dayStart),
            tasks: [], commitments: [],
            availableWindows: [.init(identity: identity("availability"), time: .init(start: dayStart, end: dayStart.addingTimeInterval(hours(8))))],
            travelAndPreparation: [], boundaries: [], unknowns: []
        ))

        #expect(empty.state == .indeterminate)
        #expect(expired.state == .indeterminate)
        #expect(expired.risks.contains(.staleSource(validSource.identity)))
    }

    @Test func futureDatedSnapshotCannotMintCurrentCoverage() throws {
        let future = source("tasks", now: dayStart.addingTimeInterval(hours(1)))
        let result = try engine.evaluate(TrustedDayCapacityInput(
            featureEnabled: true,
            clock: .init(now: dayStart, day: .init(start: dayStart, end: dayStart.addingTimeInterval(hours(12))), timeZoneIdentifier: "America/Chicago"),
            authority: authority([future], now: dayStart),
            tasks: [], commitments: [],
            availableWindows: [.init(identity: identity("availability"), time: .init(start: dayStart, end: dayStart.addingTimeInterval(hours(8))))],
            travelAndPreparation: [], boundaries: [], unknowns: []
        ))

        #expect(result.state == .indeterminate)
        #expect(result.risks.contains(.partialSource(future.identity)))
    }

    @Test func missingSnapshotAndRevisionMismatchFailClosed() throws {
        let validSource = source("tasks")
        let missingSnapshot = try engine.evaluate(TrustedDayCapacityInput(
            featureEnabled: true,
            clock: .init(now: dayStart, day: .init(start: dayStart, end: dayStart.addingTimeInterval(hours(12))), timeZoneIdentifier: "America/Chicago"),
            authority: authority([validSource], now: dayStart, includedSnapshotIDs: []),
            tasks: [], commitments: [],
            availableWindows: [.init(identity: identity("availability"), time: .init(start: dayStart, end: dayStart.addingTimeInterval(hours(8))))],
            travelAndPreparation: [], boundaries: [], unknowns: []
        ))
        #expect(missingSnapshot.state == .indeterminate)

        #expect(throws: TrustedDayCapacityError.unboundOrMismatchedSource) {
            _ = try engine.evaluate(input(tasks: [task("wrong-revision", estimate: .init(duration: hours(1)), now: dayStart).revising(to: "2")]))
        }
    }

    @Test func untrustedProjectionCoverageIsIndeterminateInsteadOfAValidationError() throws {
        let validSource = source("tasks")
        let duplicateCoverage = try engine.evaluate(TrustedDayCapacityInput(
            featureEnabled: true,
            clock: .init(now: dayStart, day: .init(start: dayStart, end: dayStart.addingTimeInterval(hours(12))), timeZoneIdentifier: "America/Chicago"),
            authority: authority([validSource], now: dayStart, includedSnapshotIDs: [validSource.snapshot.id, validSource.snapshot.id]),
            tasks: [], commitments: [],
            availableWindows: [.init(identity: identity("availability"), time: .init(start: dayStart, end: dayStart.addingTimeInterval(hours(8))))],
            travelAndPreparation: [], boundaries: [], unknowns: []
        ))

        #expect(duplicateCoverage.state == .indeterminate)
        #expect(duplicateCoverage.risks.contains(.unknown(.source("projection includes duplicate snapshot IDs"))))

        let malformedWindow = TrustedDayCapacityTimeRange(start: dayStart.addingTimeInterval(hours(3)), end: dayStart.addingTimeInterval(hours(2)))
        #expect(throws: TrustedDayCapacityError.invalidChronology) {
            _ = try engine.evaluate(input(windows: [malformedWindow]))
        }
    }

    @Test func evaluationDoesNotMutateInputOrSourceBoundEvidence() throws {
        let original = input(
            tasks: [task("write", estimate: .init(duration: hours(1)))],
            commitments: [commitment("meeting", start: 1, end: 2)]
        )
        let snapshot = original
        let result = try engine.evaluate(original)

        #expect(original == snapshot)
        #expect(result.evidence.sourceIdentities == snapshot.authority.sources.map(\.identity))
        #expect(result.evidence.commitmentIdentities == snapshot.commitments.map(\.identity))
    }

    private func input(
        featureEnabled: Bool = true,
        sources: [TrustedDayCapacitySource]? = nil,
        tasks: [TrustedDayCapacityTask] = [],
        commitments: [TrustedDayCapacityCommitment] = [],
        windows: [TrustedDayCapacityTimeRange]? = nil,
        travel: [TrustedDayCapacityReservedTime] = [],
        boundaries: [TrustedDayCapacityReservedTime] = []
    ) -> TrustedDayCapacityInput {
        .init(
            featureEnabled: featureEnabled,
            clock: .init(now: dayStart, day: .init(start: dayStart, end: dayStart.addingTimeInterval(hours(12))), timeZoneIdentifier: "America/Chicago"),
            authority: authority(sources ?? [source("tasks")], now: dayStart),
            tasks: tasks,
            commitments: commitments,
            availableWindows: (windows ?? [.init(start: dayStart, end: dayStart.addingTimeInterval(hours(8)))]).enumerated().map {
                .init(identity: identity("availability-\($0.offset)"), time: $0.element)
            },
            travelAndPreparation: travel,
            boundaries: boundaries,
            unknowns: []
        )
    }

    private func source(
        _ id: String,
        permission: SourcePermissionState = .authorized,
        refresh: SourceRefreshState = .current,
        completeness: SourceCompleteness = .complete,
        issue: SourceIssueReason? = nil,
        revision: String = "1",
        now: Date? = nil
    ) -> TrustedDayCapacitySource {
        let observedAt = now ?? dayStart
        let scope = ConfiguredSourceScope(
            id: .init(rawValue: id),
            adapterKind: .calendar,
            exactSourceIdentity: .init(rawValue: id),
            displayName: id
        )
        return .init(snapshot: .init(
            id: UUID(),
            adapterKind: .calendar,
            configuredScope: scope,
            permissionState: permission,
            refreshState: refresh,
            completeness: completeness,
            observedAt: observedAt,
            lastSuccessfulObservationAt: refresh == .current ? observedAt : nil,
            retainedEvidencePolicy: refresh == .current && permission == .authorized ? .doNotDisplay : .labeledLastKnown,
            issueReason: issue,
            recoveryRoute: .none,
            sourceVersion: revision,
            evidenceIDs: []
        ))
    }

    private func authority(
        _ sources: [TrustedDayCapacitySource],
        now: Date,
        includedSnapshotIDs: [UUID]? = nil,
        expiresAt: Date? = nil,
        safetyCoverage: SafetyCoverage = .complete,
        viewCompleteness: ViewCompleteness = .current
    ) -> TrustedDayCapacitySourceAuthority {
        .init(projection: .init(
            id: UUID(),
            dayViewID: .init(rawValue: UUID()),
            includedSnapshotIDs: includedSnapshotIDs ?? sources.map(\.snapshot.id),
            sourceStatuses: sources.map { snapshot in
                .init(configuredScope: snapshot.snapshot.configuredScope, permissionState: snapshot.snapshot.permissionState, refreshState: snapshot.snapshot.refreshState, completeness: snapshot.snapshot.completeness, lastSuccessfulObservationAt: snapshot.snapshot.lastSuccessfulObservationAt, retainedEvidencePolicy: snapshot.snapshot.retainedEvidencePolicy, issueReason: snapshot.snapshot.issueReason, recoveryRoute: snapshot.snapshot.recoveryRoute)
            },
            relationshipIDs: [],
            visibleEvidenceIDs: [],
            excludedSourceCount: 0,
            affectedItemCount: .init(state: .known, value: 0),
            crossViewConflictDisclosures: [],
            unresolvedRelationshipIDs: [],
            viewCompleteness: viewCompleteness,
            safetyCoverage: safetyCoverage,
            generatedAt: now,
            expiresAt: expiresAt ?? now.addingTimeInterval(hours(1))
        ), sources: sources)
    }

    private func identity(_ id: String, source: String = "tasks") -> TrustedDayCapacityExternalIdentity {
        .init(sourceID: source, objectID: id, revision: "1")
    }

    private func task(
        _ id: String,
        source: String = "tasks",
        estimate: TrustedDayCapacityEstimate?,
        due: Date? = nil,
        doAt: Date? = nil,
        deadline: Date? = nil,
        priority: TrustedDayCapacityPriority? = nil,
        dependencies: [TrustedDayCapacityTaskIdentity] = [],
        project: String? = nil,
        context: String? = nil,
        assignee: String? = nil,
        authority: TrustedDayCapacityCompletionAuthority = .personOnly,
        now: Date? = nil
    ) -> TrustedDayCapacityTask {
        .init(identity: identity(id, source: source), dueAt: due, doAt: doAt, hardDeadline: deadline, estimate: estimate, priority: priority, dependencies: dependencies, project: project, context: context, assignee: assignee, completionAuthority: authority)
    }

    private func commitment(_ id: String, source: String = "tasks", start: Int, end: Int) -> TrustedDayCapacityCommitment {
        .init(identity: identity(id, source: source), kind: .fixed, time: .init(start: dayStart.addingTimeInterval(hours(Double(start))), end: dayStart.addingTimeInterval(hours(Double(end)))))
    }

    private func reserved(_ id: String, source: String = "tasks", start: Int, end: Int) -> TrustedDayCapacityReservedTime {
        .init(identity: identity(id, source: source), time: .init(start: dayStart.addingTimeInterval(hours(Double(start))), end: dayStart.addingTimeInterval(hours(Double(end)))))
    }

    private func hours(_ value: Double) -> TimeInterval { value * 3_600 }
}

private extension TrustedDayCapacityTask {
    func revising(to revision: String) -> Self {
        .init(identity: .init(sourceID: identity.sourceID, objectID: identity.objectID, revision: revision), dueAt: dueAt, doAt: doAt, hardDeadline: hardDeadline, estimate: estimate, priority: priority, dependencies: dependencies, project: project, context: context, assignee: assignee, completionAuthority: completionAuthority)
    }
}
