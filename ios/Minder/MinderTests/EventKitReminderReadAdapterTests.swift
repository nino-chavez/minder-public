import Foundation
import Testing
@testable import Minder

struct EventKitReminderReadAdapterTests {
    @Test func mapsTimedAllDayAndFloatingDueWithoutTurningStartsIntoBlocks() async {
        let timed = record(id: "timed", due: components(year: 2026, month: 9, day: 1, hour: 10, timeZone: .gmt), start: components(year: 2026, month: 9, day: 1, hour: 8, timeZone: .gmt))
        let allDay = record(id: "all-day", due: components(year: 2026, month: 9, day: 2), start: nil)
        let floating = record(id: "floating", due: components(year: 2026, month: 9, day: 3, hour: 9), start: nil)
        let output = await adapter(records: [timed, allDay, floating]).readSelectedLists(at: date(100))

        #expect(output.state == .current)
        #expect(output.mappedItems.map(\.metadata.due).contains(.allDay(year: 2026, month: 9, day: 2)))
        #expect(output.mappedItems.map(\.metadata.due).contains(.floating(components(year: 2026, month: 9, day: 3, hour: 9))))
        let timedItem = try! #require(output.mappedItems.first { $0.item.identity.recordIdentity.rawValue == "timed" })
        #expect(timedItem.item.temporalFacts.dueAt != nil)
        #expect(timedItem.item.temporalFacts.scheduledBlock == nil)
        #expect(timedItem.metadata.scheduledStart != .none)
    }

    @Test func preservesCompletionStatusPriorityAndNotesAsSeparateMetadata() async {
        let completed = record(id: "completed", completed: true, priority: 7, notes: "Do not flatten this")
        let output = await adapter(records: [completed]).readSelectedLists(at: date(100))
        let item = try! #require(output.mappedItems.first)

        #expect(item.item.completion == .completed(at: date(20)))
        #expect(item.item.providerStatus.opaqueValue == "completed")
        #expect(item.metadata.priority == 7)
        #expect(item.metadata.notesFingerprint != nil)
        #expect(item.item.providerStatus.opaqueValue != item.metadata.notesFingerprint)
    }

    @Test func queriesOnlyExactSelectedListsAndExcludesOtherLists() async {
        let store = FakeStore(records: [record(id: "selected"), record(id: "other", list: "other-list")], lists: [list(), .init(calendarIdentifier: "other-list", sourceIdentifier: "source-1")])
        let output = await EventKitReminderReadAdapter(selections: [selection()], store: store).readSelectedLists(at: date(100))

        #expect(store.requestedListIdentifiers == ["list-1"])
        #expect(store.fetchedListIdentifiers == ["list-1"])
        #expect(output.mappedItems.map { $0.item.identity.recordIdentity.rawValue } == ["selected"])
    }

    @Test func unexpectedResolvedListFailsClosedBeforeReminderFetch() async {
        let store = FakeStore(
            records: [record(id: "selected"), record(id: "unexpected", list: "other-list")],
            lists: [list(), .init(calendarIdentifier: "other-list", sourceIdentifier: "source-1")],
            returnsAllListsOnResolve: true
        )

        let output = await EventKitReminderReadAdapter(selections: [selection()], store: store).readSelectedLists(at: date(100))

        #expect(store.requestedListIdentifiers == ["list-1"])
        #expect(store.fetchedListIdentifiers.isEmpty)
        #expect(output.state == .collision)
        #expect(output.adapterOutputs.isEmpty)
        #expect(output.mappedItems.isEmpty)
    }

    @Test func duplicateIdentityIsCollisionAndNoTitleOnlyMatchExists() async {
        let first = record(id: "same", title: "Same title")
        let duplicate = record(id: "same", title: "Different title")
        let output = await adapter(records: [first, duplicate]).readSelectedLists(at: date(100))

        #expect(output.state == .collision)
        #expect(output.adapterOutputs.isEmpty)
        #expect(output.mappedItems.isEmpty)
    }

    @Test func duplicateProviderListsFailClosedBeforeResolvedListDictionaryConstruction() async {
        let output = await EventKitReminderReadAdapter(
            selections: [selection()],
            store: FakeStore(records: [], lists: [list(), list()])
        ).readSelectedLists(at: date(100))
        #expect(output.state == .collision)
        #expect(output.adapterOutputs.isEmpty)
    }

