import Foundation

/// Versioned local presentation preferences for source-only Day views.
///
/// The record intentionally retains only saved `DayView` values and the saved
/// view that was active. It never retains the runtime All sources choice,
/// configured-source labels or health, temporary filters, relationships, or
/// source payloads.
struct DayViewPreferenceState: Codable, Equatable {
    static let currentVersion = 1

    let version: Int
    let savedDayViews: [DayView]
    let activeSavedViewID: DayViewID?

    init(
        version: Int = Self.currentVersion,
        savedDayViews: [DayView] = [],
        activeSavedViewID: DayViewID? = nil
    ) {
        self.version = version
        self.savedDayViews = savedDayViews
        self.activeSavedViewID = activeSavedViewID
    }

    func isSupported() -> Bool {
        guard version == Self.currentVersion,
              savedDayViews.allSatisfy({ $0.kind == .saved && $0.contractVersion == .current }),
              !savedDayViews.contains(where: { $0.id == DayViewStore.allSourcesViewID }),
              Set(savedDayViews.map(\.id)).count == savedDayViews.count,
              activeSavedViewID.map({ id in savedDayViews.contains(where: { $0.id == id }) }) ?? true
        else {
            return false
        }
        return savedDayViews.allSatisfy { view in
            (try? TrustedDayContractValidator.validate(view)) != nil
        }
    }
}

protocol DayViewPreferenceStoring: AnyObject {
    func load() throws -> DayViewPreferenceState
    func save(_ state: DayViewPreferenceState) throws
}

final class UserDefaultsDayViewPreferenceStore: DayViewPreferenceStoring {
    static let defaultsKey = "minder.day-view-preferences.v1"

    private let defaults: UserDefaults
    private let encoder: JSONEncoder
    private let decoder: JSONDecoder

    init(defaults: UserDefaults = .standard, encoder: JSONEncoder = .init(), decoder: JSONDecoder = .init()) {
        self.defaults = defaults
        self.encoder = encoder
        self.decoder = decoder
    }

    func load() throws -> DayViewPreferenceState {
        guard let data = defaults.data(forKey: Self.defaultsKey) else { return .init() }
        return try decoder.decode(DayViewPreferenceState.self, from: data)
    }

    func save(_ state: DayViewPreferenceState) throws {
        defaults.set(try encoder.encode(state), forKey: Self.defaultsKey)
    }
}

enum DayViewPreferenceError: Error, Equatable {
    case unsupportedState
}

/// Owns the write-first local preference transition. An unreadable or future
/// record does not change Calendar selection and restores the runtime view to
/// All sources until a person saves a new supported preference.
final class DayViewPreferenceController {
    private let store: any DayViewPreferenceStoring
    private(set) var state: DayViewPreferenceState

    init(store: any DayViewPreferenceStoring = UserDefaultsDayViewPreferenceStore()) {
        self.store = store
        guard let loaded = try? store.load(), loaded.isSupported() else {
            state = .init()
            return
        }
        state = loaded
    }

    func makeDayViewStore(configuredSources: [ConfiguredSourceScope]) -> DayViewStore {
        DayViewStore.restoringPreferences(
            configuredSources: configuredSources,
            savedDayViews: state.savedDayViews,
            activeSavedViewID: state.activeSavedViewID
        )
    }

    func save(savedDayViews: [DayView], activeSavedViewID: DayViewID?) throws {
        let next = DayViewPreferenceState(savedDayViews: savedDayViews, activeSavedViewID: activeSavedViewID)
        guard next.isSupported() else { throw DayViewPreferenceError.unsupportedState }
        try persist(next)
    }

    /// Reset changes only the local Day-view record. Calendar selection and
    /// every other preference key remain outside this store's authority.
    func reset() throws {
        try persist(.init())
    }

    private func persist(_ next: DayViewPreferenceState) throws {
        try store.save(next)
        state = next
    }
}
