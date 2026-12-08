import CryptoKit
import EventKit
import Foundation

/// A value-only representation of the EventKit fields that Minder reads. Test
/// fixtures implement the same store boundary; they are not permission proof.
struct EventKitReminderRecord: Equatable, Sendable {
    let calendarIdentifier: String
    let sourceIdentifier: String
    let reminderIdentifier: String
    let hasRecurrenceRules: Bool
    /// The concrete EventKit reader records the recurrence dimensions it can
    /// actually observe. A `nil` value for a recurring reminder is deliberately
    /// not treated as a simple rule.
    let recurrence: EventKitReminderRecurrence?
    let recurrenceExceptionEvidence: EventKitReminderExceptionEvidence
    let lastModifiedAt: Date?
    let title: String
    let notes: String?
    let dueDateComponents: DateComponents?
    let startDateComponents: DateComponents?
    let isCompleted: Bool
    let completionDate: Date?
    let priority: Int
}

enum RecurringReminderUnsupportedReason: Equatable, Sendable {
    case missingRule
    case multipleRules
    case unsupportedFrequency
    case unsupportedWeekdayOrdinal
    case unsupportedDailyWeekday
    case unsupportedDailyMonthDay
    case unsupportedWeeklyMonthDay
    case unsupportedMonthlyOrYearlyWeekday
    case unsupportedMonthOrYearDimension
    case unsupportedSetPosition
    case malformedRule
    case ambiguousDate
    case boundedExpansionExceeded
    case unprovenExceptionState
}

enum EventKitReminderRecurrence: Equatable, Sendable {
    case supported(ReminderOccurrenceRule)
    case unsupported(RecurringReminderUnsupportedReason)
}

/// EventKit's broad reminder query does not expose detached-instance or
/// override state. Expansion requires this evidence instead of assuming none.
enum EventKitReminderExceptionEvidence: Equatable, Sendable {
    case provenNone
    case explicitSkippedStarts(Set<Date>)
    case unavailable
}

/// The concrete EventKit reminder API exposes recurrence rules but no
/// detached-instance/override collection at this reader boundary.
enum EventKitReminderConcreteBoundary {
    static func recurrenceExceptionEvidence(hasRecurrenceRules: Bool) -> EventKitReminderExceptionEvidence {
        hasRecurrenceRules ? .unavailable : .provenNone
    }
}

struct EventKitReminderList: Equatable, Sendable {
    let calendarIdentifier: String
    let sourceIdentifier: String
}

enum EventKitReminderAuthorization: Equatable, Sendable {
    case notDetermined
    case fullAccess
    case writeOnly
    case denied
    case restricted
    /// A persisted prior grant is needed to distinguish this from EventKit's
    /// current `denied` result. Until persistence exists it is fixture-only.
    case revoked
    case unavailable

    var taskSourcePermission: SourcePermissionState {
        switch self {
        case .fullAccess: .authorized
        case .notDetermined: .notRequested
        case .denied: .denied
        case .restricted: .restricted
        case .revoked: .revoked
        case .writeOnly, .unavailable: .unavailable
        }
    }
}

/// A source-side observation only. It cannot activate the closed app runtime.
enum EventKitReminderRefreshObservation: Equatable, Sendable {
    case current
    case stale
}

/// This has no permission-request or mutation operation. The EventKit-backed
/// implementation queries only the exact lists handed to it by the adapter.
protocol EventKitReminderStoreReading: Sendable {
    func observedAuthorization() -> EventKitReminderAuthorization
    func observedRefresh() -> EventKitReminderRefreshObservation
    func resolveLists(identifiers: Set<String>) -> [EventKitReminderList]
    func fetchReminders(in lists: [EventKitReminderList]) async throws -> [EventKitReminderRecord]
}

enum ReminderDateSemantics: Equatable, Sendable {
    case none
    case timed(Date)
    case allDay(year: Int, month: Int, day: Int)
    case floating(DateComponents)
}

struct EventKitReminderMetadata: Equatable, Sendable {
    let due: ReminderDateSemantics
    /// EventKit reminder `startDateComponents` is a start, not a time block.
    let scheduledStart: ReminderDateSemantics
    let priority: Int
    let notesFingerprint: String?
}

struct EventKitReminderMappedItem: Equatable, Sendable {
    let item: TaskSourceItem
    let metadata: EventKitReminderMetadata
}

enum EventKitReminderReadState: Equatable, Sendable {
    case current
    case unavailable(TaskSourceUntrustedAdapterObservation)
    case stale
    case removed
    case failed
    case cancelled
    case collision
    case unsupportedRecurringReminder(RecurringReminderUnsupportedReason)
}

struct EventKitReminderReadOutput: Equatable, Sendable {
    let state: EventKitReminderReadState
    let adapterOutputs: [TaskSourceAdapterOutput]
    let mappedItems: [EventKitReminderMappedItem]
}

/// Reads only configured, exact EventKit reminder lists. Its output remains an
/// untrusted adapter observation: the app runtime has no activation bridge.
struct EventKitReminderReadAdapter {
    let selections: [TaskSourceSelection]
    let store: any EventKitReminderStoreReading

    init(selections: [TaskSourceSelection], store: any EventKitReminderStoreReading) {
        self.selections = selections
        self.store = store
    }

