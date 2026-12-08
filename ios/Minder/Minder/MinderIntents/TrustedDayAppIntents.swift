import AppIntents
import Foundation

/// The only destinations exposed to Shortcuts.  A Shortcut cannot provide an
/// arbitrary source, record, provider action, or a mutable filter.
@available(iOS 17.0, *)
enum TrustedDayShortcutDestination: String, AppEnum, CaseIterable, Sendable {
    case today
    case selectedDayView
    case allSources

    static var typeDisplayRepresentation: TypeDisplayRepresentation {
        "Minder day destination"
    }

    static var caseDisplayRepresentations: [Self: DisplayRepresentation] {
        [
            .today: "Today",
            .selectedDayView: "Current Day View",
            .allSources: "All Sources"
        ]
    }
}

@available(iOS 17.0, *)
enum TrustedDayAppIntentCatalog {
    static let registeredDestinations: Set<TrustedDayShortcutDestination> = [.today, .selectedDayView, .allSources]
}

/// A small, app-owned snapshot captured from the current Day-view screen.
/// It deliberately holds no source records and no mutation capability. Its
/// initializer is private so other modules cannot mint authority.
private struct TrustedDayAppIntentAuthoritySnapshot: Equatable, Sendable {
    let flags: TrustedDayFeatureFlags
    let dayViews: [DayView]
    let selectedDayViewID: DayViewID
    /// The exact identity shown when the person last selected the view.  It is
    /// compared with current app-owned views at invocation time.
    let selectedTarget: TrustedDayNamedDayViewTarget?
    let capturedAt: Date
    let expiresAt: Date

    fileprivate init(
        flags: TrustedDayFeatureFlags,
        dayViews: [DayView],
        selectedDayViewID: DayViewID,
        selectedTarget: TrustedDayNamedDayViewTarget? = nil,
        capturedAt: Date,
        expiresAt: Date
    ) {
        self.flags = flags
        self.dayViews = dayViews
        self.selectedDayViewID = selectedDayViewID
        self.selectedTarget = selectedTarget ?? dayViews.first(where: { $0.id == selectedDayViewID }).map {
            .init(id: $0.id, name: $0.name, membership: $0.membership, createdAt: $0.createdAt, updatedAt: $0.updatedAt, contractVersion: $0.contractVersion)
        }
        self.capturedAt = capturedAt
        self.expiresAt = expiresAt
    }

    func hasSameCurrentAuthority(as other: Self) -> Bool {
        flags == other.flags
            && dayViews == other.dayViews
            && selectedDayViewID == other.selectedDayViewID
            && selectedTarget == other.selectedTarget
    }
}

enum TrustedDayAppIntentManualFallback: Equatable, Sendable {
    case featureOff
    case staleAuthority
    case missingSelectedDayView
    case changedOrCollidingDayView
    case unavailableNavigation

    nonisolated var message: String {
        switch self {
        case .featureOff:
            "Day-view shortcuts are off. Open Minder and choose a Day View manually."
        case .staleAuthority:
            "This Day View changed. Open Minder and review the current view before continuing."
        case .missingSelectedDayView:
            "The selected Day View is no longer available. Open Minder and choose a view manually."
        case .changedOrCollidingDayView:
            "Minder could not verify that exact Day View. Open Minder and choose it manually."
        case .unavailableNavigation:
            "Open Minder to review this Day View. No calendar, task, or provider data was changed."
        }
    }
}

enum TrustedDayAppIntentResolution: Equatable, Sendable {
    case open(TrustedDayAppIntentRoute)
    case manualFallback(TrustedDayAppIntentManualFallback)
}

/// The route a central in-app navigator may consume.  The intent layer cannot
/// turn this into a source write or a provider action.
struct TrustedDayAppIntentRoute: Equatable, Sendable {
    let request: TrustedDayIntentRequest
    let visibleReason: String
    let returnRoute: TrustedDayIntentRequest
}