    @Test func twoConfiguredScopesForOneProviderListFailClosedBeforeSelectionDictionaryConstruction() async {
        let first = selection()
        let second = selection(scope: "scope-2")
        let output = await EventKitReminderReadAdapter(
            selections: [first, second],
            store: FakeStore(records: [record(id: "one")], lists: [list()])
        ).readSelectedLists(at: date(100))
        #expect(output.state == .collision)
        #expect(output.adapterOutputs.isEmpty)
    }

    @Test func recurringRemindersWithMissingProviderRuleFailClosed() async {
        let recurring = record(id: "recurring", recurring: true)
        let output = await adapter(records: [recurring]).readSelectedLists(at: date(100))

        #expect(output.state == .unsupportedRecurringReminder(.missingRule))
        #expect(output.adapterOutputs.isEmpty)
        #expect(output.mappedItems.isEmpty)
    }

    @Test func fixtureContractExpandsProvenRecurringEvidenceAndKeepsOccurrenceIdentityAcrossRevision() async {
        let rule = ReminderOccurrenceRule(frequency: .daily, count: 2)
        let first = record(id: "recurring", start: components(year: 2026, month: 1, day: 1, hour: 9, timeZone: .gmt), recurring: true, recurrence: .supported(rule), modified: date(10))
        let revised = record(id: "recurring", start: components(year: 2026, month: 1, day: 1, hour: 9, timeZone: .gmt), recurring: true, recurrence: .supported(rule), modified: date(11))
        let firstOutput = await adapter(records: [first]).readSelectedLists(at: occurrenceDate(2026, 1, 1, 0))
        let revisedOutput = await adapter(records: [revised]).readSelectedLists(at: occurrenceDate(2026, 1, 1, 0))

        #expect(firstOutput.state == .current)
        #expect(firstOutput.mappedItems.count == 2)
        #expect(firstOutput.mappedItems.map(\.item.identity.occurrenceIdentity) == revisedOutput.mappedItems.map(\.item.identity.occurrenceIdentity))
        #expect(firstOutput.mappedItems.map(\.item.identity.sourceVersion) != revisedOutput.mappedItems.map(\.item.identity.sourceVersion))
    }

    @Test func fixtureContractPreservesDueOnlyAllDayAndScheduledPlusDueFacts() async {
        let rule = ReminderOccurrenceRule(frequency: .daily, count: 1)
        let dueOnly = record(id: "due-only", due: components(year: 2026, month: 1, day: 1, hour: 9, timeZone: .gmt), recurring: true, recurrence: .supported(rule))
        let allDay = record(id: "all-day", due: components(year: 2026, month: 1, day: 2), recurring: true, recurrence: .supported(rule))
        let scheduledAndDue = record(id: "both", due: components(year: 2026, month: 1, day: 3, hour: 10, timeZone: .gmt), start: components(year: 2026, month: 1, day: 3, hour: 9, timeZone: .gmt), recurring: true, recurrence: .supported(rule))
        let output = await adapter(records: [dueOnly, allDay, scheduledAndDue]).readSelectedLists(at: occurrenceDate(2026, 1, 1, 0))

        let dueOnlyItem = try! #require(output.mappedItems.first { $0.item.identity.recordIdentity.rawValue == "due-only" })
        let allDayItem = try! #require(output.mappedItems.first { $0.item.identity.recordIdentity.rawValue == "all-day" })
        let bothItem = try! #require(output.mappedItems.first { $0.item.identity.recordIdentity.rawValue == "both" })
        #expect(dueOnlyItem.metadata.scheduledStart == .none)
        #expect(dueOnlyItem.metadata.due == .timed(occurrenceDate(2026, 1, 1, 9)))
        #expect(allDayItem.metadata.due == .allDay(year: 2026, month: 1, day: 2))
        #expect(allDayItem.item.temporalFacts.dueAt == nil)
        #expect(bothItem.metadata.scheduledStart == .timed(occurrenceDate(2026, 1, 3, 9)))
        #expect(bothItem.metadata.due == .timed(occurrenceDate(2026, 1, 3, 10)))
    }