    func readSelectedLists(at observedAt: Date) async -> EventKitReminderReadOutput {
        guard hasUniqueExactSelections else {
            return .init(state: .collision, adapterOutputs: [], mappedItems: [])
        }

        let authorization = store.observedAuthorization()
        guard authorization == .fullAccess else {
            let observation = unavailableObservation(for: authorization)
            return .init(
                state: .unavailable(observation),
                adapterOutputs: selections.map { .init(batch: .init(selection: $0, adapterObservation: observation, observedAt: observedAt, items: [])) },
                mappedItems: []
            )
        }

        if store.observedRefresh() == .stale {
            let observation = TaskSourceUntrustedAdapterObservation(permission: .authorized, refresh: .stale, issue: .stale)
            return .init(
                state: .stale,
                adapterOutputs: selections.map { .init(batch: .init(selection: $0, adapterObservation: observation, observedAt: observedAt, items: [])) },
                mappedItems: []
            )
        }

        let requestedListIdentifiers = Set(selections.map { $0.listIdentity.rawValue })
        let resolvedLists = store.resolveLists(identifiers: requestedListIdentifiers)
        // A provider must not return two different list objects under one ID,
        // and two configured scopes must not compete for one provider list.
        // Both cases are ambiguous source evidence, never a process trap.
        let resolvedListIdentifiers = Set(resolvedLists.map(\.calendarIdentifier))
        guard resolvedListIdentifiers.count == resolvedLists.count,
              Set(selections.map { $0.listIdentity.rawValue }).count == selections.count else {
            return .init(state: .collision, adapterOutputs: [], mappedItems: [])
        }
        guard resolvedListIdentifiers.isSubset(of: requestedListIdentifiers) else {
            return .init(state: .collision, adapterOutputs: [], mappedItems: [])
        }
        guard resolvedListIdentifiers == requestedListIdentifiers else {
            return .init(state: .removed, adapterOutputs: [], mappedItems: [])
        }
        let resolvedByIdentifier = Dictionary(uniqueKeysWithValues: resolvedLists.map { ($0.calendarIdentifier, $0) })
        guard selections.allSatisfy({ selection in
            guard let list = resolvedByIdentifier[selection.listIdentity.rawValue] else { return false }
            return selection.accountIdentity.rawValue == list.sourceIdentifier
                && selection.sourceIdentity.rawValue == list.sourceIdentifier
        }) else {
            return .init(state: .removed, adapterOutputs: [], mappedItems: [])
        }

        do {
            try Task.checkCancellation()
            let records = try await store.fetchReminders(in: resolvedLists)
            try Task.checkCancellation()
            let selectedByList = Dictionary(uniqueKeysWithValues: selections.map { ($0.listIdentity.rawValue, $0) })
            var mapped: [EventKitReminderMappedItem] = []
            for record in records {
                guard let selection = selectedByList[record.calendarIdentifier],
                      selection.accountIdentity.rawValue == record.sourceIdentifier,
                      selection.sourceIdentity.rawValue == record.sourceIdentifier else { continue }
                if !record.hasRecurrenceRules {
                    mapped.append(map(record, selection: selection, observedAt: observedAt))
                    continue
                }
                guard let recurrence = record.recurrence else {
                    return .init(state: .unsupportedRecurringReminder(.missingRule), adapterOutputs: [], mappedItems: [])
                }
                guard case let .supported(rule) = recurrence else {
                    if case let .unsupported(reason) = recurrence {
                        return .init(state: .unsupportedRecurringReminder(reason), adapterOutputs: [], mappedItems: [])
                    }
                    return .init(state: .unsupportedRecurringReminder(.malformedRule), adapterOutputs: [], mappedItems: [])
                }
                if let reason = unsupportedExpansionReason(for: rule) {
                    return .init(state: .unsupportedRecurringReminder(reason), adapterOutputs: [], mappedItems: [])
                }
                if record.recurrenceExceptionEvidence == .unavailable {
                    // EventKit exposes this master record and its rule, but not
                    // detached-instance/override evidence. Keep exactly this
                    // observed record; do not manufacture occurrences.
                    mapped.append(map(record, selection: selection, observedAt: observedAt))
                    continue
                }
                guard let fixture = recurrenceFixture(for: record, selection: selection, rule: rule) else {
                    return .init(state: .unsupportedRecurringReminder(.ambiguousDate), adapterOutputs: [], mappedItems: [])
                }
                let expansion = ReminderOccurrenceExpander().expand(
                    fixture,
                    evidence: .current,
                    through: observedAt.addingTimeInterval(90 * 24 * 60 * 60)
                )
                switch expansion {
                case let .current(occurrences):
                    mapped.append(contentsOf: occurrences.map { map($0, from: record, selection: selection, observedAt: observedAt) })
                case .unsupported:
                    return .init(state: .unsupportedRecurringReminder(.boundedExpansionExceeded), adapterOutputs: [], mappedItems: [])
                case let .unsupportedRule(reason):
                    return .init(state: .unsupportedRecurringReminder(reason), adapterOutputs: [], mappedItems: [])
                case .ambiguous:
                    return .init(state: .unsupportedRecurringReminder(.ambiguousDate), adapterOutputs: [], mappedItems: [])
                case .collision:
                    return .init(state: .collision, adapterOutputs: [], mappedItems: [])
                case .unavailable:
                    return .init(state: .failed, adapterOutputs: [], mappedItems: [])
                }
            }
            mapped.sort { $0.item.identity.replayKey < $1.item.identity.replayKey }

            let replayKeys = mapped.map { $0.item.identity.replayKey }
            guard Set(replayKeys).count == replayKeys.count else {
                return .init(state: .collision, adapterOutputs: [], mappedItems: [])
            }

            let outputs = selections.map { selection in
                let items = mapped.filter { $0.item.identity.selection == selection }.map(\.item)
                return TaskSourceAdapterOutput(batch: .init(
                    selection: selection,
                    adapterObservation: .init(permission: .authorized, refresh: .current, issue: nil),
                    observedAt: observedAt,
                    items: items
                ))
            }
            return .init(state: .current, adapterOutputs: outputs, mappedItems: mapped)
        } catch is CancellationError {
            return .init(state: .cancelled, adapterOutputs: [], mappedItems: [])
        } catch {
            return .init(state: .failed, adapterOutputs: [], mappedItems: [])
        }
    }

