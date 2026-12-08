import XCTest
@testable import Minder

@MainActor
final class TrustedProjectionTests: XCTestCase {
    func testWorkMembershipFiltersBeforePresentationAndKeepsOwnedTask() {
        let work = source("work", "Work")
        let family = source("family", "Private family")
        let workRecord = record("work-event", source: work.id, hour: 9)
        let familyRecord = record("family-event", source: family.id, hour: 9)
        let result = TrustedTodayProjector.project(.init(
            configuredSources: [work, family], activeDayView: view(.exact([work.id])), temporaryFilters: .init(),
            sourceInputs: [input(work, records: [workRecord]), input(family, records: [familyRecord])],
            ownedRecords: [.init(item: .minder(MinderActivity(title: "Task", scheduleKind: .task, emoji: "✓", colorRaw: ActivityColor.berry.rawValue)), person: nil, category: nil, kind: .minderTask)],
            relationships: [], readinessPlans: [], projectionID: UUID(uuidString: "00000000-0000-0000-0000-000000000001")!, now: date(8)
        ))
        XCTAssertEqual(result.timelineItems.map(\.title), ["work-event", "Task"])
        XCTAssertEqual(result.projection.viewCompleteness, .current)
        XCTAssertEqual(result.projection.safetyCoverage, .complete)
        XCTAssertEqual(result.projection.excludedSourceCount, 1)
    }

    func testExcludedPrivateFailureLimitsSafetyWithoutChangingActiveView() {
        let work = source("work", "Work")
        let family = source("family", "Private family")
        let result = TrustedTodayProjector.project(.init(
            configuredSources: [work, family], activeDayView: view(.exact([work.id])), temporaryFilters: .init(),
            sourceInputs: [input(work, records: [record("work", source: work.id, hour: 9)]), input(family, records: [], state: .failed, completeness: .unavailable)], ownedRecords: [], relationships: [], readinessPlans: [], projectionID: UUID(), now: date(8)
        ))
        XCTAssertEqual(result.projection.viewCompleteness, .current)
        XCTAssertEqual(result.projection.safetyCoverage, .limited)
        let status = SourceStatusPresentation.make(projection: result.projection, activeViewName: "Work")
        XCTAssertEqual(status.kind, .limited)
        XCTAssertFalse(status.title.contains("Private family"))
    }

    func testTemporaryFilterDoesNotAlterDayViewMembershipAndInformationalCannotLead() {
        let work = source("work", "Work")
        let info = record("note", source: work.id, hour: 9, role: .reference)
        var filters = TrustedDayTemporaryFilters(); filters.category = "Reference"
        let result = TrustedTodayProjector.project(.init(configuredSources: [work], activeDayView: view(.exact([work.id])), temporaryFilters: filters, sourceInputs: [input(work, records: [info])], ownedRecords: [], relationships: [], readinessPlans: [], projectionID: UUID(), now: date(8)))
        XCTAssertEqual(result.timelineItems.count, 1)
        XCTAssertTrue(result.priorityTimelineItems.isEmpty)
        XCTAssertEqual(result.informationalTimelineItems.count, 1)
    }

    func testMissingOrDuplicateConfiguredInputFailsClosedAndIgnoresUnconfiguredInput() {
        let work = source("work", "Work"); let family = source("family", "Private family")
        let rogue = source("rogue", "Not configured")
        let result = project(sources: [work, family], view: view(.allConfigured), inputs: [input(work, records: []), input(work, records: []), input(rogue, records: [])])
        XCTAssertEqual(result.projection.viewCompleteness, .partial)
        XCTAssertEqual(result.projection.safetyCoverage, .limited)
        XCTAssertEqual(result.projection.sourceStatuses.map(\.configuredScope.id), [family.id, work.id])
    }

    func testRefreshingEvidenceNeverRendersAsCurrentEvenWhenMarkedComplete() {
        let work = source("work", "Work")
        let result = project(sources: [work], view: view(.allConfigured), inputs: [input(work, records: [record("retained", source: work.id, hour: 9)], state: .refreshing)])
        XCTAssertTrue(result.timelineItems.isEmpty)
        XCTAssertEqual(result.projection.viewCompleteness, .partial)
        XCTAssertEqual(result.projection.safetyCoverage, .limited)
        let status = SourceStatusPresentation.make(projection: result.projection, activeViewName: "All")
        XCTAssertEqual(status.kind, .partial)
        XCTAssertTrue(status.title.contains("is refreshing"))
    }

    func testProjectionIDIsStableAndInvalidDayViewFailsClosed() {
        let work = source("work", "Work"); let id = UUID(uuidString: "00000000-0000-0000-0000-000000000007")!
        let invalid = DayView(id: .init(rawValue: UUID()), name: "Broken", kind: .saved, membership: .allConfigured, sortOrder: 0, createdAt: .distantPast, updatedAt: .distantPast)
        let a = project(sources: [work], view: invalid, inputs: [input(work, records: [])], id: id)
        let b = project(sources: [work], view: invalid, inputs: [input(work, records: [])], id: id)
        XCTAssertEqual(a.projection.id, b.projection.id)
        XCTAssertEqual(a.projection.viewCompleteness, .partial)
    }

    func testNilUnknownAndScopeSwappedEvidenceNeverSurface() {
        let work = source("work", "Work"); let family = source("family", "Family")
        let swapped = record("family", source: family.id, hour: 9)
        let nilEvidence = TrustedTodayProjector.Record(item: swapped.item, evidenceID: nil, configuredSourceScopeID: work.id, person: "Nino", category: "Work", kind: .calendarEvent)
        let unknown = TrustedTodayProjector.Record(item: swapped.item, evidenceID: .init(rawValue: UUID()), configuredSourceScopeID: work.id, person: "Nino", category: "Work", kind: .calendarEvent)
        let swappedResult = project(sources: [work, family], view: view(.exact([work.id])), inputs: [input(work, records: [swapped]), input(family, records: [])])
        let nilResult = project(sources: [work], view: view(.allConfigured), inputs: [input(work, records: [nilEvidence], evidence: [])])
        let unknownResult = project(sources: [work], view: view(.allConfigured), inputs: [input(work, records: [unknown], evidence: [])])
        XCTAssertTrue(swappedResult.timelineItems.isEmpty)
        XCTAssertTrue(nilResult.timelineItems.isEmpty)
        XCTAssertTrue(unknownResult.timelineItems.isEmpty)
    }

    func testCoverageCountIsUnknownWhenActiveOrExcludedCoverageDegrades() {
        let work = source("work", "Work"); let family = source("family", "Family")
        let degradedExcluded = project(sources: [work, family], view: view(.exact([work.id])), inputs: [input(work, records: []), input(family, records: [], state: .failed, completeness: .unavailable)])
        let healthyExcluded = project(sources: [work, family], view: view(.exact([work.id])), inputs: [input(work, records: []), input(family, records: [record("family", source: family.id, hour: 10)])])
        XCTAssertEqual(degradedExcluded.projection.affectedItemCount.state, .unknown)
        XCTAssertEqual(healthyExcluded.projection.affectedItemCount.state, .known)
        XCTAssertEqual(healthyExcluded.projection.affectedItemCount.value, 1)
    }

    func testAdapterShapedRefreshingPartialIsNotCurrentEnough() {
        let work = source("work", "Work")
        let result = project(sources: [work], view: view(.allConfigured), inputs: [input(work, records: [], state: .refreshing, completeness: .partial)])
        XCTAssertEqual(result.projection.viewCompleteness, .partial)
        XCTAssertEqual(result.projection.safetyCoverage, .limited)
    }

    func testFailedRemovedAndDeniedSourceRecordsNeverRenderAsOrdinaryCards() {
        let work = source("work", "Work")
        let cases: [TrustedTodayProjector.SourceInput] = [
            input(work, records: [record("failed", source: work.id, hour: 9)], state: .failed, completeness: .unavailable),
            input(work, records: [record("removed", source: work.id, hour: 9)], state: .removed, completeness: .unavailable),
            input(work, records: [record("denied", source: work.id, hour: 9)], permission: .denied)
        ]

        for sourceInput in cases {
            let result = project(sources: [work], view: view(.allConfigured), inputs: [sourceInput])
            XCTAssertTrue(result.timelineItems.isEmpty)
            XCTAssertEqual(result.projection.viewCompleteness, .partial)
            XCTAssertEqual(result.projection.safetyCoverage, .limited)
        }
    }

    func testDayViewWithUnconfiguredMembershipFailsClosed() {
        let work = source("work", "Work")
        let removedID = ConfiguredSourceScopeID(rawValue: "removed")
        let result = project(
            sources: [work],
            view: view(.exact([work.id, removedID])),
            inputs: [input(work, records: [record("work", source: work.id, hour: 9)])]
        )

        XCTAssertTrue(result.timelineItems.isEmpty)
        XCTAssertEqual(result.projection.viewCompleteness, .partial)
        XCTAssertEqual(result.projection.safetyCoverage, .complete)
    }

