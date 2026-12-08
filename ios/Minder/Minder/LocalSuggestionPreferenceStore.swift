import Foundation

nonisolated struct LocalSuggestionDismissal: Codable, Equatable, Hashable, Sendable {
    let kind: LocalSuggestionKind
    let target: LocalSuggestionTargetIdentity
    let evidenceDigest: String
    /// A dismissal never outlives the exact reviewed fact that created it.
    /// Nil is a legacy persisted record and is pruned on the next load.
    let expiresAt: Date?

    init(
        kind: LocalSuggestionKind,
        target: LocalSuggestionTargetIdentity,
        evidenceDigest: String,
        expiresAt: Date? = nil
    ) {
        self.kind = kind
        self.target = target
        self.evidenceDigest = evidenceDigest
        self.expiresAt = expiresAt
    }
}

/// The persisted local state contains type switches and opaque dismissal keys
/// only. It never contains intake bytes, address text, packing text, source
/// links, provider credentials, or an external target.
nonisolated struct LocalSuggestionPreferenceState: Codable, Equatable, Sendable {
    private(set) var enabledKinds: Set<LocalSuggestionKind>
    private(set) var dismissals: Set<LocalSuggestionDismissal>

    init(
        enabledKinds: Set<LocalSuggestionKind> = [],
        dismissals: Set<LocalSuggestionDismissal> = []
    ) {
        self.enabledKinds = enabledKinds
        self.dismissals = dismissals
    }

    func isEnabled(_ kind: LocalSuggestionKind) -> Bool {
        enabledKinds.contains(kind)
    }

    func isDismissed(_ suggestion: LocalSuggestion, at now: Date = .now) -> Bool {
        dismissals.contains { dismissal in
            dismissal.kind == suggestion.kind
                && dismissal.target == suggestion.target
                && dismissal.evidenceDigest == suggestion.evidenceDigest
                && (dismissal.expiresAt ?? .distantPast) > now
        }
    }

    func withoutDismissals() -> Self {
        .init(enabledKinds: enabledKinds)
    }

    func settingEnabled(_ enabled: Bool, for kind: LocalSuggestionKind) -> Self {
        var next = self
        if enabled {
            next.enabledKinds.insert(kind)
        } else {
            next.enabledKinds.remove(kind)
        }
        return next
    }

    func addingDismissal(for suggestion: LocalSuggestion) -> Self {
        var next = self
        next.dismissals.insert(.init(
            kind: suggestion.kind,
            target: suggestion.target,
            evidenceDigest: suggestion.evidenceDigest,
            expiresAt: suggestion.expiresAt
        ))
        return next
    }

    /// Restoring removes only this opaque dismissal key. It does not enable a
    /// suggestion type or recreate a suggestion whose reviewed evidence has
    /// changed or expired.
    func removingDismissal(_ dismissal: LocalSuggestionDismissal) -> Self {
        var next = self
        next.dismissals.remove(dismissal)
        return next
    }

    func pruningExpiredDismissals(at now: Date) -> Self {
        var next = self
        next.dismissals = Set(dismissals.filter { ($0.expiresAt ?? .distantPast) > now })
        return next
    }
}

protocol LocalSuggestionStateStoring: AnyObject {
    func load() throws -> LocalSuggestionPreferenceState
    func save(_ state: LocalSuggestionPreferenceState) throws
}

final class UserDefaultsLocalSuggestionStateStore: LocalSuggestionStateStoring {
    static let defaultsKey = "minder.local-suggestion-preferences.v1"

    private let defaults: UserDefaults
    private let encoder: JSONEncoder
    private let decoder: JSONDecoder

    init(defaults: UserDefaults = .standard, encoder: JSONEncoder = .init(), decoder: JSONDecoder = .init()) {
        self.defaults = defaults
        self.encoder = encoder
        self.decoder = decoder
    }

    func load() throws -> LocalSuggestionPreferenceState {
        guard let data = defaults.data(forKey: Self.defaultsKey) else {
            return .init()
        }
        return try decoder.decode(LocalSuggestionPreferenceState.self, from: data)
    }

    func save(_ state: LocalSuggestionPreferenceState) throws {
        defaults.set(try encoder.encode(state), forKey: Self.defaultsKey)
    }
}

/// The retired summary surface had a separate opt-in path. Its saved state
/// must not silently opt a person into the new notice shelf.
/// This one-time migration clears only the local notice preference/dismissal
/// state; Calendar and Trip records are untouched.
enum MinderNoticePreferenceMigration {
    private static let versionKey = "minder.notices.preference-migration-version"
    private static let currentVersion = 1

    static func resetLegacyStateIfNeeded(defaults: UserDefaults = .standard) throws {
        guard defaults.integer(forKey: versionKey) < currentVersion else { return }
        let controller = try LocalSuggestionPreferenceController(
            store: UserDefaultsLocalSuggestionStateStore(defaults: defaults)
        )
        try controller.reset()
        defaults.removeObject(forKey: "minder.day-ahead-brief-enabled")
        defaults.removeObject(forKey: "minder.dismissed-day-ahead-brief-signatures.v1")
        defaults.set(currentVersion, forKey: versionKey)
    }
}

/// Owns atomic state transitions. State changes only reach memory after their
/// store write succeeds, so a failed save leaves existing opt-ins and
/// dismissals untouched. A caller that cannot load this controller must keep
/// suggestions disabled rather than guessing from partial data.
final class LocalSuggestionPreferenceController {
    private let store: any LocalSuggestionStateStoring
    private let clock: any LocalSuggestionClock
    private(set) var state: LocalSuggestionPreferenceState

    init(
        store: any LocalSuggestionStateStoring = UserDefaultsLocalSuggestionStateStore(),
        clock: any LocalSuggestionClock = SystemLocalSuggestionClock()
    ) throws {
        self.store = store
        self.clock = clock
        let loaded = try store.load()
        let pruned = loaded.pruningExpiredDismissals(at: clock.now)
        if pruned != loaded {
            try store.save(pruned)
        }
        self.state = pruned
    }

    func setEnabled(_ enabled: Bool, for kind: LocalSuggestionKind) throws {
        let next = state.settingEnabled(enabled, for: kind)
        try save(next)
    }

    func dismiss(_ suggestion: LocalSuggestion) throws {
        try save(state.addingDismissal(for: suggestion))
    }

    func restore(_ dismissal: LocalSuggestionDismissal) throws {
        try save(state.removingDismissal(dismissal))
    }

    /// Settings recovery changes the kind switch and this exact opaque record
    /// together, so a restore never leaves a visible notice silently muted.
    func enableAndRestore(_ dismissal: LocalSuggestionDismissal) throws {
        try save(state
            .settingEnabled(true, for: dismissal.kind)
            .removingDismissal(dismissal))
    }

    /// Preferences and opaque dismissals reset together only after the new
    /// empty state is written successfully.
    func reset() throws {
        try save(.init())
    }

    private func save(_ next: LocalSuggestionPreferenceState) throws {
        try store.save(next)
        state = next
    }
}