    private var hasUniqueExactSelections: Bool {
        guard !selections.isEmpty else { return false }
        let keys = selections.map { "\($0.configuredScope.id.rawValue)|\($0.accountIdentity.rawValue)|\($0.listIdentity.rawValue)|\($0.sourceIdentity.rawValue)" }
        return Set(keys).count == keys.count && selections.allSatisfy {
            $0.isWellFormed && $0.bindsConfiguredScope && $0.usesCorrectDisclosure && $0.configuredScope.adapterKind == .reminders
        }
    }

    private func unavailableObservation(for authorization: EventKitReminderAuthorization) -> TaskSourceUntrustedAdapterObservation {
        switch authorization {
        case .denied:
            .init(permission: .denied, refresh: .failed, issue: .permissionDenied)
        case .restricted:
            .init(permission: .restricted, refresh: .failed, issue: .unavailable)
        case .revoked:
            .init(permission: .revoked, refresh: .failed, issue: .permissionRevoked)
        case .notDetermined:
            .init(permission: .unavailable, refresh: .unsupported, issue: .unsupported)
        case .writeOnly, .unavailable:
            .init(permission: .unavailable, refresh: .failed, issue: .unavailable)
        case .fullAccess:
            .init(permission: .authorized, refresh: .current, issue: nil)
        }
    }

    private func map(_ record: EventKitReminderRecord, selection: TaskSourceSelection, observedAt: Date) -> EventKitReminderMappedItem {
        let due = semantics(for: record.dueDateComponents)
        let scheduledStart = semantics(for: record.startDateComponents)
        let sourceVersion = sourceVersion(for: record)
        let completion: TaskCompletionState = record.isCompleted ? .completed(at: record.completionDate ?? record.lastModifiedAt ?? observedAt) : .open
        var reasons: Set<TaskSourceAppearanceReason> = [.selectedList]
        if !record.isCompleted { reasons.insert(.incomplete) }
        if case .timed = due { reasons.insert(.dueDate) }
        let identity = TaskSourceItemIdentity(
            selection: selection,
            recordIdentity: .init(rawValue: record.reminderIdentifier),
            // For a non-recurring EventKit reminder, the record is its only
            // occurrence, so calendarItemIdentifier is the exact occurrence.
            occurrenceIdentity: .init(rawValue: record.reminderIdentifier),
            sourceVersion: sourceVersion,
            recordKind: .reminder
        )
        let item = TaskSourceItem(
            identity: identity,
            role: .task,
            displayTitle: record.title,
            contentFingerprint: fingerprint(record.title),
            temporalFacts: .init(dueAt: timedDate(from: due), scheduledBlock: nil, meetingStart: nil),
            completion: completion,
            assignee: nil,
            providerStatus: .init(opaqueValue: record.isCompleted ? "completed" : "incomplete", observedAt: observedAt),
            appearanceReasons: reasons,
            provenance: .init(
                configuredScopeID: selection.configuredScope.id,
                sourceIdentity: selection.sourceIdentity,
                evidenceID: .init(rawValue: stableUUID(seed: "eventkit-reminder-evidence|\(identity.replayKey)|\(sourceVersion)")),
                observedAt: observedAt,
                sourceVersion: sourceVersion
            )
        )
        return .init(item: item, metadata: .init(due: due, scheduledStart: scheduledStart, priority: record.priority, notesFingerprint: record.notes.map(fingerprint)))
    }

    private func recurrenceFixture(for record: EventKitReminderRecord, selection: TaskSourceSelection, rule: ReminderOccurrenceRule) -> ReminderOccurrenceFixture? {
        let scheduledStart = recurrenceDate(from: record.startDateComponents)
        let due = recurrenceDate(from: record.dueDateComponents)
        let start = scheduledStart ?? due
        let isAllDay = isAllDayComponents(record.startDateComponents ?? record.dueDateComponents)
        guard start != nil else { return nil }
        let zone = isAllDay ? "UTC" : (record.startDateComponents ?? record.dueDateComponents)?.timeZone?.identifier
        guard zone != nil else { return nil }
        return .init(
            selection: selection,
            reminderIdentifier: record.reminderIdentifier,
            sourceVersion: sourceVersion(for: record),
            listLabel: selection.configuredScope.displayName,
            listPurpose: .unknown,
            scheduledStart: scheduledStart,
            dueAt: due,
            isAllDay: isAllDay,
            timeZoneIdentifier: zone,
            isCompleted: record.isCompleted,
            completedAt: record.completionDate,
            ownershipEvidence: nil,
            rule: rule,
            exceptionStarts: exceptionStarts(from: record.recurrenceExceptionEvidence)
        )
    }