    func testFutureObservedSourceInputFailsClosed() {
        let work = source("work", "Work")
        let result = project(
            sources: [work],
            view: view(.allConfigured),
            inputs: [input(work, records: [record("future", source: work.id, hour: 9)], observedAt: date(9))],
            now: date(8)
        )

        XCTAssertTrue(result.timelineItems.isEmpty)
        XCTAssertEqual(result.projection.viewCompleteness, .partial)
        XCTAssertEqual(result.projection.safetyCoverage, .limited)
    }

    func testDuplicateConfigurationAndCrossSourceEvidenceCollisionsFailClosed() {
        let work = source("work", "Work")
        let family = source("family", "Family")
        let duplicateConfiguration = project(
            sources: [work, work],
            view: view(.allConfigured),
            inputs: [input(work, records: [record("work", source: work.id, hour: 9)])]
        )
        XCTAssertTrue(duplicateConfiguration.timelineItems.isEmpty)
        XCTAssertEqual(duplicateConfiguration.projection.sourceStatuses.count, 1)
        XCTAssertEqual(duplicateConfiguration.projection.viewCompleteness, .partial)
        XCTAssertEqual(duplicateConfiguration.projection.safetyCoverage, .limited)

        let collidingID = SourceEvidenceID(rawValue: uuid(90))
        let workRecord = record("work", source: work.id, hour: 9, evidenceID: collidingID)
        let familyRecord = record("family", source: family.id, hour: 10, evidenceID: collidingID)
        let collision = project(
            sources: [work, family],
            view: view(.allConfigured),
            inputs: [input(work, records: [workRecord]), input(family, records: [familyRecord])]
        )
        XCTAssertTrue(collision.timelineItems.isEmpty)
        XCTAssertEqual(collision.projection.viewCompleteness, .partial)
        XCTAssertEqual(collision.projection.safetyCoverage, .limited)
        XCTAssertEqual(collision.projection.affectedItemCount.state, .unknown)

        let workDuplicate = record("same-item", source: work.id, hour: 9, calendarIdentifier: "shared-calendar")
        let familyDuplicate = record("same-item", source: family.id, hour: 9, calendarIdentifier: "shared-calendar")
        XCTAssertEqual(workDuplicate.item.id, familyDuplicate.item.id)
        let itemCollision = project(
            sources: [work, family],
            view: view(.allConfigured),
            inputs: [input(work, records: [workDuplicate]), input(family, records: [familyDuplicate])]
        )
        XCTAssertTrue(itemCollision.timelineItems.isEmpty)
        XCTAssertEqual(itemCollision.projection.viewCompleteness, .partial)
        XCTAssertEqual(itemCollision.projection.safetyCoverage, .limited)
    }

    func testOwnedTasksAndUnscheduledActivitiesSurviveTemporarySourceFilters() {
        let work = source("work", "Work")
        var filters = TrustedDayTemporaryFilters()
        filters.person = "Someone else"
        filters.category = "Missing"
        filters.recordKind = .tripSegment
        let owned: [TrustedTodayProjector.OwnedRecord] = [
            .init(item: .minder(MinderActivity(title: "Unscheduled", scheduleKind: .unscheduled)), person: "Nino", category: "Work", kind: .minderActivity),
            .init(item: .minder(MinderActivity(title: "Task", scheduleKind: .task)), person: "Nino", category: "Work", kind: .minderTask),
            .init(item: .minder(MinderActivity(title: "Scheduled", scheduleKind: .timed, start: date(10), end: date(11))), person: "Nino", category: "Work", kind: .minderActivity)
        ]
        let result = project(
            sources: [work],
            view: view(.allConfigured),
            inputs: [input(work, records: [])],
            filters: filters,
            owned: owned
        )

        XCTAssertEqual(Set(result.timelineItems.map(\.title)), ["Unscheduled", "Task"])
    }

    func testForeignSourceItemCannotMasqueradeAsMinderOwnedTask() {
        let work = source("work", "Work")
        let foreign = record("private-source-item", source: work.id, hour: 9)
        let result = project(
            sources: [work],
            view: view(.allConfigured),
            inputs: [input(work, records: [])],
            owned: [.init(item: foreign.item, person: nil, category: nil, kind: .minderTask)]
        )

        XCTAssertTrue(result.timelineItems.isEmpty)
        XCTAssertEqual(result.projection.viewCompleteness, .current)
    }

    func testReviewedSameRelatedAndKeepSeparateRoutesComposeWithoutReinterpretingEvidence() {
        let work = source("work", "Work")
        let family = source("family", "Family")
        let workInput = input(work, records: [record("work", source: work.id, hour: 9)])
        let familyInput = input(family, records: [record("family", source: family.id, hour: 9)])
        let evidence = workInput.evidence + familyInput.evidence
        let memberIDs = evidence.map(\.id)

        let same = project(
            sources: [work, family],
            view: view(.allConfigured),
            inputs: [workInput, familyInput],
            relationships: [.init(id: uuid(101), memberEvidenceIDs: memberIDs, policyInput: reviewedPolicy(evidence: evidence, relationship: .sameCommitment, choice: .showTogether, seed: 101))]
        )
        XCTAssertEqual(same.cards.count, 1)
        XCTAssertEqual(same.cards.first?.relationshipPresentation, .together)
        XCTAssertEqual(same.cards.first?.memberItems.count, 2)
        XCTAssertEqual(same.cards.first?.memberEvidenceIDs.count, 2)

        let related = project(
            sources: [work, family],
            view: view(.allConfigured),
            inputs: [workInput, familyInput],
            relationships: [.init(id: uuid(102), memberEvidenceIDs: memberIDs, policyInput: reviewedPolicy(evidence: evidence, relationship: .related, choice: .linkRelated, seed: 102))]
        )
        XCTAssertEqual(related.cards.count, 2)
        XCTAssertTrue(related.cards.allSatisfy { $0.relationshipPresentation == .linkedDistinctRows })
        XCTAssertTrue(related.cards.allSatisfy { $0.memberItems.count == 1 })

        let separate = project(
            sources: [work, family],
            view: view(.allConfigured),
            inputs: [workInput, familyInput],
            relationships: [.init(id: uuid(103), memberEvidenceIDs: memberIDs, policyInput: reviewedPolicy(evidence: evidence, relationship: .separate, choice: .keepSeparate, seed: 103))]
        )
        XCTAssertEqual(separate.cards.count, 2)
        XCTAssertTrue(separate.cards.allSatisfy { $0.relationshipPresentation == .separateRows })
        XCTAssertTrue(separate.cards.allSatisfy { $0.memberItems.count == 1 })
    }

    func testTrustedTodaySelectorLeavesTheExactLegacyHierarchyInAuthorityWhenFlagIsOff() {
        let work = source("work", "Work")
        let trusted = project(
            sources: [work],
            view: view(.allConfigured),
            inputs: [input(work, records: [record("trusted", source: work.id, hour: 9)])]
        )
        let legacyItem = record("legacy", source: work.id, hour: 10).item
        let legacyPresentation = TodayTravelDuplicateResolver.resolve([legacyItem])
        let task = MinderActivity(id: uuid(151), title: "Task", scheduleKind: .task)
        let unscheduled = MinderActivity(id: uuid(152), title: "Unscheduled", scheduleKind: .unscheduled)

        let selection = TrustedTodayPresentationSelector.select(
            legacyPresentation: legacyPresentation,
            legacyTasks: [task],
            legacyUnscheduledActivities: [unscheduled],
            flags: .init(),
            trustedProjection: trusted,
            selectedDay: date(8),
            referenceDate: date(8)
        )

        XCTAssertEqual(selection.authority, .legacy)
        XCTAssertEqual(selection.presentation.items.map(\.id), legacyPresentation.items.map(\.id))
        XCTAssertEqual(
            selection.presentation.items.flatMap { selection.presentation.members(for: $0).map(\.id) },
            legacyPresentation.items.flatMap { legacyPresentation.members(for: $0).map(\.id) }
        )
        XCTAssertTrue(selection.tasks.first === task)
        XCTAssertTrue(selection.unscheduledActivities.first === unscheduled)
    }

