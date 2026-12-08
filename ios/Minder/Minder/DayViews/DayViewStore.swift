import Foundation

/// Local presentation state for the source-only Day-view control.
///
/// This is deliberately an in-memory reducer. Persistence, source adapters, and
/// navigation belong to their own lanes; this lane only makes the contract's
/// scope and trust facts understandable on screen.
struct DayViewStore: Equatable {
    /// This ID is presentation-local and stable only so the runtime-generated
    /// All sources choice remains identifiable while the app is running. It is
    /// never written as a user preference.
    static let allSourcesViewID = DayViewID(rawValue: UUID(uuidString: "00000000-0000-0000-0000-000000000001")!)

    let configuredSources: [ConfiguredSourceScope]
    let dayViews: [DayView]
    private(set) var activeDayViewID: DayViewID
    private(set) var temporaryFilters = TrustedDayTemporaryFilters()

    init(
        configuredSources: [ConfiguredSourceScope],
        dayViews: [DayView],
        activeDayViewID: DayViewID? = nil
    ) {
        self.configuredSources = configuredSources
        self.dayViews = dayViews.sorted { $0.sortOrder < $1.sortOrder }
        self.activeDayViewID = activeDayViewID ?? self.dayViews.first(where: { $0.kind == .builtInAllSources })?.id ?? self.dayViews.first?.id ?? DayViewID(rawValue: UUID())
    }

    /// Rebuilds the built-in choice from the currently configured sources.
    /// Saved views carry only their exact opaque source IDs, so an unavailable
    /// member remains visible as a partial view instead of broadening scope.
    static func restoringPreferences(
        configuredSources: [ConfiguredSourceScope],
        savedDayViews: [DayView],
        activeSavedViewID: DayViewID?
    ) -> Self {
        let allSources = DayView(
            id: allSourcesViewID,
            name: "All sources",
            kind: .builtInAllSources,
            membership: .allConfigured,
            sortOrder: 0,
            createdAt: .distantPast,
            updatedAt: .distantPast
        )
        // A malformed local record must never be able to collide with the
        // runtime-only All sources identity and silently broaden scope.
        let saved = savedDayViews.filter { view in
            view.kind == .saved
                && view.id != allSourcesViewID
                && (try? TrustedDayContractValidator.validate(view)) != nil
        }
        let activeID = activeSavedViewID.flatMap { candidate in
            saved.contains(where: { $0.id == candidate }) ? candidate : nil
        }
        return .init(
            configuredSources: configuredSources,
            dayViews: [allSources] + saved,
            activeDayViewID: activeID ?? allSources.id
        )
    }

    var activeDayView: DayView? {
        dayViews.first { $0.id == activeDayViewID }
    }

    var includedSourceIDs: Set<ConfiguredSourceScopeID> {
        guard let activeDayView else { return [] }
        switch activeDayView.membership {
        case .allConfigured:
            return Set(configuredSources.map(\.id))
        case let .exact(ids):
            return Set(ids)
        }
    }

    var excludedSourceCount: Int {
        configuredSources.filter { !includedSourceIDs.contains($0.id) }.count
    }

    mutating func send(_ action: DayViewAction) {
        switch action {
        case let .selectDayView(id):
            guard dayViews.contains(where: { $0.id == id }) else { return }
            activeDayViewID = id
        case .returnToAllSources:
            guard let allSources = dayViews.first(where: { $0.kind == .builtInAllSources }) else { return }
            activeDayViewID = allSources.id
        case let .setPerson(person):
            temporaryFilters.person = person
        case let .setCategory(category):
            temporaryFilters.category = category
        case let .setRecordKind(recordKind):
            temporaryFilters.recordKind = recordKind
        case .clearTemporaryFilters:
            temporaryFilters = TrustedDayTemporaryFilters()
        }
    }
}

enum DayViewAction: Equatable {
    case selectDayView(DayViewID)
    case returnToAllSources
    case setPerson(String?)
    case setCategory(String?)
    case setRecordKind(SourceRecordKind?)
    case clearTemporaryFilters
}

struct TrustedDayTemporaryFilters: Equatable {
    var person: String?
    var category: String?
    var recordKind: SourceRecordKind?

    var isActive: Bool {
        person != nil || category != nil || recordKind != nil
    }
}
