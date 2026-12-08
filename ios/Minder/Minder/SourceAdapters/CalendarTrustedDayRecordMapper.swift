import Foundation

/// Converts one bounded EventKit read into the exact Today rows that it can
/// prove. The mapper deliberately returns no rows for an ambiguous or changed
/// read: source evidence must describe each raw event once, not approximately.
@MainActor
enum CalendarTrustedDayRecordMapper {
    /// The caller-resolved Calendar row for the existing Today hierarchy. The
    /// raw EventKit values remain the source authority; only these two
    /// app-owned overlays may change its presentation.
    struct ResolvedPresentationOccurrence {
        let occurrence: ActivityOccurrence
        let appearance: ActivityAppearanceSnapshot?
        let reviewedDestination: ReviewedCalendarDestinationBinding?

        init(
            occurrence: ActivityOccurrence,
            appearance: ActivityAppearanceSnapshot? = nil,
            reviewedDestination: ReviewedCalendarDestinationBinding? = nil
        ) {
            self.occurrence = occurrence
            self.appearance = appearance
            self.reviewedDestination = reviewedDestination
        }
    }

    static func records(
        rawEventSnapshots: [CalendarEventSnapshot],
        evidence: [SourceEvidence],
        calendar: CalendarChoice,
        attentionRole: CalendarAttentionRole,
        day: Date,
        dayCalendar: Calendar,
        resolvedPresentationOccurrences: [ResolvedPresentationOccurrence]
    ) -> [TrustedTodayProjector.Record]? {
        guard let interval = dayCalendar.dateInterval(of: .day, for: day),
              Set(rawEventSnapshots.map(\.canonicalOccurrenceKey)).count == rawEventSnapshots.count,
              Set(evidence.map(\.id)).count == evidence.count,
              Set(resolvedPresentationOccurrences.map(\.occurrence.id.occurrenceKey)).count == resolvedPresentationOccurrences.count,
              Set(resolvedPresentationOccurrences.map(\.occurrence.id.occurrenceKey)) == Set(rawEventSnapshots.map(\.canonicalOccurrenceKey)) else {
            return nil
        }

        let evidenceByOccurrence = Dictionary(grouping: evidence, by: { $0.occurrenceIdentity?.rawValue })
        guard evidenceByOccurrence.keys.allSatisfy({ $0 != nil }) else { return nil }

        var records: [TrustedTodayProjector.Record] = []
        for event in rawEventSnapshots {
            guard event.calendarIdentifier == calendar.id,
                  !event.isCanceled,
                  event.end > event.start,
                  event.start < interval.end,
                  event.end > interval.start,
                  let matches = evidenceByOccurrence[event.canonicalOccurrenceKey],
                  matches.count == 1,
                  let sourceEvidence = matches.first,
                  evidenceMatches(event, sourceEvidence: sourceEvidence, calendar: calendar),
                  let resolved = resolvedPresentationOccurrences.first(where: {
                      $0.occurrence.id.occurrenceKey == event.canonicalOccurrenceKey
                  }),
                  let occurrence = resolvedOccurrence(
                      from: event,
                      attentionRole: attentionRole,
                      presentation: resolved
                  ) else {
                return nil
            }
            records.append(.init(
                item: .calendar(occurrence),
                evidenceID: sourceEvidence.id,
                configuredSourceScopeID: calendar.trustedDayConfiguredScope.id,
                kind: .calendarEvent
            ))
        }

        guard Set(evidenceByOccurrence.keys.compactMap { $0 }) == Set(rawEventSnapshots.map(\.canonicalOccurrenceKey)) else {
            return nil
        }
        return records.sorted { TodayCardItem.precedes($0.item, $1.item) }
    }

    private static func resolvedOccurrence(
        from event: CalendarEventSnapshot,
        attentionRole: CalendarAttentionRole,
        presentation: ResolvedPresentationOccurrence
    ) -> ActivityOccurrence? {
        var expected = CalendarOccurrenceMapper.occurrence(from: event)
        expected.sourceAttentionRole = attentionRole

        if let appearance = presentation.appearance {
            guard appearance.calendarIdentifier == expected.id.calendarIdentifier,
                  appearance.sourceEventIdentifier == expected.id.sourceEventIdentifier,
                  appearance.stableKey == ActivityAppearanceIdentity(activity: expected).stableKey else {
                return nil
            }
            expected = ActivityAppearanceStore.apply(appearance, to: expected)
        }

        if let reviewedDestination = presentation.reviewedDestination {
            guard expected.exactDestination == nil,
                  expected.locationName?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false,
                  reviewedDestination.matches(expected) else {
                return nil
            }
            expected.exactDestination = reviewedDestination.destination
        }

        return presentation.occurrence == expected ? expected : nil
    }

    private static func evidenceMatches(
        _ event: CalendarEventSnapshot,
        sourceEvidence: SourceEvidence,
        calendar: CalendarChoice
    ) -> Bool {
        let scope = calendar.trustedDayConfiguredScope
        guard sourceEvidence.configuredSourceScopeID == scope.id,
              sourceEvidence.exactSourceIdentity == scope.exactSourceIdentity,
              sourceEvidence.occurrenceIdentity?.rawValue == event.canonicalOccurrenceKey,
              sourceEvidence.recordKind == .calendarEvent else {
            return false
        }

        var expected: [(SourceFieldMeaning, SourceFieldValue)] = [
            (.title, .text(event.title.isEmpty ? "Untitled event" : event.title)),
            (.start, .instant(event.start)),
            (.end, .instant(event.end)),
            (.status, .boolean(event.isCanceled))
        ]
        if let location = event.location?.trimmingCharacters(in: .whitespacesAndNewlines), !location.isEmpty {
            expected.append((.location, .text(location)))
        }

        return expected.allSatisfy { meaning, value in
            sourceEvidence.fieldEvidence.filter { $0.meaning == meaning && $0.value == value }.count == 1
        }
    }
}