    func testTrustedTodaySelectorTakesOverOnceAndPreservesExactMembersAndAlwaysVisibleLocalRows() throws {
        let work = source("work", "Work")
        let family = source("family", "Family")
        let workInput = input(work, records: [record("work-copy", source: work.id, hour: 9)])
        let familyInput = input(family, records: [record("family-copy", source: family.id, hour: 9)])
        let evidence = workInput.evidence + familyInput.evidence
        let task = MinderActivity(id: uuid(153), title: "Task", scheduleKind: .task)
        let unscheduled = MinderActivity(id: uuid(154), title: "Unscheduled", scheduleKind: .unscheduled)
        let scheduled = MinderActivity(id: uuid(155), title: "Scheduled", scheduleKind: .timed, start: date(11), end: date(12))
        let trusted = project(
            sources: [work, family],
            view: view(.allConfigured),
            inputs: [workInput, familyInput],
            owned: [
                .init(item: .minder(task), person: nil, category: nil, kind: .minderTask),
                .init(item: .minder(unscheduled), person: nil, category: nil, kind: .minderActivity),
                .init(item: .minder(scheduled), person: nil, category: nil, kind: .minderActivity)
            ],
            relationships: [.init(
                id: uuid(156),
                memberEvidenceIDs: evidence.map(\.id),
                policyInput: reviewedPolicy(
                    evidence: evidence,
                    relationship: .sameCommitment,
                    choice: .showTogether,
                    seed: 156
                )
            )]
        )
        // The reviewed relationship groups the two calendar rows visually, but
        // takeover is safe because its expanded members exactly match legacy.
        let legacyPresentation = TodayTravelDuplicateResolver.resolve([
            workInput.records[0].item,
            familyInput.records[0].item,
            .minder(scheduled)
        ])

        let selection = TrustedTodayPresentationSelector.select(
            legacyPresentation: legacyPresentation,
            legacyTasks: [task],
            legacyUnscheduledActivities: [unscheduled],
            flags: .init(trustedProjectionEnabled: true),
            trustedProjection: trusted,
            selectedDay: date(8),
            referenceDate: date(8)
        )

        XCTAssertEqual(selection.authority, .trustedProjection)
        XCTAssertEqual(selection.presentation.items.count, 2)
        let grouped = try XCTUnwrap(selection.presentation.items.first {
            selection.presentation.sourceCount(for: $0) == 2
        })
        XCTAssertEqual(selection.presentation.sourceLabels(for: grouped), ["family", "work"])
        XCTAssertEqual(selection.presentation.members(for: grouped).map(\.title).sorted(), ["family-copy", "work-copy"])
        XCTAssertEqual(selection.tasks.map(\.id), [task.id])
        XCTAssertEqual(selection.unscheduledActivities.map(\.id), [unscheduled.id])
    }

    func testTrustedTodaySelectorAppendsOnlyValidatedImportedTasksWithoutChangingLegacyTimeline() {
        let work = source("work", "Work")
        let reminders = source("reminders", "Personal reminders", adapterKind: .reminders)
        let calendar = record("Work meeting", source: work.id, hour: 9)
        let imported = taskRecord("Pay bill", stableID: "reminder-1", source: reminders.id, hour: 10)
        let legacy = TodayTravelDuplicateResolver.resolve([calendar.item])
        let trusted = project(
            sources: [work, reminders],
            view: view(.allConfigured),
            inputs: [input(work, records: [calendar]), input(reminders, records: [imported])]
        )

        let selection = TrustedTodayPresentationSelector.select(
            legacyPresentation: legacy,
            legacyTasks: [],
            legacyUnscheduledActivities: [],
            flags: .init(trustedProjectionEnabled: true),
            trustedProjection: trusted,
            selectedDay: date(8),
            referenceDate: date(8)
        )

        XCTAssertEqual(selection.authority, .trustedProjection)
        XCTAssertEqual(selection.presentation.items.filter { $0.id == calendar.item.id }.count, 1)
        func legacySignature(_ items: [TodayCardItem]) -> [String] {
            items.map { item in
                [
                    item.id,
                    item.displayTitle,
                    item.provenanceLabel,
                    String(item.sortDate.timeIntervalSinceReferenceDate),
                    item.end.map { String($0.timeIntervalSinceReferenceDate) } ?? "none"
                ].joined(separator: "|")
            }
        }
        XCTAssertEqual(
            legacySignature(selection.presentation.members(for: calendar.item)),
            legacySignature(legacy.members(for: calendar.item))
        )
        XCTAssertEqual(selection.presentation.items.filter { $0.id == imported.item.id }.count, 1)
        XCTAssertEqual(selection.presentation.members(for: imported.item).map(\.id), [imported.item.id])
    }

    func testTrustedTodaySelectorFallsBackForMissingDuplicateOrCollidingImportedTaskAuthority() {
        let work = source("work", "Work")
        let first = source("reminders-1", "Personal", adapterKind: .reminders)
        let second = source("reminders-2", "Household", adapterKind: .reminders)
        let calendar = record("Work meeting", source: work.id, hour: 9)
        let legacy = TodayTravelDuplicateResolver.resolve([calendar.item])
        let enabled = TrustedDayFeatureFlags(trustedProjectionEnabled: true)

        func authority(for sources: [ConfiguredSourceScope], inputs: [TrustedTodayProjector.SourceInput]) -> TodayPresentationSelection.Authority {
            TrustedTodayPresentationSelector.select(
                legacyPresentation: legacy,
                legacyTasks: [],
                legacyUnscheduledActivities: [],
                flags: enabled,
                trustedProjection: project(sources: sources, view: view(.allConfigured), inputs: inputs),
                selectedDay: date(8),
                referenceDate: date(8)
            ).authority
        }

        let missing = input(first, records: [], state: .removed)
        XCTAssertEqual(authority(for: [work, first], inputs: [input(work, records: [calendar]), missing]), .legacy)

        let duplicate = taskRecord("Pay bill", stableID: "duplicate", source: first.id, hour: 10)
        XCTAssertEqual(authority(for: [work, first], inputs: [input(work, records: [calendar]), input(first, records: [duplicate, duplicate])]), .legacy)

        let firstTask = taskRecord("Pay bill", stableID: "collision", source: first.id, hour: 10)
        let secondTask = taskRecord("Pay bill", stableID: "collision", source: second.id, hour: 10)
        XCTAssertEqual(authority(for: [work, first, second], inputs: [input(work, records: [calendar]), input(first, records: [firstTask]), input(second, records: [secondTask])]), .legacy)
    }

    func testTrustedTodaySelectorFallsBackForMissingExtraDuplicateAndChangedTimelineMembers() {
        let work = source("work", "Work")
        let calendarRecord = record("Calendar", source: work.id, hour: 9)
        let scheduled = MinderActivity(
            id: uuid(160),
            title: "Timed",
            scheduleKind: .timed,
            start: date(11),
            end: date(12),
            createdAt: date(7),
            updatedAt: date(8)
        )
        let allDay = MinderActivity(
            id: uuid(167),
            title: "All day",
            scheduleKind: .allDay,
            start: date(8),
            createdAt: date(7),
            updatedAt: date(8)
        )
        let trusted = project(
            sources: [work],
            view: view(.allConfigured),
            inputs: [input(work, records: [calendarRecord])],
            owned: [
                .init(item: .minder(scheduled), person: "Nino", category: nil, kind: .minderActivity),
                .init(item: .minder(allDay), person: "Nino", category: nil, kind: .minderActivity)
            ]
        )
        let enabled = TrustedDayFeatureFlags(trustedProjectionEnabled: true)
        let exactLegacy = TodayTravelDuplicateResolver.resolve([calendarRecord.item, .minder(scheduled), .minder(allDay)])
        XCTAssertEqual(
            TrustedTodayPresentationSelector.select(
                legacyPresentation: exactLegacy,
                legacyTasks: [],
                legacyUnscheduledActivities: [],
                flags: enabled,
                trustedProjection: trusted,
                selectedDay: date(8),
                referenceDate: date(8)
            ).authority,
            .trustedProjection
        )

        let extra = record("Extra", source: work.id, hour: 13).item
        let changedTimed = MinderActivity(
            id: scheduled.id,
            title: "Timed, edited locally",
            scheduleKind: .timed,
            start: scheduled.start,
            end: scheduled.end,
            createdAt: scheduled.createdAt,
            updatedAt: scheduled.updatedAt
        )
        let changedAllDay = MinderActivity(
            id: allDay.id,
            title: allDay.title,
            scheduleKind: .allDay,
            start: allDay.start,
            emoji: "📌",
            createdAt: allDay.createdAt,
            updatedAt: allDay.updatedAt
        )
        let cases: [TodayTravelDuplicateResolution] = [
            TodayTravelDuplicateResolver.resolve([calendarRecord.item]),
            TodayTravelDuplicateResolver.resolve([calendarRecord.item, .minder(scheduled), .minder(allDay), extra]),
            TodayTravelDuplicateResolver.resolve([calendarRecord.item, .minder(scheduled), .minder(allDay), calendarRecord.item]),
            TodayTravelDuplicateResolver.resolve([calendarRecord.item, .minder(changedTimed), .minder(allDay)]),
            TodayTravelDuplicateResolver.resolve([calendarRecord.item, .minder(scheduled), .minder(changedAllDay)])
        ]

        for legacy in cases {
            let selection = TrustedTodayPresentationSelector.select(
                legacyPresentation: legacy,
                legacyTasks: [],
                legacyUnscheduledActivities: [],
                flags: enabled,
                trustedProjection: trusted,
                selectedDay: date(8),
                referenceDate: date(8)
            )
            XCTAssertEqual(selection.authority, .legacy)
        }
    }