    private func map(_ occurrence: ReminderOccurrence, from record: EventKitReminderRecord, selection: TaskSourceSelection, observedAt: Date) -> EventKitReminderMappedItem {
        let sourceVersion = occurrence.sourceVersion
        let completion: TaskCompletionState = occurrence.isCompleted ? .completed(at: occurrence.completedAt ?? record.lastModifiedAt ?? observedAt) : .open
        var reasons: Set<TaskSourceAppearanceReason> = [.selectedList]
        if !occurrence.isCompleted { reasons.insert(.incomplete) }
        if occurrence.dueAt != nil { reasons.insert(.dueDate) }
        let identity = TaskSourceItemIdentity(
            selection: selection,
            recordIdentity: .init(rawValue: record.reminderIdentifier),
            occurrenceIdentity: .init(rawValue: occurrence.occurrenceIdentity),
            sourceVersion: sourceVersion,
            recordKind: .reminder
        )
        let item = TaskSourceItem(
            identity: identity,
            role: .task,
            displayTitle: record.title,
            contentFingerprint: fingerprint(record.title),
            temporalFacts: .init(dueAt: occurrence.isAllDay ? nil : occurrence.dueAt, scheduledBlock: nil, meetingStart: nil),
            completion: completion,
            assignee: nil,
            providerStatus: .init(opaqueValue: occurrence.isCompleted ? "completed" : "incomplete", observedAt: observedAt),
            appearanceReasons: reasons,
            provenance: .init(
                configuredScopeID: selection.configuredScope.id,
                sourceIdentity: selection.sourceIdentity,
                evidenceID: .init(rawValue: stableUUID(seed: "eventkit-reminder-evidence|\(identity.replayKey)|\(sourceVersion)")),
                observedAt: observedAt,
                sourceVersion: sourceVersion
            )
        )
        let due: ReminderDateSemantics = dateSemantics(occurrence.dueAt, isAllDay: occurrence.isAllDay)
        let start: ReminderDateSemantics = dateSemantics(occurrence.scheduledStart, isAllDay: occurrence.isAllDay)
        return .init(item: item, metadata: .init(due: due, scheduledStart: start, priority: record.priority, notesFingerprint: record.notes.map(fingerprint)))
    }

    private func sourceVersion(for record: EventKitReminderRecord) -> String {
        let due = semantics(for: record.dueDateComponents)
        let scheduledStart = semantics(for: record.startDateComponents)
        let material = [record.reminderIdentifier, record.lastModifiedAt.map { String($0.timeIntervalSince1970) } ?? "none", String(record.isCompleted), record.completionDate.map { String($0.timeIntervalSince1970) } ?? "none", String(record.priority), fingerprint(record.title), record.notes.map(fingerprint) ?? "none", String(describing: due), String(describing: scheduledStart), canonicalRecurrence(record.recurrence), canonicalExceptions(record.recurrenceExceptionEvidence)].joined(separator: "|")
        return "eventkit-reminder-v2:" + fingerprint(material)
    }

    private func unsupportedExpansionReason(for rule: ReminderOccurrenceRule) -> RecurringReminderUnsupportedReason? {
        unsupportedRecurringReminderRuleReason(for: rule)
    }

    private func recurrenceDate(from components: DateComponents?) -> Date? {
        guard let components, let year = components.year, let month = components.month, let day = components.day else { return nil }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = components.timeZone ?? TimeZone(identifier: "UTC")!
        let requested = DateComponents(
            timeZone: calendar.timeZone,
            year: year,
            month: month,
            day: day,
            hour: components.hour ?? 0,
            minute: components.minute ?? 0,
            second: components.second ?? 0
        )
        guard let date = calendar.date(from: requested) else { return nil }
        let roundTrip = calendar.dateComponents([.year, .month, .day, .hour, .minute, .second], from: date)
        guard roundTrip.year == requested.year,
              roundTrip.month == requested.month,
              roundTrip.day == requested.day,
              roundTrip.hour == requested.hour,
              roundTrip.minute == requested.minute,
              roundTrip.second == requested.second else { return nil }

        // A repeated fall-back wall time maps to two distinct instants. EventKit
        // components do not select one, so the adapter must not invent it.
        if components.hour != nil {
            let searchStart = calendar.startOfDay(for: date).addingTimeInterval(-1)
            let wallTime = DateComponents(hour: requested.hour, minute: requested.minute, second: requested.second)
            let first = calendar.nextDate(after: searchStart, matching: wallTime, matchingPolicy: .strict, repeatedTimePolicy: .first, direction: .forward)
            let last = calendar.nextDate(after: searchStart, matching: wallTime, matchingPolicy: .strict, repeatedTimePolicy: .last, direction: .forward)
            if let first, let last,
               calendar.isDate(first, inSameDayAs: date),
               calendar.isDate(last, inSameDayAs: date),
               first != last { return nil }
        }
        return date
    }

    private func isAllDayComponents(_ components: DateComponents?) -> Bool {
        guard let components else { return false }
        return components.year != nil && components.month != nil && components.day != nil && components.hour == nil && components.minute == nil && components.second == nil
    }

    private func exceptionStarts(from evidence: EventKitReminderExceptionEvidence) -> Set<Date> {
        if case let .explicitSkippedStarts(starts) = evidence { return starts }
        return []
    }

    private func dateSemantics(_ date: Date?, isAllDay: Bool) -> ReminderDateSemantics {
        guard let date else { return .none }
        guard isAllDay else { return .timed(date) }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        return .allDay(year: parts.year!, month: parts.month!, day: parts.day!)
    }

    private func canonicalRecurrence(_ recurrence: EventKitReminderRecurrence?) -> String {
        guard let recurrence else { return "none" }
        switch recurrence {
        case let .supported(rule):
            let weekdays = rule.weekdays.sorted().map { String($0) }.joined(separator: ",")
            let monthDays = rule.monthDays.sorted().map { String($0) }.joined(separator: ",")
            let end = rule.end.map { String($0.timeIntervalSinceReferenceDate) } ?? "none"
            let count = rule.count.map { String($0) } ?? "none"
            let fields = ["supported", rule.frequency.rawValue, String(rule.interval), weekdays, monthDays, end, count]
            return fields.map { "\($0.utf8.count):\($0)" }.joined()
        case let .unsupported(reason):
            return "unsupported:\(canonicalReason(reason))"
        }
    }