    @Test func recurringMasterWithoutOverrideEvidenceStaysOneObservedRecordAndExplicitSkipsArePreserved() async {
        let rule = ReminderOccurrenceRule(frequency: .daily, count: 2)
        let base = record(id: "recurring", start: components(year: 2026, month: 1, day: 1, hour: 9, timeZone: .gmt), recurring: true, recurrence: .supported(rule), exceptions: .unavailable)
        let unavailable = await adapter(records: [base]).readSelectedLists(at: occurrenceDate(2026, 1, 1, 0))
        #expect(unavailable.state == .current)
        #expect(unavailable.mappedItems.count == 1)
        #expect(unavailable.mappedItems.first?.item.identity.occurrenceIdentity.rawValue == "recurring")

        let skipped = record(id: "recurring", start: components(year: 2026, month: 1, day: 1, hour: 9, timeZone: .gmt), recurring: true, recurrence: .supported(rule), exceptions: .explicitSkippedStarts([occurrenceDate(2026, 1, 1, 9)]))
        let output = await adapter(records: [skipped]).readSelectedLists(at: occurrenceDate(2026, 1, 1, 0))
        #expect(output.state == .current)
        #expect(output.mappedItems.count == 1)
    }

    @Test func concreteReaderBoundaryMarksRecurringOverridesUnavailableAndCannotEnterExpander() async {
        let rule = ReminderOccurrenceRule(frequency: .daily, count: 2)
        let evidence = EventKitReminderConcreteBoundary.recurrenceExceptionEvidence(hasRecurrenceRules: true)
        #expect(evidence == .unavailable)
        let observed = record(id: "eventkit-master", start: components(year: 2026, month: 1, day: 1, hour: 9, timeZone: .gmt), recurring: true, recurrence: .supported(rule), exceptions: evidence)
        let output = await adapter(records: [observed]).readSelectedLists(at: occurrenceDate(2026, 1, 1, 0))

        #expect(output.state == .current)
        #expect(output.mappedItems.count == 1)
        #expect(output.mappedItems.first?.item.identity.recordIdentity.rawValue == "eventkit-master")
        #expect(output.mappedItems.first?.item.identity.occurrenceIdentity.rawValue == "eventkit-master")
    }

    @Test func monthlyAndYearlyWeekdayRulesFailClosedInsteadOfSubstitutingMonthDays() async {
        let monthly = record(id: "monthly", start: components(year: 2026, month: 1, day: 1, hour: 9, timeZone: .gmt), recurring: true, recurrence: .supported(.init(frequency: .monthly, weekdays: [2])))
        let yearly = record(id: "yearly", start: components(year: 2026, month: 1, day: 1, hour: 9, timeZone: .gmt), recurring: true, recurrence: .supported(.init(frequency: .yearly, weekdays: [2])))
        let monthlyOutput = await adapter(records: [monthly]).readSelectedLists(at: occurrenceDate(2026, 1, 1, 0))
        let yearlyOutput = await adapter(records: [yearly]).readSelectedLists(at: occurrenceDate(2026, 1, 1, 0))
        #expect(monthlyOutput.state == .unsupportedRecurringReminder(.unsupportedMonthlyOrYearlyWeekday))
        #expect(yearlyOutput.state == .unsupportedRecurringReminder(.unsupportedMonthlyOrYearlyWeekday))
    }

    @Test func dailyAndWeeklyUnsupportedDimensionsFailClosedWithTypedReasons() async {
        let dailyWeekday = record(id: "daily-weekday", start: components(year: 2026, month: 1, day: 1, hour: 9, timeZone: .gmt), recurring: true, recurrence: .supported(.init(frequency: .daily, weekdays: [2])))
        let dailyMonthDay = record(id: "daily-month-day", start: components(year: 2026, month: 1, day: 1, hour: 9, timeZone: .gmt), recurring: true, recurrence: .supported(.init(frequency: .daily, monthDays: [5])))
        let weeklyMonthDay = record(id: "weekly-month-day", start: components(year: 2026, month: 1, day: 1, hour: 9, timeZone: .gmt), recurring: true, recurrence: .supported(.init(frequency: .weekly, monthDays: [5])))

        let dailyWeekdayOutput = await adapter(records: [dailyWeekday]).readSelectedLists(at: occurrenceDate(2026, 1, 1, 0))
        let dailyMonthDayOutput = await adapter(records: [dailyMonthDay]).readSelectedLists(at: occurrenceDate(2026, 1, 1, 0))
        let weeklyMonthDayOutput = await adapter(records: [weeklyMonthDay]).readSelectedLists(at: occurrenceDate(2026, 1, 1, 0))
        #expect(dailyWeekdayOutput.state == .unsupportedRecurringReminder(.unsupportedDailyWeekday))
        #expect(dailyMonthDayOutput.state == .unsupportedRecurringReminder(.unsupportedDailyMonthDay))
        #expect(weeklyMonthDayOutput.state == .unsupportedRecurringReminder(.unsupportedWeeklyMonthDay))
    }