    /// Two calendars carrying one flight collapse into one card on the
    /// existing Today (#26). With no reviewed relationship the projection shows
    /// them as two rows, so it may not take over even though its members match.
    func testTrustedTodaySelectorFallsBackWhenTakeoverWouldSplitACombinedLegacyRow() {
        let work = source("work", "Work")
        let family = source("family", "Family")
        let workCopy = record("Flight to Chicago (UA 1342)", source: work.id, hour: 9)
        let familyCopy = record("Flight to Chicago (UA 1342)", source: family.id, hour: 9)
        let trusted = project(
            sources: [work, family],
            view: view(.allConfigured),
            inputs: [input(work, records: [workCopy]), input(family, records: [familyCopy])]
        )
        XCTAssertEqual(trusted.cards.count, 2)

        func select(_ legacy: TodayTravelDuplicateResolution) -> TodayPresentationSelection {
            TrustedTodayPresentationSelector.select(
                legacyPresentation: legacy,
                legacyTasks: [],
                legacyUnscheduledActivities: [],
                flags: .init(trustedProjectionEnabled: true),
                trustedProjection: trusted,
                selectedDay: date(8),
                referenceDate: date(8)
            )
        }

        let combined = TodayTravelDuplicateResolver.resolve([workCopy.item, familyCopy.item])
        XCTAssertEqual(combined.items.count, 1)
        let selection = select(combined)
        XCTAssertEqual(selection.authority, .legacy)
        XCTAssertEqual(selection.legacyFallbackReason, .exactPresentationMismatch)
        XCTAssertEqual(selection.presentation.items.count, 1)

        // Control: the same two rows, shown separately on the existing Today,
        // may be replaced. Only the grouping differs between the two cases.
        let separate = TodayTravelDuplicateResolution(items: [workCopy.item, familyCopy.item], membersByPrimaryID: [:])
        XCTAssertEqual(select(separate).authority, .trustedProjection)
    }

    func testTrustedTodaySelectorRequiresExactImportedAppearanceAndReviewedDestination() {
        let work = source("work", "Work")
        let start = date(9)
        let original = ActivityOccurrence(
            id: .init(calendarIdentifier: "work", sourceEventIdentifier: "flight", occurrenceStart: start),
            childName: "Nino",
            emoji: "✈️",
            color: .sky,
            title: "UA 123",
            start: start,
            end: date(11),
            locationName: "Airport",
            locationAddress: "Raw terminal text",
            packingItems: ["Passport"],
            notes: ["Arrive early"],
            sourceCalendarTitle: "Work",
            exactDestination: .init(name: "ORD", displayAddress: "10000 W O'Hare Ave", latitude: 41.9742, longitude: -87.9073)
        )
        let trustedRecord = TrustedTodayProjector.Record(
            item: .calendar(original),
            evidenceID: .init(rawValue: uuid(161)),
            configuredSourceScopeID: work.id,
            person: "Nino",
            category: "Work",
            kind: .calendarEvent
        )
        let trusted = project(sources: [work], view: view(.allConfigured), inputs: [input(work, records: [trustedRecord])])
        let enabled = TrustedDayFeatureFlags(trustedProjectionEnabled: true)

        let exact = TrustedTodayPresentationSelector.select(
            legacyPresentation: TodayTravelDuplicateResolver.resolve([.calendar(original)]),
            legacyTasks: [],
            legacyUnscheduledActivities: [],
            flags: enabled,
            trustedProjection: trusted,
            selectedDay: date(8),
            referenceDate: date(8)
        )
        XCTAssertEqual(exact.authority, .trustedProjection)

        func assertLegacy(_ changed: ActivityOccurrence, file: StaticString = #filePath, line: UInt = #line) {
            let selection = TrustedTodayPresentationSelector.select(
                legacyPresentation: TodayTravelDuplicateResolver.resolve([.calendar(changed)]),
                legacyTasks: [],
                legacyUnscheduledActivities: [],
                flags: enabled,
                trustedProjection: trusted,
                selectedDay: date(8),
                referenceDate: date(8)
            )
            XCTAssertEqual(selection.authority, .legacy, file: file, line: line)
        }

        let changedAppearanceOnly = ActivityOccurrence(
            id: original.id,
            childName: original.childName,
            emoji: "🛫",
            color: .berry,
            title: original.title,
            start: original.start,
            end: original.end,
            locationName: original.locationName,
            locationAddress: original.locationAddress,
            packingItems: original.packingItems,
            notes: original.notes,
            sourceCalendarTitle: original.sourceCalendarTitle,
            sourceAttentionRole: original.sourceAttentionRole,
            isAllDay: original.isAllDay,
            sourceStatus: original.sourceStatus,
            exactDestination: original.exactDestination
        )
        assertLegacy(changedAppearanceOnly)

        let changedDestinationOnly = ActivityOccurrence(
            id: original.id,
            childName: original.childName,
            emoji: original.emoji,
            color: original.color,
            title: original.title,
            start: original.start,
            end: original.end,
            locationName: original.locationName,
            locationAddress: original.locationAddress,
            packingItems: original.packingItems,
            notes: original.notes,
            sourceCalendarTitle: original.sourceCalendarTitle,
            sourceAttentionRole: original.sourceAttentionRole,
            isAllDay: original.isAllDay,
            sourceStatus: original.sourceStatus,
            exactDestination: .init(name: "ORD", displayAddress: "Reviewed gate", latitude: 41.9742, longitude: -87.9073)
        )
        assertLegacy(changedDestinationOnly)

        let changedAppearanceAndDestination = ActivityOccurrence(
            id: original.id,
            childName: original.childName,
            emoji: "🛫",
            color: .berry,
            title: original.title,
            start: original.start,
            end: original.end,
            locationName: original.locationName,
            locationAddress: original.locationAddress,
            packingItems: original.packingItems,
            notes: original.notes,
            sourceCalendarTitle: original.sourceCalendarTitle,
            sourceAttentionRole: original.sourceAttentionRole,
            isAllDay: original.isAllDay,
            sourceStatus: original.sourceStatus,
            exactDestination: changedDestinationOnly.exactDestination
        )
        assertLegacy(changedAppearanceAndDestination)
    }

    func testTrustedTodaySelectorPreservesSelectedPersonAndReviewedTripTimelineExactly() throws {
        let work = source("work", "Work")
        let nino = record("Nino meeting", source: work.id, hour: 9)
        let other = TrustedTodayProjector.Record(
            item: .calendar(ActivityOccurrence(
                id: .init(calendarIdentifier: "work", sourceEventIdentifier: "other", occurrenceStart: date(10)),
                childName: "Other person",
                emoji: "•",
                color: .berry,
                title: "Other meeting",
                start: date(10),
                end: date(11),
                locationName: nil,
                locationAddress: nil,
                packingItems: [],
                notes: [],
                sourceCalendarTitle: "Work"
            )),
            evidenceID: .init(rawValue: uuid(162)),
            configuredSourceScopeID: work.id,
            person: "Other person",
            category: "Work",
            kind: .calendarEvent
        )
        let reviewedTrip = try tripProjection(id: uuid(163), title: "ORD to EWR", start: date(9))
        let tripRecord = TrustedTodayProjector.Record(
            item: .trip(reviewedTrip),
            evidenceID: .init(rawValue: uuid(164)),
            configuredSourceScopeID: work.id,
            person: nil,
            category: nil,
            kind: .tripSegment
        )
        var personFilter = TrustedDayTemporaryFilters()
        personFilter.person = "Nino"
        let selectedPersonProjection = project(
            sources: [work],
            view: view(.allConfigured),
            // Trips have no person. A selected-person legacy timeline has no
            // Trip row, and the filtered projection must preserve that fact.
            inputs: [input(work, records: [nino, other, tripRecord])],
            filters: personFilter
        )
        let enabled = TrustedDayFeatureFlags(trustedProjectionEnabled: true)
        XCTAssertEqual(
            TrustedTodayPresentationSelector.select(
                legacyPresentation: TodayTravelDuplicateResolver.resolve([nino.item]),
                legacyTasks: [],
                legacyUnscheduledActivities: [],
                flags: enabled,
                trustedProjection: selectedPersonProjection,
                selectedDay: date(8),
                referenceDate: date(8)
            ).authority,
            .trustedProjection
        )
        XCTAssertEqual(
            TrustedTodayPresentationSelector.select(
                legacyPresentation: TodayTravelDuplicateResolver.resolve([nino.item, other.item]),
                legacyTasks: [],
                legacyUnscheduledActivities: [],
                flags: enabled,
                trustedProjection: selectedPersonProjection,
                selectedDay: date(8),
                referenceDate: date(8)
            ).authority,
            .legacy
        )

        let reviewedTripFallback = TrustedTodayPresentationSelector.select(
            legacyPresentation: TodayTravelDuplicateResolver.resolve([.trip(reviewedTrip)]),
            legacyTasks: [],
            legacyUnscheduledActivities: [],
            flags: enabled,
            trustedProjection: selectedPersonProjection,
            selectedDay: date(8),
            referenceDate: date(8)
        )
        XCTAssertEqual(reviewedTripFallback.authority, .legacy)
        XCTAssertEqual(reviewedTripFallback.legacyFallbackReason, .reviewedTripNotBound)

        let allProjection = project(sources: [work], view: view(.allConfigured), inputs: [input(work, records: [tripRecord])])
        XCTAssertEqual(
            TrustedTodayPresentationSelector.select(
                legacyPresentation: TodayTravelDuplicateResolver.resolve([.trip(reviewedTrip)]),
                legacyTasks: [],
                legacyUnscheduledActivities: [],
                flags: enabled,
                trustedProjection: allProjection,
                selectedDay: date(8),
                referenceDate: date(8)
            ).authority,
            .trustedProjection
        )
        XCTAssertEqual(
            TrustedTodayPresentationSelector.select(
                legacyPresentation: TodayTravelDuplicateResolver.resolve([]),
                legacyTasks: [],
                legacyUnscheduledActivities: [],
                flags: enabled,
                trustedProjection: allProjection,
                selectedDay: date(8),
                referenceDate: date(8)
            ).authority,
            .legacy
        )

        let changedTrip = try tripProjection(id: reviewedTrip.segment.id, title: "ORD to EWR, locally reviewed", start: date(9))
        XCTAssertEqual(
            TrustedTodayPresentationSelector.select(
                legacyPresentation: TodayTravelDuplicateResolver.resolve([.trip(changedTrip)]),
                legacyTasks: [],
                legacyUnscheduledActivities: [],
                flags: enabled,
                trustedProjection: allProjection,
                selectedDay: date(8),
                referenceDate: date(8)
            ).authority,
            .legacy
        )
    }