    private func canonicalExceptions(_ evidence: EventKitReminderExceptionEvidence) -> String {
        switch evidence {
        case .provenNone: return "none"
        case .unavailable: return "unavailable"
        case let .explicitSkippedStarts(starts):
            let timestamps = starts.map { $0.timeIntervalSinceReferenceDate }.sorted()
            return "skipped:" + timestamps.map { String($0) }.joined(separator: ",")
        }
    }

    private func canonicalReason(_ reason: RecurringReminderUnsupportedReason) -> String {
        switch reason {
        case .missingRule: "missing-rule"
        case .multipleRules: "multiple-rules"
        case .unsupportedFrequency: "unsupported-frequency"
        case .unsupportedWeekdayOrdinal: "unsupported-weekday-ordinal"
        case .unsupportedDailyWeekday: "unsupported-daily-weekday"
        case .unsupportedDailyMonthDay: "unsupported-daily-month-day"
        case .unsupportedWeeklyMonthDay: "unsupported-weekly-month-day"
        case .unsupportedMonthlyOrYearlyWeekday: "unsupported-monthly-yearly-weekday"
        case .unsupportedMonthOrYearDimension: "unsupported-month-year-dimension"
        case .unsupportedSetPosition: "unsupported-set-position"
        case .malformedRule: "malformed-rule"
        case .ambiguousDate: "ambiguous-date"
        case .boundedExpansionExceeded: "bounded-expansion-exceeded"
        case .unprovenExceptionState: "unproven-exception-state"
        }
    }

    private func semantics(for components: DateComponents?) -> ReminderDateSemantics {
        guard let components else { return .none }
        guard let year = components.year, let month = components.month, let day = components.day else { return .floating(components) }
        guard components.hour != nil || components.minute != nil else { return .allDay(year: year, month: month, day: day) }
        guard let timeZone = components.timeZone, let date = Calendar(identifier: .gregorian).date(from: components) else { return .floating(components) }
        _ = timeZone
        return .timed(date)
    }

    private func timedDate(from semantics: ReminderDateSemantics) -> Date? {
        guard case let .timed(date) = semantics else { return nil }
        return date
    }

    private func fingerprint(_ value: String) -> String {
        SHA256.hash(data: Data(value.utf8)).map { String(format: "%02x", $0) }.joined()
    }

    private func stableUUID(seed: String) -> UUID {
        let digest = Array(SHA256.hash(data: Data(seed.utf8)))
        let bytes = [
            digest[0], digest[1], digest[2], digest[3], digest[4], digest[5], digest[6], digest[7],
            digest[8], digest[9], digest[10], digest[11], digest[12], digest[13], digest[14], digest[15]
        ]
        let hex = bytes.map { String(format: "%02x", $0) }.joined()
        let formatted = "\(hex.prefix(8))-\(hex.dropFirst(8).prefix(4))-4\(hex.dropFirst(13).prefix(3))-8\(hex.dropFirst(17).prefix(3))-\(hex.dropFirst(20).prefix(12))"
        return UUID(uuidString: formatted)!
    }
}

// MARK: - Provider-neutral recurring occurrence expansion

/// This fixture-facing boundary deliberately stays separate from EventKit.
/// The direct EventKit reader above continues to reject recurring records until
/// the platform supplies the evidence needed to construct one of these inputs.
enum ReminderOccurrenceFrequency: String, CaseIterable, Equatable, Sendable {
    case daily
    case weekly
    case monthly
    case yearly
}

struct ReminderOccurrenceRule: Equatable, Sendable {
    let frequency: ReminderOccurrenceFrequency
    let interval: Int
    let weekdays: Set<Int>
    let monthDays: Set<Int>
    let end: Date?
    let count: Int?

    init(
        frequency: ReminderOccurrenceFrequency,
        interval: Int = 1,
        weekdays: Set<Int> = [],
        monthDays: Set<Int> = [],
        end: Date? = nil,
        count: Int? = nil
    ) {
        self.frequency = frequency
        self.interval = interval
        self.weekdays = weekdays
        self.monthDays = monthDays
        self.end = end
        self.count = count
    }
}

/// The local expander implements only the dimensions represented by each
/// frequency. Reject combinations whose omitted dimension would otherwise be
/// silently ignored and broaden the reviewed reminder series.
private func unsupportedRecurringReminderRuleReason(
    for rule: ReminderOccurrenceRule
) -> RecurringReminderUnsupportedReason? {
    switch rule.frequency {
    case .daily:
        if !rule.weekdays.isEmpty { return .unsupportedDailyWeekday }
        if !rule.monthDays.isEmpty { return .unsupportedDailyMonthDay }
        return nil
    case .weekly:
        return rule.monthDays.isEmpty ? nil : .unsupportedWeeklyMonthDay
    case .monthly, .yearly:
        return rule.weekdays.isEmpty ? nil : .unsupportedMonthlyOrYearlyWeekday
    }
}

enum ReminderOccurrenceEvidence: Equatable, Sendable {
    case current
    case stale
    case permissionDenied
    case sourceLost
    case removed
}

enum ReminderListPurpose: String, CaseIterable, Equatable, Sendable {
    case personal
    case chores
    case errands
    case shopping
    case packing
    case mealPreparation
    case other
    case unknown
}