    @Test func recurrenceSemanticVersionIsCanonicalAcrossSetOrder() async {
        let first = ReminderOccurrenceRule(frequency: .weekly, weekdays: Set([2, 4]), monthDays: Set([5, 20]))
        let second = ReminderOccurrenceRule(frequency: .weekly, weekdays: Set([4, 2]), monthDays: Set([20, 5]))
        let one = record(id: "canonical", start: components(year: 2026, month: 1, day: 5, hour: 9, timeZone: .gmt), recurring: true, recurrence: .supported(first))
        let two = record(id: "canonical", start: components(year: 2026, month: 1, day: 5, hour: 9, timeZone: .gmt), recurring: true, recurrence: .supported(second))
        let oneOutput = await adapter(records: [one]).readSelectedLists(at: occurrenceDate(2026, 1, 1, 0))
        let twoOutput = await adapter(records: [two]).readSelectedLists(at: occurrenceDate(2026, 1, 1, 0))
        #expect(oneOutput.mappedItems.map(\.item.identity.sourceVersion) == twoOutput.mappedItems.map(\.item.identity.sourceVersion))
    }

    @Test func fixtureContractPreservesCompletionAndFailsClosedForDSTWallTime() async {
        let completed = record(id: "completed-series", start: components(year: 2026, month: 1, day: 1, hour: 9, timeZone: .gmt), completed: true, recurring: true, recurrence: .supported(.init(frequency: .daily, count: 1)))
        let completionOutput = await adapter(records: [completed]).readSelectedLists(at: occurrenceDate(2026, 1, 1, 0))
        #expect(completionOutput.mappedItems.first?.item.completion == .completed(at: date(20)))

        let dst = record(id: "dst", start: components(year: 2026, month: 3, day: 8, hour: 2, timeZone: TimeZone(identifier: "America/Chicago")), recurring: true, recurrence: .supported(.init(frequency: .daily, count: 1)))
        let dstOutput = await adapter(records: [dst]).readSelectedLists(at: occurrenceDate(2026, 3, 8, 0))
        #expect(dstOutput.state == .unsupportedRecurringReminder(.ambiguousDate))
    }

    @Test func recurringUnsupportedProviderShapeAndOversizedOrControlEvidenceFailClosed() async {
        let unsupported = record(id: "recurring", start: components(year: 2026, month: 1, day: 1, hour: 9, timeZone: .gmt), recurring: true, recurrence: .unsupported(.unsupportedWeekdayOrdinal))
        let output = await adapter(records: [unsupported]).readSelectedLists(at: occurrenceDate(2026, 1, 1, 0))
        #expect(output.state == .unsupportedRecurringReminder(.unsupportedWeekdayOrdinal))

        let expander = ReminderOccurrenceExpander()
        #expect(expander.expand(occurrenceFixture(reminder: String(repeating: "x", count: 513)), evidence: .current, through: occurrenceDate(2026, 1, 5, 10)) == .unsupported)
        #expect(expander.expand(occurrenceFixture(reminder: "bad\u{0000}id"), evidence: .current, through: occurrenceDate(2026, 1, 5, 10)) == .unsupported)
    }