    func testTrustedTodaySelectorRejectsIncompleteWrongDayFutureAndMalformedTakeovers() throws {
        let work = source("work", "Work")
        let legacyItem = record("legacy", source: work.id, hour: 10).item
        let legacy = TodayTravelDuplicateResolver.resolve([legacyItem])
        let healthy = project(
            sources: [work],
            view: view(.allConfigured),
            inputs: [input(work, records: [record("trusted", source: work.id, hour: 9)])]
        )
        let partial = project(
            sources: [work],
            view: view(.allConfigured),
            inputs: [input(work, records: [], state: .failed, completeness: .unavailable)]
        )
        let future = project(
            sources: [work],
            view: view(.allConfigured),
            inputs: [input(work, records: [record("future", source: work.id, hour: 9)])],
            now: date(9)
        )
        let first = try XCTUnwrap(healthy.cards.first)
        let duplicateCards = TrustedTodayProjector.Result(
            cards: [first, first],
            projection: healthy.projection,
            readinessPlans: healthy.readinessPlans
        )
        let task = MinderActivity(id: uuid(157), title: "Missing projected task", scheduleKind: .task)
        let enabled = TrustedDayFeatureFlags(trustedProjectionEnabled: true)
        let cases: [(TrustedTodayProjector.Result, [MinderActivity], Date, Date)] = [
            (partial, [], date(8), date(8)),
            (healthy, [], date(8).addingTimeInterval(86_400), date(8)),
            (future, [], date(8), date(8)),
            (duplicateCards, [], date(8), date(8)),
            (healthy, [task], date(8), date(8))
        ]

        for (result, tasks, selectedDay, referenceDate) in cases {
            let selection = TrustedTodayPresentationSelector.select(
                legacyPresentation: legacy,
                legacyTasks: tasks,
                legacyUnscheduledActivities: [],
                flags: enabled,
                trustedProjection: result,
                selectedDay: selectedDay,
                referenceDate: referenceDate
            )
            XCTAssertEqual(selection.authority, .legacy)
            XCTAssertEqual(selection.presentation.items.map(\.id), [legacyItem.id])
        }
    }

    func testExactSharedOccurrenceCanResolveAnOtherwiseCollidingCardIdentity() {
        let work = source("work", "Work", exactIdentity: "shared-calendar")
        let mirror = source("mirror", "Mirror", exactIdentity: "shared-calendar")
        let workRecord = record("same-event", source: work.id, hour: 9, calendarIdentifier: "shared-calendar")
        let mirrorRecord = record("same-event", source: mirror.id, hour: 9, calendarIdentifier: "shared-calendar")
        XCTAssertEqual(workRecord.item.id, mirrorRecord.item.id)
        let workInput = input(work, records: [workRecord])
        let mirrorInput = input(mirror, records: [mirrorRecord])
        let evidence = workInput.evidence + mirrorInput.evidence
        let relationshipID = uuid(104)

        let result = project(
            sources: [work, mirror],
            view: view(.allConfigured),
            inputs: [workInput, mirrorInput],
            relationships: [.init(
                id: relationshipID,
                memberEvidenceIDs: evidence.map(\.id),
                policyInput: policy(evidence: evidence, confidence: .exact, signals: [.exactOccurrenceIdentity], seed: 104)
            )]
        )

        XCTAssertEqual(result.cards.count, 1)
        XCTAssertEqual(result.cards.first?.relationshipPresentation, .together)
        XCTAssertEqual(result.cards.first?.memberItems.count, 2)
        XCTAssertEqual(result.projection.relationshipIDs, [relationshipID])
        XCTAssertEqual(result.projection.viewCompleteness, .current)
        XCTAssertEqual(result.projection.safetyCoverage, .complete)
    }

    func testConflictUnresolvedAndChangedEvidenceRemainReviewBound() {
        let work = source("work", "Work")
        let family = source("family", "Family")
        let workInput = input(work, records: [record("work", source: work.id, hour: 9)])
        let familyInput = input(family, records: [record("family", source: family.id, hour: 10)])
        let evidence = workInput.evidence + familyInput.evidence
        let memberIDs = evidence.map(\.id)
        let base = (sources: [work, family], inputs: [workInput, familyInput])

        let conflictID = uuid(111)
        let conflict = project(
            sources: base.sources,
            view: view(.allConfigured),
            inputs: base.inputs,
            relationships: [.init(id: conflictID, memberEvidenceIDs: memberIDs, policyInput: policy(evidence: evidence, confidence: .conflicting, signals: [.conflictingField], exclusions: [.conflictingField], seed: 111))]
        )
        XCTAssertTrue(conflict.cards.allSatisfy { $0.relationshipPresentation == .conflictReview })
        XCTAssertEqual(conflict.projection.unresolvedRelationshipIDs, [conflictID])

        let unresolvedID = uuid(112)
        let unresolved = project(
            sources: base.sources,
            view: view(.allConfigured),
            inputs: base.inputs,
            relationships: [.init(id: unresolvedID, memberEvidenceIDs: memberIDs, policyInput: policy(evidence: evidence, confidence: .likely, signals: [.matchingTimeWindow], seed: 112))]
        )
        XCTAssertTrue(unresolved.cards.allSatisfy { $0.relationshipPresentation == .needsReview })
        XCTAssertEqual(unresolved.projection.unresolvedRelationshipIDs, [unresolvedID])

        let changedID = uuid(113)
        let changed = project(
            sources: base.sources,
            view: view(.allConfigured),
            inputs: base.inputs,
            relationships: [.init(id: changedID, memberEvidenceIDs: memberIDs, policyInput: changedEvidencePolicy(evidence: evidence, seed: 113))]
        )
        XCTAssertTrue(changed.cards.allSatisfy { $0.relationshipPresentation == .needsReview })
        XCTAssertEqual(changed.projection.unresolvedRelationshipIDs, [changedID])
    }