struct ReminderOccurrenceFixture: Equatable, Sendable {
    let selection: TaskSourceSelection
    let reminderIdentifier: String
    let sourceVersion: String
    let listLabel: String
    let listPurpose: ReminderListPurpose
    let scheduledStart: Date?
    let dueAt: Date?
    let isAllDay: Bool
    let timeZoneIdentifier: String?
    let isCompleted: Bool
    let completedAt: Date?
    let ownershipEvidence: String?
    let rule: ReminderOccurrenceRule
    let exceptionStarts: Set<Date>
    /// A provider may explicitly flag local times it cannot distinguish without
    /// inventing a value (for example a repeated or nonexistent DST wall time).
    let ambiguousStarts: Set<Date>

    init(
        selection: TaskSourceSelection,
        reminderIdentifier: String,
        sourceVersion: String,
        listLabel: String,
        listPurpose: ReminderListPurpose,
        scheduledStart: Date?,
        dueAt: Date?,
        isAllDay: Bool,
        timeZoneIdentifier: String?,
        isCompleted: Bool,
        completedAt: Date?,
        ownershipEvidence: String?,
        rule: ReminderOccurrenceRule,
        exceptionStarts: Set<Date> = [],
        ambiguousStarts: Set<Date> = []
    ) {
        self.selection = selection
        self.reminderIdentifier = reminderIdentifier
        self.sourceVersion = sourceVersion
        self.listLabel = listLabel
        self.listPurpose = listPurpose
        self.scheduledStart = scheduledStart
        self.dueAt = dueAt
        self.isAllDay = isAllDay
        self.timeZoneIdentifier = timeZoneIdentifier
        self.isCompleted = isCompleted
        self.completedAt = completedAt
        self.ownershipEvidence = ownershipEvidence
        self.rule = rule
        self.exceptionStarts = exceptionStarts
        self.ambiguousStarts = ambiguousStarts
    }
}

struct ReminderOccurrence: Equatable, Sendable {
    let occurrenceIdentity: String
    let accountIdentity: String
    let sourceIdentity: String
    let listIdentity: String
    let reminderIdentifier: String
    let sourceVersion: String
    let occurrenceStart: Date
    let dueAt: Date?
    let scheduledStart: Date?
    let isAllDay: Bool
    let timeZoneIdentifier: String?
    let isCompleted: Bool
    let completedAt: Date?
    let ownershipEvidence: String?
    let listLabel: String
    let listPurpose: ReminderListPurpose
}

enum ReminderOccurrenceExpansion: Equatable, Sendable {
    case current([ReminderOccurrence])
    case unavailable(ReminderOccurrenceEvidence)
    case unsupported
    case unsupportedRule(RecurringReminderUnsupportedReason)
    case ambiguous
    case collision
}

/// A bounded, deterministic expansion seam for a reviewed provider fixture.
/// It performs no source access and never converts a reminder into a calendar
/// event. The caller supplies observed source evidence; non-current evidence is
/// returned unchanged rather than guessed around.
struct ReminderOccurrenceExpander {
    let maximumOccurrences: Int
    let maximumCandidateDays: Int

    init(maximumOccurrences: Int = 128, maximumCandidateDays: Int = 3_660) {
        self.maximumOccurrences = maximumOccurrences
        self.maximumCandidateDays = maximumCandidateDays
    }

    func expand(
        _ fixture: ReminderOccurrenceFixture,
        evidence: ReminderOccurrenceEvidence,
        through horizon: Date
    ) -> ReminderOccurrenceExpansion {
        guard evidence == .current else { return .unavailable(evidence) }
        guard maximumOccurrences > 0, maximumCandidateDays > 0,
              fixture.selection.isWellFormed,
              fixture.selection.bindsConfiguredScope,
              fixture.selection.configuredScope.adapterKind == .reminders,
              isSafe(fixture.reminderIdentifier),
              isSafe(fixture.sourceVersion),
              isSafe(fixture.listLabel),
              fixture.ownershipEvidence.map(isSafe) ?? true,
              fixture.rule.interval > 0,
              fixture.rule.count.map({ $0 > 0 }) ?? true,
              fixture.rule.weekdays.allSatisfy({ (1...7).contains($0) }),
              fixture.rule.monthDays.allSatisfy({ (1...31).contains($0) }) else {
            return .unsupported
        }
        if let reason = unsupportedRecurringReminderRuleReason(for: fixture.rule) {
            return .unsupportedRule(reason)
        }
        guard let anchor = fixture.scheduledStart ?? fixture.dueAt,
              anchor.isFiniteTime,
              horizon.isFiniteTime,
              let calendar = calendar(for: fixture) else {
            return .ambiguous
        }
        guard fixture.rule.end.map({ $0.isFiniteTime }) ?? true,
              fixture.completedAt.map({ $0.isFiniteTime }) ?? true else { return .unsupported }

        let end = min(horizon, fixture.rule.end ?? horizon)
        guard anchor <= end else { return .current([]) }
        var cursor = anchor
        var emitted: [ReminderOccurrence] = []
        var generated = 0
        var candidateDays = 0
        let dueOffset = fixture.scheduledStart.flatMap { start in fixture.dueAt.map { $0.timeIntervalSince(start) } }

        while cursor <= end {
            guard candidateDays < maximumCandidateDays else { return .unsupported }
            candidateDays += 1
            guard generated < maximumOccurrences else { return .unsupported }
            guard preservesWallClock(cursor, anchor: anchor, calendar: calendar, allDay: fixture.isAllDay) else { return .ambiguous }
            if fixture.ambiguousStarts.contains(cursor) { return .ambiguous }
            if matches(cursor, anchor: anchor, rule: fixture.rule, calendar: calendar) {
                generated += 1
                if !fixture.exceptionStarts.contains(cursor) {
                    let due = dueOffset.map { cursor.addingTimeInterval($0) } ?? (fixture.scheduledStart == nil ? cursor : nil)
                    let occurrence = ReminderOccurrence(
                        occurrenceIdentity: occurrenceIdentity(for: fixture, start: cursor),
                        accountIdentity: fixture.selection.accountIdentity.rawValue,
                        sourceIdentity: fixture.selection.sourceIdentity.rawValue,
                        listIdentity: fixture.selection.listIdentity.rawValue,
                        reminderIdentifier: fixture.reminderIdentifier,
                        sourceVersion: fixture.sourceVersion,
                        occurrenceStart: cursor,
                        dueAt: due,
                        scheduledStart: fixture.scheduledStart == nil ? nil : cursor,
                        isAllDay: fixture.isAllDay,
                        timeZoneIdentifier: fixture.timeZoneIdentifier,
                        isCompleted: fixture.isCompleted,
                        completedAt: fixture.completedAt,
                        ownershipEvidence: fixture.ownershipEvidence,
                        listLabel: fixture.listLabel,
                        listPurpose: fixture.listPurpose
                    )
                    emitted.append(occurrence)
                }
                if fixture.rule.count == generated { break }
            }
            guard let next = calendar.date(byAdding: .day, value: 1, to: cursor), next > cursor else { return .ambiguous }
            cursor = next
        }
        let identities = emitted.map(\.occurrenceIdentity)
        guard Set(identities).count == identities.count else { return .collision }
        return .current(emitted)
    }