private enum TrustedDayAppIntentAuthorityResolver {
    static func resolve(
        destination: TrustedDayShortcutDestination,
        snapshot: TrustedDayAppIntentAuthoritySnapshot,
        now: Date
    ) -> TrustedDayAppIntentResolution {
        guard snapshot.flags.systemSurfacesEnabled, snapshot.flags.dayViewsEnabled else {
            return .manualFallback(.featureOff)
        }
        guard snapshot.capturedAt <= now, snapshot.expiresAt > now else {
            return .manualFallback(.staleAuthority)
        }

        let validator = TrustedDayIntentAuthorityResolver(
            flags: snapshot.flags,
            dayViews: snapshot.dayViews,
            reviewProposals: [],
            currentLeavePlans: [],
            now: now
        )

        do {
            let request: TrustedDayIntentRequest
            let reason: String
            switch destination {
            case .today:
                request = try validator.openToday()
                reason = "Opened Today from your Shortcut."
            case .allSources:
                request = try validator.returnToAllSources()
                reason = "Opened All Sources from your Shortcut. You can return to this view at any time."
            case .selectedDayView:
                guard let target = snapshot.selectedTarget,
                      target.id == snapshot.selectedDayViewID,
                      let selected = snapshot.dayViews.first(where: { $0.id == snapshot.selectedDayViewID }) else {
                    return .manualFallback(.missingSelectedDayView)
                }
                if selected.kind == .builtInAllSources {
                    // The current view is All sources; route it the same way so
                    // the reason names the view the person is returned to.
                    request = try validator.returnToAllSources()
                    reason = "Opened All Sources from your Shortcut. You can return to this view at any time."
                } else {
                    request = try validator.openNamedDayView(target)
                    reason = "Opened \(target.name) from your Shortcut. Return to All Sources whenever you want."
                }
            }
            return .open(.init(request: request, visibleReason: reason, returnRoute: .returnToAllSources))
        } catch TrustedDayIntentRejection.featureDisabled {
            return .manualFallback(.featureOff)
        } catch TrustedDayIntentRejection.missingDayView {
            return .manualFallback(.missingSelectedDayView)
        } catch {
            return .manualFallback(.changedOrCollidingDayView)
        }
    }
}

/// Reads the canonical local Day-view preference record. Saved views and the
/// active view are the only persisted route authority; configured-source
/// labels, source payloads, and temporary filters are intentionally absent.
private enum TrustedDayAppIntentProductionAuthority {
    private static var flags: TrustedDayFeatureFlags {
#if DEBUG
        debugFlags ?? .calendarTrustMount
#else
        .calendarTrustMount
#endif
    }

    static func currentSnapshot(now: Date) -> TrustedDayAppIntentAuthoritySnapshot? {
        let flags = Self.flags
        guard flags.dayViewsEnabled, flags.systemSurfacesEnabled else { return nil }

        // No saved Day view yet is the ordinary state, not missing authority:
        // the day is All sources, the default and broadest view (FP-17). A
        // record that is present but unreadable or unsupported still fails closed.
        let state: DayViewPreferenceState
        if let data = UserDefaults.standard.data(forKey: UserDefaultsDayViewPreferenceStore.defaultsKey) {
            guard let decoded = try? JSONDecoder().decode(DayViewPreferenceState.self, from: data),
                  decoded.isSupported() else {
                return nil
            }
            state = decoded
        } else {
            state = DayViewPreferenceState()
        }
        let store = DayViewStore.restoringPreferences(
            configuredSources: [],
            savedDayViews: state.savedDayViews,
            activeSavedViewID: state.activeSavedViewID
        )
        guard let selected = store.activeDayView else { return nil }
        return .init(
            flags: flags,
            dayViews: store.dayViews,
            selectedDayViewID: selected.id,
            capturedAt: now,
            expiresAt: now.addingTimeInterval(TrustedDayAppIntentRuntime.authorityLifetime)
        )
    }

#if DEBUG
    private static var debugFlags: TrustedDayFeatureFlags?

    static func debugSetFlags(_ value: TrustedDayFeatureFlags?) {
        debugFlags = value
    }
#endif
}

