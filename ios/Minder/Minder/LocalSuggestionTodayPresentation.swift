import Foundation

/// The UI-facing projection of a deterministic local suggestion. It resolves
/// its opaque engine target back to an exact reviewed Trip segment only while
/// that segment is still present locally.
struct LocalSuggestionTodayPresentation: Identifiable, Equatable {
    let suggestion: LocalSuggestion
    let targetTitle: String

    var id: String { suggestion.id }
    var reasonText: String { suggestion.reason.visibleText }
    var effectText: String { "Shows here only. Minder will not notify you or change Calendar." }
    var expiryText: String {
        "Available until \(suggestion.expiresAt.formatted(date: .abbreviated, time: .shortened))."
    }
}

/// A privacy-minimized history row. A dismissal contains only an opaque target
/// token and evidence digest. Current reviewed facts may enrich its label; an
/// old record remains restoreable without retaining past address or packing
/// text.
struct LocalSuggestionDismissedPresentation: Identifiable, Equatable {
    let dismissal: LocalSuggestionDismissal
    let targetTitle: String?

    var id: String {
        "\(dismissal.kind.rawValue):\(dismissal.target.token.uuidString):\(dismissal.evidenceDigest):\(dismissal.expiresAt?.timeIntervalSinceReferenceDate ?? -1)"
    }

    var title: String {
        targetTitle ?? "Earlier Minder notice"
    }

    var detail: String {
        switch dismissal.kind {
        case .lodgingAddress:
            "Hidden address notice"
        case .departurePacking:
            "Hidden packing notice"
        }
    }
}

/// Adapts persisted, human-reviewed Trip facts into the existing deterministic
/// engine. It deliberately has no fallback parser: the current Trip schema can
/// prove a lodging address gap, but it has no reviewed local packing ownership
/// relationship for departure suggestions yet. That type stays opt-in and
/// renders nothing until such an owned fact exists.
struct LocalSuggestionTodayAdapter {
    let engine: LocalSuggestionEngine
    let calendar: Calendar

    init(
        engine: LocalSuggestionEngine = .init(),
        calendar: Calendar = .current
    ) {
        self.engine = engine
        self.calendar = calendar
    }

    func active(
        segments: [TripSegment],
        preferences: LocalSuggestionPreferenceState
    ) -> [LocalSuggestionTodayPresentation] {
        presentations(
            engine.suggestions(from: evidence(from: segments), preferences: preferences),
            segments: segments
        )
    }

    func dismissed(
        segments: [TripSegment],
        preferences: LocalSuggestionPreferenceState
    ) -> [LocalSuggestionDismissedPresentation] {
        let candidates = engine.suggestions(
            from: evidence(from: segments),
            preferences: preferences.withoutDismissals()
        )
        let titles = Dictionary(uniqueKeysWithValues: candidates.compactMap { suggestion in
            segment(for: suggestion.target, in: segments).map { (dismissal(for: suggestion), $0.title) }
        })

        return preferences.dismissals
            .filter { ($0.expiresAt ?? .distantPast) > engine.clock.now }
            .map { dismissal in
                .init(dismissal: dismissal, targetTitle: titles[dismissal])
            }
            .sorted { lhs, rhs in lhs.id < rhs.id }
    }

    func todayItem(
        for suggestion: LocalSuggestion,
        in segments: [TripSegment]
    ) -> TodayCardItem? {
        guard let segment = segment(for: suggestion.target, in: segments) else { return nil }
        let projectionKind: TripTodayProjectionKind = segment.kind == .flight ? .flightDeparture : .lodgingCheckIn
        return .trip(.init(
            segment: segment,
            projectionKind: projectionKind,
            sourceDayKey: sourceDayKey(for: segment.startInstant, timeZoneIdentifier: segment.startTimeZoneIdentifier),
            projectionInstant: segment.startInstant,
            projectionEnd: segment.kind == .flight ? segment.endInstant : nil,
            presentationTimeZone: calendar.timeZone,
            locale: calendar.locale ?? .current
        ))
    }

    private func sourceDayKey(for instant: Date, timeZoneIdentifier: String) -> String {
        var sourceCalendar = Calendar(identifier: calendar.identifier)
        sourceCalendar.locale = calendar.locale
        sourceCalendar.timeZone = TimeZone(identifier: timeZoneIdentifier) ?? calendar.timeZone
        let components = sourceCalendar.dateComponents([.year, .month, .day], from: instant)
        return String(
            format: "%04d-%02d-%02d",
            components.year ?? 0,
            components.month ?? 0,
            components.day ?? 0
        )
    }

    private func presentations(
        _ suggestions: [LocalSuggestion],
        segments: [TripSegment]
    ) -> [LocalSuggestionTodayPresentation] {
        let uniqueSuggestions = suggestions.reduce(into: [String: LocalSuggestion]()) { result, suggestion in
            result[suggestion.id] = suggestion
        }.values
        return uniqueSuggestions.compactMap { suggestion in
            guard let segment = segment(for: suggestion.target, in: segments) else { return nil }
            return .init(suggestion: suggestion, targetTitle: segment.title)
        }
        .sorted { lhs, rhs in
            if lhs.suggestion.expiresAt != rhs.suggestion.expiresAt {
                return lhs.suggestion.expiresAt < rhs.suggestion.expiresAt
            }
            return lhs.id < rhs.id
        }
    }

    private func evidence(from segments: [TripSegment]) -> [LocalSuggestionEvidence] {
        segments.compactMap { segment in
            guard segment.scheduleResolution == .reviewed,
                  segment.attention == .priority,
                  segment.kind == .lodging else {
                return nil
            }
            return .lodging(.init(
                target: .init(token: segment.id),
                attention: segment.attention,
                reviewState: .reviewed,
                stayStart: .exact(segment.startInstant),
                reviewedAddress: segment.lodgingAddress
            ))
        }
    }

    private func segment(
        for target: LocalSuggestionTargetIdentity,
        in segments: [TripSegment]
    ) -> TripSegment? {
        segments.first { $0.id == target.token }
    }

    private func dismissal(for suggestion: LocalSuggestion) -> LocalSuggestionDismissal {
        .init(
            kind: suggestion.kind,
            target: suggestion.target,
            evidenceDigest: suggestion.evidenceDigest,
            expiresAt: suggestion.expiresAt
        )
    }
}