    private func calendar(for fixture: ReminderOccurrenceFixture) -> Calendar? {
        var calendar = Calendar(identifier: .gregorian)
        if let identifier = fixture.timeZoneIdentifier {
            guard let timeZone = TimeZone(identifier: identifier) else { return nil }
            calendar.timeZone = timeZone
        } else {
            guard fixture.isAllDay, let utc = TimeZone(identifier: "UTC") else { return nil }
            // All-day EventKit components have no instant or device-zone
            // authority. UTC is the explicit, stable expansion frame.
            calendar.timeZone = utc
        }
        return calendar
    }

    private func matches(_ date: Date, anchor: Date, rule: ReminderOccurrenceRule, calendar: Calendar) -> Bool {
        let dayDistance = calendar.dateComponents([.day], from: calendar.startOfDay(for: anchor), to: calendar.startOfDay(for: date)).day ?? -1
        guard dayDistance >= 0 else { return false }
        switch rule.frequency {
        case .daily:
            return dayDistance % rule.interval == 0
        case .weekly:
            let weekDistance = dayDistance / 7
            let allowedDays: Set<Int> = rule.weekdays.isEmpty ? [calendar.component(.weekday, from: anchor)] : rule.weekdays
            return weekDistance % rule.interval == 0 && allowedDays.contains(calendar.component(.weekday, from: date))
        case .monthly:
            let months = calendar.dateComponents([.month], from: anchor, to: date).month ?? -1
            let allowedDays: Set<Int> = rule.monthDays.isEmpty ? [calendar.component(.day, from: anchor)] : rule.monthDays
            return months >= 0 && months % rule.interval == 0 && allowedDays.contains(calendar.component(.day, from: date))
        case .yearly:
            let years = calendar.dateComponents([.year], from: anchor, to: date).year ?? -1
            let allowedDays: Set<Int> = rule.monthDays.isEmpty ? [calendar.component(.day, from: anchor)] : rule.monthDays
            return years >= 0 && years % rule.interval == 0
                && calendar.component(.month, from: date) == calendar.component(.month, from: anchor)
                && allowedDays.contains(calendar.component(.day, from: date))
        }
    }

    private func preservesWallClock(_ date: Date, anchor: Date, calendar: Calendar, allDay: Bool) -> Bool {
        let anchorParts = calendar.dateComponents(allDay ? [.year, .month, .day] : [.hour, .minute, .second], from: anchor)
        let candidateParts = calendar.dateComponents(allDay ? [.year, .month, .day] : [.hour, .minute, .second], from: date)
        if allDay { return candidateParts.year != nil && candidateParts.month != nil && candidateParts.day != nil }
        return anchorParts.hour == candidateParts.hour
            && anchorParts.minute == candidateParts.minute
            && anchorParts.second == candidateParts.second
    }

    private func occurrenceIdentity(for fixture: ReminderOccurrenceFixture, start: Date) -> String {
        let material = [
            fixture.selection.accountIdentity.rawValue,
            fixture.selection.sourceIdentity.rawValue,
            fixture.selection.listIdentity.rawValue,
            fixture.reminderIdentifier,
            String(start.timeIntervalSinceReferenceDate)
        ].map { "\($0.utf8.count):\($0)" }.joined(separator: "")
        let digest = SHA256.hash(data: Data(material.utf8)).map { String(format: "%02x", $0) }.joined()
        return "reminder-occurrence-v1:\(digest)"
    }

    private func isSafe(_ value: String) -> Bool {
        !value.isEmpty && value.utf8.count <= 512 && !value.unicodeScalars.contains { scalar in
            scalar.properties.generalCategory == .control || scalar.properties.generalCategory == .format
        }
    }
}

private extension Date {
    var isFiniteTime: Bool { timeIntervalSinceReferenceDate.isFinite }
}

/// The concrete EventKit bridge is read-only. It deliberately has no access
/// request, persistence, or reminder mutation API.
final class EventKitReminderStoreReader: EventKitReminderStoreReading, @unchecked Sendable {
    private let eventStore: EKEventStore