#if DEBUG
/// Test-only controls are absent from release builds. They cannot mint a
/// snapshot, choose a Day view, or inject a route.
enum TrustedDayAppIntentDebugControls {
    static func setProductionFlags(_ value: TrustedDayFeatureFlags?) {
        TrustedDayAppIntentProductionAuthority.debugSetFlags(value)
    }
}
#endif

/// Runtime-owned authority. Only the central Day-view owner can refresh from
/// its real store. An App Intent receives a bounded destination and resolves
/// it against that snapshot rather than trusting caller-provided identity or
/// membership.
@MainActor
final class TrustedDayAppIntentRuntime {
    static let shared = TrustedDayAppIntentRuntime()
    static let authorityLifetime: TimeInterval = 60

    private var snapshot: TrustedDayAppIntentAuthoritySnapshot?
    private var pendingRoute: TrustedDayAppIntentRoute?

    /// The only production issuance trigger. It reads production flags and
    /// persisted Day-view authority itself; callers cannot supply flags,
    /// views, selected IDs, targets, or time.
    func refreshAuthority() {
        let now = Date.now
        guard let next = TrustedDayAppIntentProductionAuthority.currentSnapshot(now: now) else {
            clearAuthority()
            return
        }
        if let snapshot, !snapshot.hasSameCurrentAuthority(as: next) {
            pendingRoute = nil
        }
        snapshot = next
    }

    func clearAuthority() {
        snapshot = nil
        pendingRoute = nil
    }

    func resolve(destination: TrustedDayShortcutDestination) -> TrustedDayAppIntentResolution {
        refreshAuthority()
        guard let snapshot else { return .manualFallback(.unavailableNavigation) }
        let resolution = TrustedDayAppIntentAuthorityResolver.resolve(destination: destination, snapshot: snapshot, now: .now)
        if case let .open(route) = resolution {
            pendingRoute = route
        } else {
            pendingRoute = nil
        }
        return resolution
    }

    /// This is intentionally app-internal. The central navigator consumes the
    /// exact route once and visibly presents its reason; it cannot infer a
    /// route from a title or use it as write authority.
    func takePendingRoute() -> TrustedDayAppIntentRoute? {
        refreshAuthority()
        let now = Date.now
        guard let snapshot, snapshot.capturedAt <= now, snapshot.expiresAt > now else {
            pendingRoute = nil
            return nil
        }
        defer { pendingRoute = nil }
        return pendingRoute
    }
}

@available(iOS 17.0, *)
struct OpenTrustedDayShortcutIntent: AppIntent {
    static var title: LocalizedStringResource = "Open Minder Day"
    static var description = IntentDescription("Open Today, the current reviewed Day View, or All Sources in Minder. This never changes a calendar, task list, or provider.")
    static var openAppWhenRun = true

    @Parameter(title: "Open", default: .today)
    var destination: TrustedDayShortcutDestination

    init() {
        destination = .today
    }

    init(destination: TrustedDayShortcutDestination) {
        self.destination = destination
    }

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let runtime = await TrustedDayAppIntentRuntime.shared
        await runtime.refreshAuthority()
        let resolution = await runtime.resolve(destination: destination)
        switch resolution {
        case let .open(route):
            return .result(dialog: IntentDialog(stringLiteral: route.visibleReason))
        case let .manualFallback(fallback):
            return .result(dialog: IntentDialog(stringLiteral: fallback.message))
        }
    }
}

@available(iOS 17.0, *)
struct MinderTrustedDayAppShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: OpenTrustedDayShortcutIntent(destination: .today),
            phrases: ["Open \(.applicationName) today", "Show my day in \(.applicationName)"],
            shortTitle: "Open Today",
            systemImageName: "calendar"
        )
        AppShortcut(
            intent: OpenTrustedDayShortcutIntent(destination: .selectedDayView),
            phrases: ["Open my current day view in \(.applicationName)"],
            shortTitle: "Open Current Day View",
            systemImageName: "rectangle.stack"
        )
        AppShortcut(
            intent: OpenTrustedDayShortcutIntent(destination: .allSources),
            phrases: ["Show all sources in \(.applicationName)"],
            shortTitle: "Open All Sources",
            systemImageName: "square.stack.3d.up"
        )
    }
}