    @Test func nonRecurringRecordIdentityIsItsExactOccurrenceAndReplaysSafely() async {
        let firstRead = await adapter(records: [record(id: "one-off")]).readSelectedLists(at: date(100))
        let item = try! #require(firstRead.mappedItems.first?.item)
        let initial = TaskSourceFixtureValidator.validate(try! #require(firstRead.adapterOutputs.first).batch, against: .init())
        let replayRead = await adapter(records: [record(id: "one-off")]).readSelectedLists(at: date(100))
        let replay = TaskSourceFixtureValidator.validate(try! #require(replayRead.adapterOutputs.first).batch, against: initial.ledger)

        #expect(item.identity.recordIdentity.rawValue == "one-off")
        #expect(item.identity.occurrenceIdentity.rawValue == "one-off")
        #expect(initial.outcome == .valid)
        #expect(replay.outcome == .replay)
    }

    @Test func deniedRestrictedRevokedStaleRemovedErrorAndCancellationStayNonCurrent() async {
        let denied = await adapter(records: [], authorization: .denied).readSelectedLists(at: date(100))
        let restricted = await adapter(records: [], authorization: .restricted).readSelectedLists(at: date(100))
        let revoked = await adapter(records: [], authorization: .revoked).readSelectedLists(at: date(100))
        let stale = await EventKitReminderReadAdapter(selections: [selection()], store: FakeStore(records: [], lists: [list()], refresh: .stale)).readSelectedLists(at: date(100))
        let removed = await EventKitReminderReadAdapter(selections: [selection()], store: FakeStore(records: [], lists: [])).readSelectedLists(at: date(100))
        let failed = await EventKitReminderReadAdapter(selections: [selection()], store: FakeStore(records: [], lists: [list()], throwsOnFetch: true)).readSelectedLists(at: date(100))
        let cancelled = await EventKitReminderReadAdapter(selections: [selection()], store: FakeStore(records: [], lists: [list()], cancellation: true)).readSelectedLists(at: date(100))

        #expect(denied.state == .unavailable(.init(permission: .denied, refresh: .failed, issue: .permissionDenied)))
        #expect(restricted.state == .unavailable(.init(permission: .restricted, refresh: .failed, issue: .unavailable)))
        #expect(revoked.state == .unavailable(.init(permission: .revoked, refresh: .failed, issue: .permissionRevoked)))
        #expect(stale.state == .stale)
        #expect(removed.state == .removed)
        #expect(failed.state == .failed)
        #expect(cancelled.state == .cancelled)
    }

    @Test func presentationExplainsBroadGrantAndAdapterNeverRequestsOrMutates() throws {
        let presentation = ReminderPermissionPresentation(selectedListNames: ["Errands"])
        #expect(presentation.systemGrantMeaning.contains("broad"))
        #expect(presentation.minderUseLimitation.contains("does not create"))
        #expect(presentation.runtimeAvailability == .unavailable(.adapterIntegrationMissing))

        let sourceRoot = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        let adapterSource = try String(contentsOf: sourceRoot.appendingPathComponent("Minder/TaskSources/EventKitReminderReadAdapter.swift"))
        for forbidden in ["requestFullAccessToReminders", "saveReminder", "removeReminder", "commit("] {
            #expect(!adapterSource.contains(forbidden))
        }
        // Concrete EventKit has a recurrence rule but no documented reminder
        // override/exception collection at this reader boundary. Its policy is
        // one observed master record, never locally invented occurrences.
        #expect(adapterSource.contains("EventKitReminderConcreteBoundary.recurrenceExceptionEvidence(hasRecurrenceRules: reminder.hasRecurrenceRules)"))
        #expect(adapterSource.contains("do not manufacture occurrences"))
    }

    @Test func providerNeutralSeamExpandsEveryFrequencyAndKeepsTemporalFactsSeparate() {
        let expander = ReminderOccurrenceExpander()
        let start = occurrenceDate(2026, 1, 5, 9)
        for frequency in ReminderOccurrenceFrequency.allCases {
            let result = expander.expand(
                occurrenceFixture(start: start, due: occurrenceDate(2026, 1, 5, 10), rule: .init(frequency: frequency, count: 2)),
                evidence: .current,
                through: occurrenceDate(2027, 2, 1, 9)
            )
            guard case let .current(occurrences) = result else {
                Issue.record("Expected \(frequency) expansion")
                return
            }
            #expect(occurrences.count == 2)
            #expect(occurrences.allSatisfy { $0.dueAt != nil && $0.scheduledStart != nil && !$0.isAllDay })
            #expect(occurrences.allSatisfy { $0.timeZoneIdentifier == "UTC" })
        }
    }

    @Test func intervalsEndsCountsMultipleWeekdaysAndMonthDaysAreBounded() {
        let expander = ReminderOccurrenceExpander(maximumOccurrences: 8)
        let start = occurrenceDate(2026, 1, 5, 9) // Monday
        let weekly = expander.expand(occurrenceFixture(start: start, rule: .init(frequency: .weekly, interval: 2, weekdays: [2, 4], count: 3)), evidence: .current, through: occurrenceDate(2026, 3, 1, 9))
        let monthly = expander.expand(occurrenceFixture(start: start, rule: .init(frequency: .monthly, monthDays: [5, 20], end: occurrenceDate(2026, 2, 20, 9))), evidence: .current, through: occurrenceDate(2026, 4, 1, 9))
        let capped = ReminderOccurrenceExpander(maximumOccurrences: 2).expand(occurrenceFixture(start: start, rule: .init(frequency: .daily)), evidence: .current, through: occurrenceDate(2026, 1, 9, 9))

        guard case let .current(weeklyItems) = weekly, case let .current(monthlyItems) = monthly else {
            Issue.record("Expected bounded expansions")
            return
        }
        #expect(weeklyItems.count == 3)
        #expect(monthlyItems.map(\.occurrenceStart).count == 4)
        #expect(capped == .unsupported)
    }

    @Test func providerNeutralExpanderRejectsIgnoredFrequencyDimensionsBeforeGeneratingOccurrences() {
        let expander = ReminderOccurrenceExpander()
        let horizon = occurrenceDate(2026, 1, 12, 9)

        #expect(expander.expand(occurrenceFixture(rule: .init(frequency: .daily, weekdays: [2])), evidence: .current, through: horizon) == .unsupportedRule(.unsupportedDailyWeekday))
        #expect(expander.expand(occurrenceFixture(rule: .init(frequency: .daily, monthDays: [5])), evidence: .current, through: horizon) == .unsupportedRule(.unsupportedDailyMonthDay))
        #expect(expander.expand(occurrenceFixture(rule: .init(frequency: .weekly, monthDays: [5])), evidence: .current, through: horizon) == .unsupportedRule(.unsupportedWeeklyMonthDay))
    }

    @Test func yearlyMonthEdgeExceptionsAndExplicitDSTAmbiguityDoNotInventOccurrences() {
        let start = occurrenceDate(2024, 2, 29, 9)
        let expander = ReminderOccurrenceExpander()
        let yearly = expander.expand(occurrenceFixture(start: start, rule: .init(frequency: .yearly, count: 3), exceptionStarts: [start]), evidence: .current, through: occurrenceDate(2028, 3, 1, 9))
        let dstStart = occurrenceDate(2026, 3, 8, 2)
        let ambiguous = expander.expand(occurrenceFixture(start: dstStart, timeZone: "America/Chicago", rule: .init(frequency: .daily), ambiguousStarts: [dstStart]), evidence: .current, through: occurrenceDate(2026, 3, 10, 2))

        guard case let .current(yearlyItems) = yearly else {
            Issue.record("Expected yearly expansion")
            return
        }
        #expect(yearlyItems.allSatisfy { $0.occurrenceStart != start })
        #expect(ambiguous == .ambiguous)
    }

    @Test func allDayTimedAndNilTemporalFactsStayDistinctWithoutCompletionInference() {
        let expander = ReminderOccurrenceExpander()
        let allDay = expander.expand(occurrenceFixture(start: occurrenceDate(2026, 4, 1, 0), due: nil, allDay: true, timeZone: nil, completed: false), evidence: .current, through: occurrenceDate(2026, 4, 1, 1))
        let nilDates = expander.expand(occurrenceFixture(start: nil, due: nil), evidence: .current, through: occurrenceDate(2026, 4, 2, 1))
        guard case let .current(items) = allDay, let item = items.first else {
            Issue.record("Expected all-day occurrence")
            return
        }
        #expect(item.isAllDay)
        #expect(item.timeZoneIdentifier == nil)
        #expect(item.isCompleted == false)
        #expect(item.completedAt == nil)
        #expect(nilDates == .ambiguous)

        let utc = expander.expand(occurrenceFixture(start: occurrenceDate(2026, 4, 1, 0), due: nil, allDay: true, timeZone: "UTC"), evidence: .current, through: occurrenceDate(2026, 4, 1, 1))
        guard case let .current(utcItems) = utc else {
            Issue.record("Expected deterministic UTC all-day expansion")
            return
        }
        #expect(item.occurrenceStart == utcItems.first?.occurrenceStart)
    }

    @Test func identityBindsExactListSourceReminderAndVersionAndIsDelimiterSafe() {
        let expander = ReminderOccurrenceExpander()
        let first = expander.expand(occurrenceFixture(reminder: "a|b", version: "v|1"), evidence: .current, through: occurrenceDate(2026, 1, 5, 10))
        let otherList = expander.expand(occurrenceFixture(reminder: "a", version: "b|v|1", list: "other-list"), evidence: .current, through: occurrenceDate(2026, 1, 5, 10))
        let changed = expander.expand(occurrenceFixture(reminder: "a|b", version: "v|2"), evidence: .current, through: occurrenceDate(2026, 1, 5, 10))
        guard case let .current(firstItems) = first, case let .current(otherItems) = otherList, case let .current(changedItems) = changed else {
            Issue.record("Expected identities")
            return
        }
        #expect(firstItems.first?.occurrenceIdentity != otherItems.first?.occurrenceIdentity)
        #expect(firstItems.first?.occurrenceIdentity == changedItems.first?.occurrenceIdentity)
        #expect(firstItems.first?.listIdentity == "list-1")
        #expect(otherItems.first?.listIdentity == "other-list")
    }

    @Test func sourceLossPermissionAndUnsupportedRulesFailClosedAndEveryHouseholdPurposeSurvives() {
        let fixture = occurrenceFixture()
        let expander = ReminderOccurrenceExpander()
        #expect(expander.expand(fixture, evidence: .permissionDenied, through: occurrenceDate(2026, 1, 9, 9)) == .unavailable(.permissionDenied))
        #expect(expander.expand(fixture, evidence: .sourceLost, through: occurrenceDate(2026, 1, 9, 9)) == .unavailable(.sourceLost))
        #expect(expander.expand(occurrenceFixture(rule: .init(frequency: .daily, interval: 0)), evidence: .current, through: occurrenceDate(2026, 1, 9, 9)) == .unsupported)
        for purpose in ReminderListPurpose.allCases {
            guard case let .current(items) = expander.expand(occurrenceFixture(purpose: purpose), evidence: .current, through: occurrenceDate(2026, 1, 5, 10)) else {
                Issue.record("Expected \(purpose) fixture")
                return
            }
            #expect(items.first?.listPurpose == purpose)
        }
    }

    private func adapter(records: [EventKitReminderRecord], authorization: EventKitReminderAuthorization = .fullAccess) -> EventKitReminderReadAdapter {
        .init(selections: [selection()], store: FakeStore(records: records, lists: [list()], authorization: authorization))
    }

    private func selection(scope: String = "scope-1") -> TaskSourceSelection {
        .init(configuredScope: .init(id: .init(rawValue: scope), adapterKind: .reminders, exactSourceIdentity: .init(rawValue: "source-1"), displayName: "Errands", contractVersion: .current), accountIdentity: .init(rawValue: "source-1"), listIdentity: .init(rawValue: "list-1"), sourceIdentity: .init(rawValue: "source-1"), permissionDisclosure: .remindersSystemGrantMayPermitReadAndWrite)
    }

    private func list() -> EventKitReminderList { .init(calendarIdentifier: "list-1", sourceIdentifier: "source-1") }

    private func record(id: String, list: String = "list-1", title: String = "Reminder", due: DateComponents? = nil, start: DateComponents? = nil, completed: Bool = false, priority: Int = 0, notes: String? = nil, recurring: Bool = false, recurrence: EventKitReminderRecurrence? = nil, exceptions: EventKitReminderExceptionEvidence = .provenNone, modified: Date? = nil) -> EventKitReminderRecord {
        .init(calendarIdentifier: list, sourceIdentifier: "source-1", reminderIdentifier: id, hasRecurrenceRules: recurring, recurrence: recurrence, recurrenceExceptionEvidence: exceptions, lastModifiedAt: modified ?? date(10), title: title, notes: notes, dueDateComponents: due, startDateComponents: start, isCompleted: completed, completionDate: completed ? date(20) : nil, priority: priority)
    }

    private func components(year: Int, month: Int, day: Int, hour: Int? = nil, timeZone: TimeZone? = nil) -> DateComponents {
        .init(calendar: .current, timeZone: timeZone, year: year, month: month, day: day, hour: hour)
    }

    private func date(_ seconds: TimeInterval) -> Date { Date(timeIntervalSinceReferenceDate: seconds) }

    private func occurrenceFixture(
        start: Date? = occurrenceDate(2026, 1, 5, 9),
        due: Date? = occurrenceDate(2026, 1, 5, 10),
        allDay: Bool = false,
        timeZone: String? = "UTC",
        completed: Bool = true,
        reminder: String = "reminder-1",
        version: String = "version-1",
        list: String = "list-1",
        purpose: ReminderListPurpose = .chores,
        rule: ReminderOccurrenceRule = .init(frequency: .daily, count: 1),
        exceptionStarts: Set<Date> = [],
        ambiguousStarts: Set<Date> = []
    ) -> ReminderOccurrenceFixture {
        let selected = TaskSourceSelection(configuredScope: .init(id: .init(rawValue: "scope-\(list)"), adapterKind: .reminders, exactSourceIdentity: .init(rawValue: "source-1"), displayName: "Household", contractVersion: .current), accountIdentity: .init(rawValue: "source-1"), listIdentity: .init(rawValue: list), sourceIdentity: .init(rawValue: "source-1"), permissionDisclosure: .remindersSystemGrantMayPermitReadAndWrite)
        return .init(selection: selected, reminderIdentifier: reminder, sourceVersion: version, listLabel: "Household list", listPurpose: purpose, scheduledStart: start, dueAt: due, isAllDay: allDay, timeZoneIdentifier: timeZone, isCompleted: completed, completedAt: completed ? occurrenceDate(2026, 1, 4, 9) : nil, ownershipEvidence: "explicit-owner", rule: rule, exceptionStarts: exceptionStarts, ambiguousStarts: ambiguousStarts)
    }

    private static func occurrenceDate(_ year: Int, _ month: Int, _ day: Int, _ hour: Int) -> Date {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar.date(from: .init(timeZone: calendar.timeZone, year: year, month: month, day: day, hour: hour))!
    }

    private func occurrenceDate(_ year: Int, _ month: Int, _ day: Int, _ hour: Int) -> Date {
        Self.occurrenceDate(year, month, day, hour)
    }
}

private final class FakeStore: EventKitReminderStoreReading, @unchecked Sendable {
    let records: [EventKitReminderRecord]
    let lists: [EventKitReminderList]
    let authorization: EventKitReminderAuthorization
    let refresh: EventKitReminderRefreshObservation
    let throwsOnFetch: Bool
    let cancellation: Bool
    let returnsAllListsOnResolve: Bool
    private(set) var requestedListIdentifiers = Set<String>()
    private(set) var fetchedListIdentifiers = Set<String>()

    init(records: [EventKitReminderRecord], lists: [EventKitReminderList], authorization: EventKitReminderAuthorization = .fullAccess, refresh: EventKitReminderRefreshObservation = .current, throwsOnFetch: Bool = false, cancellation: Bool = false, returnsAllListsOnResolve: Bool = false) {
        self.records = records; self.lists = lists; self.authorization = authorization; self.refresh = refresh; self.throwsOnFetch = throwsOnFetch; self.cancellation = cancellation; self.returnsAllListsOnResolve = returnsAllListsOnResolve
    }

    func observedAuthorization() -> EventKitReminderAuthorization { authorization }
    func observedRefresh() -> EventKitReminderRefreshObservation { refresh }
    func resolveLists(identifiers: Set<String>) -> [EventKitReminderList] { requestedListIdentifiers = identifiers; return returnsAllListsOnResolve ? lists : lists.filter { identifiers.contains($0.calendarIdentifier) } }
    func fetchReminders(in lists: [EventKitReminderList]) async throws -> [EventKitReminderRecord] {
        fetchedListIdentifiers = Set(lists.map(\.calendarIdentifier))
        if cancellation { throw CancellationError() }
        if throwsOnFetch { throw FakeError.failed }
        let ids = Set(lists.map(\.calendarIdentifier))
        return records.filter { ids.contains($0.calendarIdentifier) }
    }
}

private enum FakeError: Error { case failed }