    func testSavedViewCrossViewConflictDisclosureIsGenericExactAndFailClosed() throws {
        let work = source("work", "Work")
        let family = source("family", "Family")
        let workRecord = record("visible-work", source: work.id, hour: 9, evidenceID: .init(rawValue: uuid(701)))
        let familyRecord = record("private-family", source: family.id, hour: 10, evidenceID: .init(rawValue: uuid(702)))
        let workInput = input(work, records: [workRecord])
        let familyInput = input(family, records: [familyRecord])
        let evidence = workInput.evidence + familyInput.evidence
        let relationshipID = uuid(703)
        let conflict = TrustedTodayProjector.RelationshipInput(
            id: relationshipID,
            memberEvidenceIDs: evidence.map(\.id),
            policyInput: policy(evidence: evidence, confidence: .conflicting, signals: [.conflictingField], exclusions: [.conflictingField], seed: 703)
        )
        let saved = view(.exact([work.id]))

        let eligible = project(sources: [work, family], view: saved, inputs: [workInput, familyInput], relationships: [conflict], id: uuid(704))
        let disclosure = try XCTUnwrap(eligible.projection.crossViewConflictDisclosures.first)
        XCTAssertEqual(disclosure.id, relationshipID)
        XCTAssertEqual(disclosure.visibleTarget, exactTarget(workInput.evidence[0]))
        XCTAssertNil(disclosure.allowedSourceLabel)
        XCTAssertNil(disclosure.allowedOverlapWindow)
        XCTAssertEqual(disclosure.reason, .conflictingScheduleFact)
        XCTAssertEqual(disclosure.freshness, .current)
        XCTAssertEqual(disclosure.reviewRoute, .action(kind: .openExactReview, opaqueRouteID: "trusted-day-conflict-review-\(relationshipID.uuidString.lowercased())"))

        let allSources = project(sources: [work, family], view: view(.allConfigured), inputs: [workInput, familyInput], relationships: [conflict])
        let nonConflict = TrustedTodayProjector.RelationshipInput(id: relationshipID, memberEvidenceIDs: evidence.map(\.id), policyInput: policy(evidence: evidence, confidence: .likely, signals: [.matchingTimeWindow], seed: 703))
        let filtered = project(sources: [work, family], view: saved, inputs: [workInput, familyInput], filters: .init(person: "Nobody"), relationships: [conflict])
        let matchingFilters = [
            TrustedDayTemporaryFilters(person: "Nino"),
            TrustedDayTemporaryFilters(category: "Work"),
            TrustedDayTemporaryFilters(recordKind: .calendarEvent)
        ]
        let stale = project(sources: [work, family], view: saved, inputs: [input(work, records: [workRecord], state: .stale), familyInput], relationships: [conflict])
        let duplicateID = project(sources: [work, family], view: saved, inputs: [workInput, familyInput], relationships: [conflict, conflict])
        let otherConflict = TrustedTodayProjector.RelationshipInput(id: uuid(705), memberEvidenceIDs: evidence.map(\.id), policyInput: policy(evidence: evidence, confidence: .conflicting, signals: [.conflictingField], exclusions: [.conflictingField], seed: 705))
        let sharedEvidence = project(sources: [work, family], view: saved, inputs: [workInput, familyInput], relationships: [conflict, otherConflict])
        XCTAssertTrue(allSources.projection.crossViewConflictDisclosures.isEmpty)
        XCTAssertTrue(project(sources: [work, family], view: saved, inputs: [workInput, familyInput], relationships: [nonConflict]).projection.crossViewConflictDisclosures.isEmpty)
        XCTAssertTrue(filtered.projection.crossViewConflictDisclosures.isEmpty)
        for matchingFilter in matchingFilters {
            let filteredButStillVisible = project(sources: [work, family], view: saved, inputs: [workInput, familyInput], filters: matchingFilter, relationships: [conflict])
            XCTAssertTrue(filteredButStillVisible.timelineItems.contains(where: { $0.id == workRecord.item.id }))
            XCTAssertTrue(filteredButStillVisible.projection.crossViewConflictDisclosures.isEmpty)
        }
        XCTAssertTrue(stale.projection.crossViewConflictDisclosures.isEmpty)
        XCTAssertTrue(duplicateID.projection.crossViewConflictDisclosures.isEmpty)
        XCTAssertTrue(sharedEvidence.projection.crossViewConflictDisclosures.isEmpty)
    }

    func testCrossViewConflictDisclosureIsDeterministicAndDropsDuplicateVisibleTargets() {
        let work = source("work", "Work")
        let family = source("family", "Family")
        let workRecord = record("visible-work", source: work.id, hour: 9, evidenceID: .init(rawValue: uuid(711)))
        let familyRecord = record("private-family", source: family.id, hour: 10, evidenceID: .init(rawValue: uuid(712)))
        let workInput = input(work, records: [workRecord])
        let familyInput = input(family, records: [familyRecord])
        let evidence = workInput.evidence + familyInput.evidence
        let first = TrustedTodayProjector.RelationshipInput(id: uuid(713), memberEvidenceIDs: evidence.map(\.id), policyInput: policy(evidence: evidence, confidence: .conflicting, signals: [.conflictingField], exclusions: [.conflictingField], seed: 713))
        let second = TrustedTodayProjector.RelationshipInput(id: uuid(714), memberEvidenceIDs: evidence.map(\.id), policyInput: policy(evidence: evidence, confidence: .conflicting, signals: [.conflictingField], exclusions: [.conflictingField], seed: 714))
        let result = project(sources: [work, family], view: view(.exact([work.id])), inputs: [workInput, familyInput], relationships: [first, second])
        let replay = project(sources: [family, work], view: view(.exact([work.id])), inputs: [familyInput, workInput], relationships: [second, first])
        XCTAssertTrue(result.projection.crossViewConflictDisclosures.isEmpty)
        XCTAssertEqual(result.projection.crossViewConflictDisclosures, replay.projection.crossViewConflictDisclosures)
    }

    func testProjectionTimeInvalidatesAnExpiredReviewedRelationship() {
        let work = source("work", "Work")
        let family = source("family", "Family")
        let workInput = input(work, records: [record("work", source: work.id, hour: 9)])
        let familyInput = input(family, records: [record("family", source: family.id, hour: 10)])
        let evidence = workInput.evidence + familyInput.evidence
        let relationshipID = uuid(114)
        let result = project(
            sources: [work, family],
            view: view(.allConfigured),
            inputs: [workInput, familyInput],
            relationships: [.init(
                id: relationshipID,
                memberEvidenceIDs: evidence.map(\.id),
                policyInput: reviewedPolicy(evidence: evidence, relationship: .sameCommitment, choice: .showTogether, seed: 114)
            )],
            now: date(10)
        )

        XCTAssertEqual(result.cards.count, 2)
        XCTAssertTrue(result.cards.allSatisfy { $0.relationshipPresentation == .needsReview })
        XCTAssertEqual(result.projection.unresolvedRelationshipIDs, [relationshipID])
    }

    func testOverlappingRelationshipsStaySeparateAndOrderIndependent() {
        let work = source("work", "Work")
        let records = [
            record("a", source: work.id, hour: 9),
            record("b", source: work.id, hour: 10),
            record("c", source: work.id, hour: 11)
        ]
        let workInput = input(work, records: records)
        let evidence = workInput.evidence
        let firstID = uuid(121)
        let secondID = uuid(122)
        let first = TrustedTodayProjector.RelationshipInput(
            id: firstID,
            memberEvidenceIDs: [evidence[0].id, evidence[1].id],
            policyInput: policy(evidence: [evidence[0], evidence[1]], confidence: .rejected, signals: [], seed: 121)
        )
        let second = TrustedTodayProjector.RelationshipInput(
            id: secondID,
            memberEvidenceIDs: [evidence[1].id, evidence[2].id],
            policyInput: policy(evidence: [evidence[1], evidence[2]], confidence: .rejected, signals: [], seed: 122)
        )
        let activeView = view(.allConfigured)
        let projectionID = uuid(123)

        let forward = project(sources: [work], view: activeView, inputs: [workInput], relationships: [first, second], id: projectionID)
        let reverse = project(sources: [work], view: activeView, inputs: [workInput], relationships: [second, first], id: projectionID)
        XCTAssertEqual(forward.cards.count, 3)
        XCTAssertTrue(forward.projection.relationshipIDs.isEmpty)
        XCTAssertEqual(forward.projection.unresolvedRelationshipIDs, [firstID, secondID])
        XCTAssertEqual(forward.timelineItems.map(\.id), reverse.timelineItems.map(\.id))
        XCTAssertEqual(forward.projection.unresolvedRelationshipIDs, reverse.projection.unresolvedRelationshipIDs)
    }

    func testProjectionIsDeterministicWhenSourceAndInputOrderChanges() {
        let work = source("work", "Work")
        let family = source("family", "Family")
        let activeView = view(.allConfigured)
        let workInput = input(work, records: [record("work", source: work.id, hour: 9)])
        let familyInput = input(family, records: [record("family", source: family.id, hour: 10)])
        let evidence = workInput.evidence + familyInput.evidence
        let relation = TrustedTodayProjector.RelationshipInput(
            id: uuid(131),
            memberEvidenceIDs: evidence.map(\.id),
            policyInput: reviewedPolicy(evidence: evidence, relationship: .related, choice: .linkRelated, seed: 131)
        )
        let projectionID = uuid(132)

        let first = project(sources: [work, family], view: activeView, inputs: [workInput, familyInput], relationships: [relation], id: projectionID)
        let second = project(sources: [family, work], view: activeView, inputs: [familyInput, workInput], relationships: [relation], id: projectionID)

        XCTAssertEqual(first.projection, second.projection)
        XCTAssertEqual(cardSignatures(first.cards), cardSignatures(second.cards))
    }