    init(eventStore: EKEventStore = EKEventStore()) {
        self.eventStore = eventStore
    }

    func observedAuthorization() -> EventKitReminderAuthorization {
        let status = EKEventStore.authorizationStatus(for: .reminder)
        if #available(iOS 17.0, *) {
            switch status {
            case .fullAccess: return .fullAccess
            case .writeOnly: return .writeOnly
            default: break
            }
        }
        switch status {
        case .notDetermined: return .notDetermined
        case .denied: return .denied
        case .restricted: return .restricted
        case .authorized: return .fullAccess
        case .fullAccess: return .fullAccess
        case .writeOnly: return .writeOnly
        @unknown default: return .unavailable
        }
    }

    func observedRefresh() -> EventKitReminderRefreshObservation { .current }

    func resolveLists(identifiers: Set<String>) -> [EventKitReminderList] {
        eventStore.calendars(for: .reminder).compactMap { calendar in
            guard identifiers.contains(calendar.calendarIdentifier), let sourceIdentifier = calendar.source?.sourceIdentifier else { return nil }
            return .init(calendarIdentifier: calendar.calendarIdentifier, sourceIdentifier: sourceIdentifier)
        }
    }

    func fetchReminders(in lists: [EventKitReminderList]) async throws -> [EventKitReminderRecord] {
        let listIDs = Set(lists.map(\.calendarIdentifier))
        let calendars = eventStore.calendars(for: .reminder).filter { listIDs.contains($0.calendarIdentifier) }
        guard calendars.count == lists.count else { throw EventKitReminderReadError.selectedListRemoved }
        let predicate = eventStore.predicateForReminders(in: calendars)
        return try await withTaskCancellationHandler(operation: {
            try Task.checkCancellation()
            return try await withCheckedThrowingContinuation { continuation in
                eventStore.fetchReminders(matching: predicate) { reminders in
                    if Task.isCancelled {
                        continuation.resume(throwing: CancellationError())
                        return
                    }
                    let records = (reminders ?? []).compactMap { reminder -> EventKitReminderRecord? in
                        guard let sourceIdentifier = reminder.calendar.source?.sourceIdentifier else { return nil }
                        return .init(
                            calendarIdentifier: reminder.calendar.calendarIdentifier,
                            sourceIdentifier: sourceIdentifier,
                            reminderIdentifier: reminder.calendarItemIdentifier,
                            hasRecurrenceRules: reminder.hasRecurrenceRules,
                            recurrence: self.recurrence(for: reminder),
                            recurrenceExceptionEvidence: EventKitReminderConcreteBoundary.recurrenceExceptionEvidence(hasRecurrenceRules: reminder.hasRecurrenceRules),
                            lastModifiedAt: reminder.lastModifiedDate,
                            title: reminder.title,
                            notes: reminder.notes,
                            dueDateComponents: reminder.dueDateComponents,
                            startDateComponents: reminder.startDateComponents,
                            isCompleted: reminder.isCompleted,
                            completionDate: reminder.completionDate,
                            priority: reminder.priority
                        )
                    }
                    continuation.resume(returning: records)
                }
            }
        }, onCancel: {})
    }

    private func recurrence(for reminder: EKReminder) -> EventKitReminderRecurrence? {
        guard reminder.hasRecurrenceRules else { return nil }
        guard let rules = reminder.recurrenceRules, rules.count == 1, let rule = rules.first else {
            return .unsupported(rulesCountReason(reminder.recurrenceRules?.count ?? 0))
        }
        guard rule.daysOfTheYear == nil, rule.weeksOfTheYear == nil, rule.monthsOfTheYear == nil else {
            return .unsupported(.unsupportedMonthOrYearDimension)
        }
        guard rule.setPositions == nil else { return .unsupported(.unsupportedSetPosition) }
        let weekdays = rule.daysOfTheWeek ?? []
        guard weekdays.allSatisfy({ $0.weekNumber == 0 }) else { return .unsupported(.unsupportedWeekdayOrdinal) }
        let weekdayValues = Set(weekdays.map { Int($0.dayOfTheWeek.rawValue) })
        let monthDays = Set((rule.daysOfTheMonth ?? []).map(\.intValue))
        let frequency: ReminderOccurrenceFrequency
        switch rule.frequency {
        case .daily: frequency = .daily
        case .weekly: frequency = .weekly
        case .monthly: frequency = .monthly
        case .yearly: frequency = .yearly
        @unknown default: return .unsupported(.unsupportedFrequency)
        }
        let end = rule.recurrenceEnd
        let count = end?.occurrenceCount == 0 ? nil : Int(end?.occurrenceCount ?? 0)
        guard rule.interval > 0, count.map({ $0 > 0 }) ?? true,
              weekdayValues.allSatisfy({ (1...7).contains($0) }),
              monthDays.allSatisfy({ (1...31).contains($0) }) else {
            return .unsupported(.malformedRule)
        }
        let supportedRule = ReminderOccurrenceRule(frequency: frequency, interval: rule.interval, weekdays: weekdayValues, monthDays: monthDays, end: end?.endDate, count: count)
        if let reason = unsupportedRecurringReminderRuleReason(for: supportedRule) {
            return .unsupported(reason)
        }
        return .supported(supportedRule)
    }

    private func rulesCountReason(_ count: Int) -> RecurringReminderUnsupportedReason {
        count == 0 ? .missingRule : .multipleRules
    }
}

private enum EventKitReminderReadError: Error {
    case selectedListRemoved
}
