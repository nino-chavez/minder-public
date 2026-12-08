import Foundation

/// Rebuilds the exact caller-owned Calendar presentation input from the same
/// values legacy Today already displays. It reads no store and never fills a
/// gap: an unproved raw, local, appearance, or reviewed-destination binding
/// leaves Calendar on legacy Today.
enum CalendarTrustedDayPresentationResolver {
    struct ReviewedDestination {
        let persistedReview: ReviewedCalendarDestination

        init(_ persistedReview: ReviewedCalendarDestination) {
            self.persistedReview = persistedReview
        }
    }

    static func resolve(
        rawEventSnapshots: [CalendarEventSnapshot],
        legacyOccurrences: [ActivityOccurrence],
        appearanceSnapshots: [ActivityAppearanceSnapshot],
        reviewedDestinations: [ReviewedDestination]
    ) -> [CalendarTrustedDayRecordMapper.ResolvedPresentationOccurrence]? {
        guard unique(rawEventSnapshots.map(\.canonicalOccurrenceKey)),
              unique(legacyOccurrences.map(\.id.occurrenceKey)),
              Set(rawEventSnapshots.map(\.canonicalOccurrenceKey)) == Set(legacyOccurrences.map(\.id.occurrenceKey)),
              unique(appearanceSnapshots.map(\.stableKey)),
              unique(reviewedDestinations.map { $0.persistedReview.occurrenceKey }) else {
            return nil
        }

        let legacyByOccurrence = Dictionary(uniqueKeysWithValues: legacyOccurrences.map { ($0.id.occurrenceKey, $0) })
        let appearanceByKey = Dictionary(uniqueKeysWithValues: appearanceSnapshots.map { ($0.stableKey, $0) })
        let destinationByOccurrence = Dictionary(uniqueKeysWithValues: reviewedDestinations.map { ($0.persistedReview.occurrenceKey, $0.persistedReview) })

        var result: [CalendarTrustedDayRecordMapper.ResolvedPresentationOccurrence] = []
        for rawEvent in rawEventSnapshots {
            guard let legacy = legacyByOccurrence[rawEvent.canonicalOccurrenceKey] else { return nil }

            var expected = CalendarOccurrenceMapper.occurrence(from: rawEvent)
            expected.sourceAttentionRole = legacy.sourceAttentionRole
            let appearance = appearanceByKey[ActivityAppearanceIdentity(activity: expected).stableKey]
            if let appearance {
                guard appearance.calendarIdentifier == expected.id.calendarIdentifier,
                      appearance.sourceEventIdentifier == expected.id.sourceEventIdentifier else {
                    return nil
                }
                expected = ActivityAppearanceStore.apply(appearance, to: expected)
            }

            let destination: ReviewedCalendarDestinationBinding?
            if let reviewed = destinationByOccurrence[expected.id.occurrenceKey] {
                guard expected.exactDestination == nil,
                      let binding = ReviewedCalendarDestinationBinding(persistedReview: reviewed, for: expected) else {
                    return nil
                }
                destination = binding
                expected.exactDestination = binding.destination
            } else {
                destination = nil
            }

            guard legacy == expected else { return nil }
            result.append(.init(
                occurrence: expected,
                appearance: appearance,
                reviewedDestination: destination
            ))
        }
        return result
    }

    private static func unique<T: Hashable>(_ values: [T]) -> Bool {
        Set(values).count == values.count
    }
}