    func testReadinessRequiresVisibleCurrentEvidenceAndExpiresWithTheRouteEstimate() throws {
        let work = source("work", "Work")
        let family = source("family", "Family")
        let flight = record("flight", source: work.id, hour: 9)
        let workInput = input(work, records: [flight])
        let familyInput = input(family, records: [record("family", source: family.id, hour: 10)])
        let evidenceID = try XCTUnwrap(flight.evidenceID)
        let plan = try readinessPlan(for: flight, sourceEvidenceIDs: [evidenceID])

        let visible = project(sources: [work, family], view: view(.allConfigured), inputs: [workInput, familyInput], readiness: [plan])
        XCTAssertEqual(visible.readinessPlans, [plan])

        let excluded = project(sources: [work, family], view: view(.exact([family.id])), inputs: [workInput, familyInput], readiness: [plan])
        XCTAssertTrue(excluded.readinessPlans.isEmpty)

        let stale = project(sources: [work, family], view: view(.allConfigured), inputs: [workInput, familyInput], readiness: [plan], now: date(8).addingTimeInterval(TravelEstimate.freshnessInterval))
        XCTAssertTrue(stale.readinessPlans.isEmpty)

        let missingEvidence = try readinessPlan(for: flight, sourceEvidenceIDs: [.init(rawValue: uuid(140))])
        let missing = project(sources: [work, family], view: view(.allConfigured), inputs: [workInput, familyInput], readiness: [missingEvidence])
        XCTAssertTrue(missing.readinessPlans.isEmpty)

        let wrongTarget = try readinessPlan(
            for: flight,
            sourceEvidenceIDs: [evidenceID],
            exactTarget: .init(kind: .calendarEvent, opaqueID: "another-flight")
        )
        let mismatched = project(sources: [work, family], view: view(.allConfigured), inputs: [workInput, familyInput], readiness: [wrongTarget])
        XCTAssertTrue(mismatched.readinessPlans.isEmpty)

        let future = try readinessPlan(for: flight, sourceEvidenceIDs: [evidenceID], generatedAt: date(9))
        let beforeGeneration = project(sources: [work, family], view: view(.allConfigured), inputs: [workInput, familyInput], readiness: [future], now: date(8))
        XCTAssertTrue(beforeGeneration.readinessPlans.isEmpty)
    }

    private func project(
        sources: [ConfiguredSourceScope],
        view: DayView,
        inputs: [TrustedTodayProjector.SourceInput],
        filters: TrustedDayTemporaryFilters = .init(),
        owned: [TrustedTodayProjector.OwnedRecord] = [],
        relationships: [TrustedTodayProjector.RelationshipInput] = [],
        readiness: [TravelReadinessPlan] = [],
        id: UUID = UUID(),
        now: Date? = nil
    ) -> TrustedTodayProjector.Result {
        TrustedTodayProjector.project(.init(
            configuredSources: sources,
            activeDayView: view,
            temporaryFilters: filters,
            sourceInputs: inputs,
            ownedRecords: owned,
            relationships: relationships,
            readinessPlans: readiness,
            projectionID: id,
            now: now ?? date(8)
        ))
    }

    private func source(_ id: String, _ name: String, exactIdentity: String? = nil, adapterKind: SourceAdapterKind = .calendar) -> ConfiguredSourceScope {
        .init(id: .init(rawValue: id), adapterKind: adapterKind, exactSourceIdentity: .init(rawValue: exactIdentity ?? id), displayName: name)
    }
    private func view(_ membership: DayViewMembership) -> DayView {
        let kind: DayViewKind = switch membership {
        case .allConfigured: .builtInAllSources
        case .exact: .saved
        }
        return .init(id: .init(rawValue: UUID()), name: "Work", kind: kind, membership: membership, sortOrder: 0, createdAt: .distantPast, updatedAt: .distantPast)
    }
    private func date(_ hour: Int) -> Date { Calendar(identifier: .gregorian).date(from: .init(timeZone: .gmt, year: 2026, month: 8, day: 29, hour: hour))! }
    private func record(
        _ title: String,
        source: ConfiguredSourceScopeID,
        hour: Int,
        role: CalendarAttentionRole = .myDay,
        evidenceID: SourceEvidenceID = .init(rawValue: UUID()),
        calendarIdentifier: String? = nil
    ) -> TrustedTodayProjector.Record {
        let start = date(hour)
        let activity = ActivityOccurrence(id: .init(calendarIdentifier: calendarIdentifier ?? source.rawValue, sourceEventIdentifier: title, occurrenceStart: start), childName: "Nino", emoji: "•", color: .berry, title: title, start: start, end: start.addingTimeInterval(3600), locationName: nil, locationAddress: nil, packingItems: [], notes: [], sourceCalendarTitle: source.rawValue, sourceAttentionRole: role)
        return .init(item: .calendar(activity), evidenceID: evidenceID, configuredSourceScopeID: source, person: "Nino", category: role == .reference ? "Reference" : "Work", kind: .calendarEvent)
    }

    private func taskRecord(
        _ title: String,
        stableID: String,
        source: ConfiguredSourceScopeID,
        hour: Int,
        evidenceID: SourceEvidenceID = .init(rawValue: UUID())
    ) -> TrustedTodayProjector.Record {
        let start = date(hour)
        let task = TrustedTaskTodayCard(
            stableID: stableID,
            title: title,
            sourceName: source.rawValue,
            configuredSourceScopeID: source,
            occurrenceIdentity: .init(rawValue: stableID),
            evidenceID: evidenceID,
            recordKind: .reminder,
            timing: .scheduled(.init(start: start, end: start.addingTimeInterval(1_800))),
            assigneeLabel: nil,
            providerStatus: "open"
        )
        return .init(item: .importedTask(task), evidenceID: evidenceID, configuredSourceScopeID: source, kind: .reminder)
    }
    private func input(_ scope: ConfiguredSourceScope, records: [TrustedTodayProjector.Record], state: SourceRefreshState = .current, completeness: SourceCompleteness = .complete, permission: SourcePermissionState = .authorized, observedAt suppliedObservedAt: Date? = nil, evidence suppliedEvidence: [SourceEvidence]? = nil) -> TrustedTodayProjector.SourceInput {
        let evidence = suppliedEvidence ?? records.compactMap { sourceEvidence($0, exactSourceIdentity: scope.exactSourceIdentity) }
        let observedAt = suppliedObservedAt ?? date(8)
        let issueReason: SourceIssueReason? = switch permission {
        case .denied, .restricted: .permissionDenied
        case .revoked: .permissionRevoked
        case .unavailable: .unavailable
        case .notRequested: .unsupported
        case .authorized:
            switch state {
            case .current, .refreshing: nil
            case .stale: .stale
            case .failed: .refreshFailed
            case .removed: .removed
            case .unsupported: .unsupported
            }
        }
        let retainedEvidencePolicy: RetainedEvidencePolicy = state == .current && permission == .authorized ? .doNotDisplay : .labeledLastKnown
        let snapshot = SourceSnapshot(id: UUID(), adapterKind: scope.adapterKind, configuredScope: scope, permissionState: permission, refreshState: state, completeness: completeness, observedAt: observedAt, lastSuccessfulObservationAt: observedAt, retainedEvidencePolicy: retainedEvidencePolicy, issueReason: issueReason, recoveryRoute: .none, sourceVersion: "test", evidenceIDs: evidence.map(\.id))
        return .init(snapshot: snapshot, evidence: evidence, records: records)
    }

    private func policy(
        evidence: [SourceEvidence],
        confidence: ConfidenceBand,
        signals: [DeterministicSignal],
        exclusions: [HardExclusion] = [],
        seed: Int
    ) -> RelationshipPolicy.Input {
        .init(
            evidence: evidence,
            candidate: candidate(evidence: evidence, confidence: confidence, signals: signals, exclusions: exclusions, seed: seed),
            now: date(8)
        )
    }

    private func reviewedPolicy(
        evidence: [SourceEvidence],
        relationship: RelationshipKind,
        choice: ProposalChoice,
        seed: Int
    ) -> RelationshipPolicy.Input {
        let candidate = candidate(evidence: evidence, confidence: .likely, signals: [.matchingTimeWindow], seed: seed)
        let signature = RelationshipPolicy.evidenceSignature(for: evidence)
        let proposal = ReviewProposal(
            id: .init(rawValue: uuid(seed + 1_000)),
            candidateID: candidate.id,
            exactTargets: candidate.exactTargets,
            evidenceSignature: signature,
            deterministicExplanation: .init(templateID: "projection.relationship.v1", evidenceIDs: candidate.evidenceIDs),
            generationKind: .deterministic,
            choices: [choice, .deferProposal, .dismiss],
            visibleEffect: visibleEffect(for: relationship),
            scope: .minderPresentationOnly,
            hardExclusions: [],
            assumptions: [],
            uncertainty: .likely,
            state: .accepted,
            createdAt: date(8),
            expiresAt: date(9)
        )
        let decision = DecisionReceipt(
            id: .init(rawValue: uuid(seed + 2_000)),
            proposalID: proposal.id,
            exactTargets: proposal.exactTargets,
            evidenceSignature: signature,
            selectedChoice: choice,
            scope: proposal.scope,
            reviewedAt: date(8),
            appliedAt: date(8),
            recovery: .init(kind: .undo, opaqueRecoveryID: "projection-relationship-\(seed)", expiresAt: nil),
            result: .minderOwnedChangeApplied
        )
        let reviewed = ReviewedRelationship(
            id: uuid(seed + 3_000),
            memberEvidenceIDs: orderedEvidenceIDs(evidence),
            relationship: relationship,
            evidenceSignature: signature,
            reviewedAt: date(8),
            invalidatedAt: nil
        )
        return .init(
            evidence: evidence,
            candidate: candidate,
            reviewedRelationship: reviewed,
            reviewedProposal: proposal,
            reviewedDecision: decision,
            now: date(8)
        )
    }

    private func changedEvidencePolicy(evidence: [SourceEvidence], seed: Int) -> RelationshipPolicy.Input {
        let candidate = candidate(evidence: evidence, confidence: .likely, signals: [.matchingTimeWindow], seed: seed)
        let reviewed = ReviewedRelationship(
            id: uuid(seed + 3_000),
            memberEvidenceIDs: orderedEvidenceIDs(evidence),
            relationship: .sameCommitment,
            evidenceSignature: "superseded-evidence-signature",
            reviewedAt: date(8),
            invalidatedAt: nil
        )
        return .init(evidence: evidence, candidate: candidate, reviewedRelationship: reviewed, now: date(8))
    }

    private func candidate(
        evidence: [SourceEvidence],
        confidence: ConfidenceBand,
        signals: [DeterministicSignal],
        exclusions: [HardExclusion] = [],
        seed: Int
    ) -> IntelligenceCandidate {
        .init(
            id: .init(rawValue: uuid(seed + 4_000)),
            kind: .relationship,
            proposedRelationship: .sameCommitment,
            evidenceIDs: orderedEvidenceIDs(evidence),
            exactTargets: evidence.map(exactTarget),
            deterministicSignals: signals,
            hardExclusions: exclusions,
            confidenceBand: confidence,
            createdAt: date(8),
            expiresAt: date(9)
        )
    }

    private func exactTarget(_ evidence: SourceEvidence) -> ExactTargetIdentity {
        .init(kind: evidence.recordKind, opaqueID: evidence.occurrenceIdentity?.rawValue ?? evidence.exactSourceIdentity.rawValue)
    }

    private func orderedEvidenceIDs(_ evidence: [SourceEvidence]) -> [SourceEvidenceID] {
        evidence.map(\.id).sorted { $0.rawValue.uuidString < $1.rawValue.uuidString }
    }

    private func visibleEffect(for relationship: RelationshipKind) -> ProposalVisibleEffect {
        switch relationship {
        case .sameCommitment: .showTogetherInMinder
        case .related: .linkDistinctMinderRows
        case .separate: .retainSeparateMinderRows
        case .conflict: .retainConflictWithLocalPresentation
        case .unresolved: .noChange
        }
    }

    private func cardSignatures(_ cards: [TrustedTodayProjector.Card]) -> [String] {
        cards.map { card in
            let members = card.memberItems.map(\.id).joined(separator: ",")
            let evidence = card.memberEvidenceIDs.map { $0.rawValue.uuidString }.joined(separator: ",")
            return [card.primary.id, members, evidence, card.relationshipPresentation?.rawValue ?? "none"].joined(separator: "|")
        }
    }

    private func readinessPlan(
        for record: TrustedTodayProjector.Record,
        sourceEvidenceIDs: [SourceEvidenceID],
        exactTarget suppliedExactTarget: ExactTargetIdentity? = nil,
        generatedAt suppliedGeneratedAt: Date? = nil
    ) throws -> TravelReadinessPlan {
        guard case let .calendar(activity) = record.item else {
            throw NSError(domain: "TrustedProjectionTests", code: 1)
        }
        let destination = ExactDestination(name: "Airport", displayAddress: "1 Airport Way", latitude: 41.9742, longitude: -87.9073)
        let exactTarget = suppliedExactTarget ?? .init(kind: record.kind, opaqueID: activity.id.occurrenceKey)
        let generatedAt = suppliedGeneratedAt ?? date(8)
        let signature = "projection-readiness|\(exactTarget.opaqueID)|\(sourceEvidenceIDs.map { $0.rawValue.uuidString }.sorted().joined(separator: ","))"
        let target = TravelReadinessTarget(
            exactTarget: exactTarget,
            milestone: .boarding,
            airportReadyAt: date(11),
            routeArrivalTarget: date(10),
            destination: destination,
            departureAt: date(12),
            boardingAt: date(11),
            checkInDeadlineAt: nil,
            bagDropDeadlineAt: nil,
            securityCheckInBufferSeconds: 30 * 60,
            parkingTransitBufferSeconds: 15 * 60,
            personalBufferSeconds: 15 * 60,
            isDepartureFallback: false,
            sourceEvidenceIDs: sourceEvidenceIDs,
            evidenceSignature: signature,
            oldestSourceObservationAt: date(8),
            sourceEvidenceFreshThrough: date(12)
        )
        let estimate = TravelEstimate(
            occurrenceKey: target.exactTarget.opaqueID,
            destinationFingerprint: destination.fingerprintSource,
            expectedTravelSeconds: 60 * 60,
            distanceMeters: 50_000,
            expectedDepartureDate: date(9),
            expectedArrivalDate: target.routeArrivalTarget,
            calculatedAt: generatedAt,
            readinessEvidenceSignature: signature,
            readinessMilestone: target.milestone
        )
        return try TravelReadinessPlan(target: target, routeEstimate: estimate, generatedAt: generatedAt)
    }

    private func sourceEvidence(_ record: TrustedTodayProjector.Record, exactSourceIdentity: OpaqueSourceIdentity? = nil) -> SourceEvidence? {
        guard let id = record.evidenceID else { return nil }
        let occurrence: String
        switch record.item {
        case let .calendar(activity): occurrence = activity.id.occurrenceKey
        case let .trip(segment): occurrence = segment.segment.id.uuidString
        case let .minder(activity): occurrence = activity.id.uuidString
        case let .importedTask(task): occurrence = task.occurrenceIdentity.rawValue
        }
        return .init(
            id: id,
            configuredSourceScopeID: record.configuredSourceScopeID,
            exactSourceIdentity: exactSourceIdentity ?? .init(rawValue: record.configuredSourceScopeID.rawValue),
            occurrenceIdentity: .init(rawValue: occurrence),
            recordKind: record.kind,
            fieldEvidence: [],
            observedAt: date(8),
            sourceVersion: "test"
        )
    }

    private func tripProjection(id: UUID, title: String, start: Date) throws -> TripTodaySegment {
        let prepared = ManualTravelIntakeReview.prepare(
            selectedText: "United\nFlight UA 123\nORD -> EWR",
            sourceURLText: "https://travel.example.com/exact",
            selectedDay: date(8),
            now: date(8)
        )
        guard case .ready(let review) = prepared else {
            throw TripPersistenceError.unresolvedSchedule
        }
        let end = start.addingTimeInterval(2 * 3_600)
        let draft = try TripSegmentDraft(
            review: review,
            title: title,
            startInstant: start,
            endInstant: end,
            startTimeZoneIdentifier: "America/Chicago",
            endTimeZoneIdentifier: "America/New_York",
            reviewedStartWallTime: "2026-08-29 09:00",
            reviewedEndWallTime: "2026-08-29 12:00"
        )
        let segment = TripSegment(
            id: id,
            tripID: uuid(165),
            draft: draft,
            sourceReferenceID: uuid(166),
            createdAt: date(8),
            updatedAt: date(8)
        )
        return .init(
            segment: segment,
            projectionKind: .flightDeparture,
            sourceDayKey: "2026-08-29",
            projectionInstant: start,
            projectionEnd: end,
            presentationTimeZone: TimeZone(secondsFromGMT: 0)!,
            locale: Locale(identifier: "en_US")
        )
    }

    private func uuid(_ value: Int) -> UUID {
        UUID(uuidString: String(format: "00000000-0000-4000-8000-%012d", value))!
    }
}
