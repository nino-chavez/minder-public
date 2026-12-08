import EventKit
import Foundation
import Observation

enum CalendarAccessState: Equatable {
    case notDetermined
    case fullAccess
    case denied
    case restricted
    case writeOnly
    case unavailable(String)
}

extension CalendarAccessState {
    /// Maps the existing EventKit read boundary into the feature-off Trusted Day contract.
    /// This is descriptive only: it neither asks for access nor changes EventKit state.
    var trustedDayPermissionState: SourcePermissionState {
        switch self {
        case .notDetermined:
            .notRequested
        case .fullAccess:
            .authorized
        case .denied, .writeOnly:
            .denied
        case .restricted:
            .restricted
        case .unavailable:
            .unavailable
        }
    }
}

struct CalendarChoice: Identifiable, Hashable {
    let id: String
    let title: String
    let sourceID: String
    let sourceTitle: String

    init(id: String, title: String, sourceID: String? = nil, sourceTitle: String) {
        self.id = id
        self.title = title
        self.sourceID = sourceID ?? "source-title:\(sourceTitle)"
        self.sourceTitle = sourceTitle
    }
}

extension CalendarChoice {
    /// The calendar identifier, rather than its display title, is the configured scope.
    /// A rename therefore cannot quietly change which source a saved view refers to.
    var trustedDayConfiguredScope: ConfiguredSourceScope {
        let stableIdentity = "eventkit-calendar:\(id)"
        return ConfiguredSourceScope(
            id: ConfiguredSourceScopeID(rawValue: stableIdentity),
            adapterKind: .calendar,
            exactSourceIdentity: OpaqueSourceIdentity(rawValue: stableIdentity),
            displayName: title
        )
    }
}

struct CalendarSourceGroup: Identifiable, Hashable {
    let id: String
    let title: String
    let calendars: [CalendarChoice]
}

struct CalendarRefresh {
    let fetchedAt: Date
    let eventStoreIdentifier: String
    let queriedInterval: DateInterval
    /// The exact selected Calendar identifiers this refresh attempted to cover.
    /// EventKit queries only currently available members of this selection; the
    /// full selection remains the receipt so unavailable scopes cannot vanish.
    /// This is not current selection state: a Trusted Day projection must reject
    /// it if its configured scopes no longer match this set.
    let selectedCalendarIDs: Set<String>
    /// Exact read-boundary values from EventKit. Trusted Day derives its
    /// evidence-bound records from these values rather than reverse-engineering
    /// imported occurrences after presentation state has been applied.
    let rawEventSnapshots: [CalendarEventSnapshot]
    let occurrences: [ActivityOccurrence]
    let unavailableCalendarIDs: Set<String>

    init(
        fetchedAt: Date,
        eventStoreIdentifier: String,
        queriedInterval: DateInterval,
        selectedCalendarIDs: Set<String>,
        rawEventSnapshots: [CalendarEventSnapshot] = [],
        occurrences: [ActivityOccurrence],
        unavailableCalendarIDs: Set<String>
    ) {
        self.fetchedAt = fetchedAt
        self.eventStoreIdentifier = eventStoreIdentifier
        self.queriedInterval = queriedInterval
        self.selectedCalendarIDs = selectedCalendarIDs
        self.rawEventSnapshots = rawEventSnapshots
        self.occurrences = occurrences
        self.unavailableCalendarIDs = unavailableCalendarIDs
    }
}

@MainActor
protocol CalendarReading {
    func accessState() -> CalendarAccessState
    func requestEventReadAccess() async throws -> CalendarAccessState
    func availableCalendars() throws -> [CalendarChoice]
    func refresh(selectedCalendarIDs: Set<String>, interval: DateInterval) throws -> CalendarRefresh
}

/// A reader-owned signal that its EventKit database changed. It contains no
/// Calendar payload, so consumers must invalidate before choosing to re-read.
@MainActor
protocol CalendarStoreChangeObserving: CalendarReading {
    func setStoreChangeHandler(_ handler: (@MainActor () -> Void)?)
}

struct CalendarEventSnapshot: Hashable {
    let calendarIdentifier: String
    let calendarTitle: String
    let calendarItemIdentifier: String
    let title: String
    let start: Date
    let end: Date
    let originalOccurrenceStart: Date?
    let location: String?
    var locationLatitude: Double? = nil
    var locationLongitude: Double? = nil
    let isAllDay: Bool
    let isCanceled: Bool
    var sourceURL: URL? = nil
    var conferenceURL: URL? = nil
}

extension CalendarEventSnapshot {
    /// The single imported-calendar occurrence identity used by overlays,
    /// travel, alerts, widgets, deep links, and Trusted Day evidence.
    var canonicalOccurrenceKey: String {
        let occurrenceStart = originalOccurrenceStart ?? start
        return ActivityIdentity(
            calendarIdentifier: calendarIdentifier,
            sourceEventIdentifier: calendarItemIdentifier,
            occurrenceStart: occurrenceStart
        ).occurrenceKey
    }
}

enum CalendarOccurrenceMapper {
    static func occurrence(from event: CalendarEventSnapshot) -> ActivityOccurrence {
        let occurrenceStart = event.originalOccurrenceStart ?? event.start
        return ActivityOccurrence(
            id: ActivityIdentity(
                calendarIdentifier: event.calendarIdentifier,
                sourceEventIdentifier: event.calendarItemIdentifier,
                occurrenceStart: occurrenceStart
            ),
            childName: "Unassigned",
            emoji: "📅",
            color: .lavender,
            title: event.title.isEmpty ? "Untitled event" : event.title,
            start: event.start,
            end: event.end,
            locationName: event.location,
            locationAddress: nil,
            packingItems: [],
            notes: [],
            sourceCalendarTitle: event.calendarTitle,
            isAllDay: event.isAllDay,
            sourceStatus: event.isCanceled ? .canceled : .active,
            exactDestination: exactDestination(from: event),
            sourceURL: event.sourceURL,
            conferenceURL: event.conferenceURL
        )
    }

    private static func exactDestination(from event: CalendarEventSnapshot) -> ExactDestination? {
        guard
            let latitude = event.locationLatitude,
            let longitude = event.locationLongitude,
            (-90...90).contains(latitude),
            (-180...180).contains(longitude),
            latitude != 0 || longitude != 0
        else { return nil }

        let label = event.location?.trimmingCharacters(in: .whitespacesAndNewlines)
        return ExactDestination(
            name: label?.isEmpty == false ? label! : "Calendar destination",
            displayAddress: label?.isEmpty == false ? label : nil,
            latitude: latitude,
            longitude: longitude
        )
    }
}

@MainActor
final class EventKitCalendarReader: CalendarReading {
    private let eventStore: EKEventStore
    private var storeChangeObserver: NSObjectProtocol?
    private var storeChangeHandler: (@MainActor () -> Void)?

    init(eventStore: EKEventStore = EKEventStore()) {
        self.eventStore = eventStore
        storeChangeObserver = NotificationCenter.default.addObserver(
            forName: .EKEventStoreChanged,
            object: eventStore,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.storeChangeHandler?()
            }
        }
    }

    deinit {
        if let storeChangeObserver {
            NotificationCenter.default.removeObserver(storeChangeObserver)
        }
    }

    func setStoreChangeHandler(_ handler: (@MainActor () -> Void)?) {
        storeChangeHandler = handler
    }

    func accessState() -> CalendarAccessState {
        switch EKEventStore.authorizationStatus(for: .event) {
        case .notDetermined: .notDetermined
        case .fullAccess, .authorized: .fullAccess
        case .denied: .denied
        case .restricted: .restricted
        case .writeOnly: .writeOnly
        @unknown default: .unavailable("Calendar access has an unknown state.")
        }
    }

    func requestEventReadAccess() async throws -> CalendarAccessState {
        let granted = try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Bool, any Error>) in
            eventStore.requestFullAccessToEvents { granted, error in
                if let error {
                    continuation.resume(throwing: error)
                } else {
                    continuation.resume(returning: granted)
                }
            }
        }
        return granted ? .fullAccess : accessState()
    }

    func availableCalendars() throws -> [CalendarChoice] {
        guard accessState() == .fullAccess else { return [] }
        return eventStore.calendars(for: .event)
            .map {
                CalendarChoice(
                    id: $0.calendarIdentifier,
                    title: $0.title,
                    sourceID: $0.source.sourceIdentifier,
                    sourceTitle: $0.source.title
                )
            }
            .sorted {
                $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending
            }
    }

    func refresh(selectedCalendarIDs: Set<String>, interval: DateInterval) throws -> CalendarRefresh {
        guard accessState() == .fullAccess else {
            return CalendarRefresh(
                fetchedAt: .now,
                eventStoreIdentifier: eventStore.eventStoreIdentifier,
                queriedInterval: interval,
                selectedCalendarIDs: selectedCalendarIDs,
                occurrences: [],
                unavailableCalendarIDs: selectedCalendarIDs
            )
        }

        let available = eventStore.calendars(for: .event)
        let availableIDs = Set(available.map(\.calendarIdentifier))
        let selectedCalendars = available.filter { selectedCalendarIDs.contains($0.calendarIdentifier) }
        let unavailable = selectedCalendarIDs.subtracting(availableIDs)

        guard !selectedCalendars.isEmpty else {
            return CalendarRefresh(
                fetchedAt: .now,
                eventStoreIdentifier: eventStore.eventStoreIdentifier,
                queriedInterval: interval,
                selectedCalendarIDs: selectedCalendarIDs,
                occurrences: [],
                unavailableCalendarIDs: unavailable
            )
        }

        let predicate = eventStore.predicateForEvents(
            withStart: interval.start,
            end: interval.end,
            calendars: selectedCalendars
        )
        let rawEventSnapshots = eventStore.events(matching: predicate)
            .map { event in
                CalendarEventSnapshot(
                    calendarIdentifier: event.calendar.calendarIdentifier,
                    calendarTitle: event.calendar.title,
                    calendarItemIdentifier: event.calendarItemIdentifier,
                    title: event.title ?? "",
                    start: event.startDate,
                    end: event.endDate,
                    originalOccurrenceStart: event.occurrenceDate,
                    location: event.structuredLocation?.title ?? event.location,
                    locationLatitude: event.structuredLocation?.geoLocation?.coordinate.latitude,
                    locationLongitude: event.structuredLocation?.geoLocation?.coordinate.longitude,
                    isAllDay: event.isAllDay,
                    isCanceled: event.status == .canceled,
                    sourceURL: event.url,
                    conferenceURL: CalendarLocationHandoffResolver.conferenceURL(inNotes: event.notes)
                )
            }
            .sorted { $0.start < $1.start }
        let occurrences = rawEventSnapshots
            .map(CalendarOccurrenceMapper.occurrence)
            .sorted { $0.start < $1.start }

        return CalendarRefresh(
            fetchedAt: .now,
            eventStoreIdentifier: eventStore.eventStoreIdentifier,
            queriedInterval: interval,
            selectedCalendarIDs: selectedCalendarIDs,
            rawEventSnapshots: rawEventSnapshots,
            occurrences: occurrences,
            unavailableCalendarIDs: unavailable
        )
    }
}

extension EventKitCalendarReader: CalendarStoreChangeObserving {}

@MainActor
@Observable
final class CalendarSetupModel {
    static let selectionKey = "minder.selected-calendar-identifiers"
    static let attentionRolesKey = "minder.calendar-attention-roles"
    private let reader: any CalendarReading
    private let storeChangeObserver: (any CalendarStoreChangeObserving)?
    private let defaults: UserDefaults
    /// One Calendar sync can emit several `EKEventStoreChanged` notifications in a
    /// row. Changes inside this window collapse into one replacement read.
    private let storeChangeCoalescingInterval: Duration
    /// The replacement read scheduled by the most recent store change. Tests await
    /// it; production never needs to. Written only on the main actor; `deinit`
    /// reads it once to cancel, which is why it is not actor-isolated.
    @ObservationIgnored nonisolated(unsafe) private(set) var pendingStoreChangeRefresh: Task<Void, Never>?
    /// Incremented per store change. A scheduled read that wakes up to find a newer
    /// generation was superseded and must not read or touch the pending slot;
    /// `cancel()` alone cannot guarantee that once the sleep has already returned.
    private var storeChangeGeneration = 0

    var accessState: CalendarAccessState
    var availableCalendars: [CalendarChoice] = []
    var selectedCalendarIDs: Set<String>
    var calendarAttentionRoles: [String: CalendarAttentionRole]
    var connectedActivities: [ActivityOccurrence] = []
    /// In-memory read receipt for the next immutable Trusted Day snapshot.
    /// This is never persisted and never used to write back to Calendar.
    private(set) var lastCalendarRefresh: CalendarRefresh?
    var unavailableCalendarIDs: Set<String> = []
    var lastRefresh: Date?
    var lastRefreshInterval: DateInterval?
    var errorMessage: String?
    var isWorking = false
    var hasCompletedConnectedRefresh = false
    /// Caller-observed lifecycle fact for the unconfigured freshness policy.
    private(set) var trustedDayFreshnessLifecycle: TrustedDayCalendarFreshnessPolicy.Lifecycle = .offlineOrUnavailable

    init(defaults: UserDefaults = .standard, storeChangeCoalescingInterval: Duration = .milliseconds(250)) {
        let reader = EventKitCalendarReader()
        self.reader = reader
        self.storeChangeObserver = reader
        self.defaults = defaults
        self.storeChangeCoalescingInterval = storeChangeCoalescingInterval
        self.accessState = reader.accessState()
        self.selectedCalendarIDs = Set(defaults.stringArray(forKey: Self.selectionKey) ?? [])
        self.calendarAttentionRoles = Self.loadAttentionRoles(from: defaults)
        observeStoreChanges()
    }

    init(
        reader: any CalendarReading,
        defaults: UserDefaults,
        storeChangeCoalescingInterval: Duration = .milliseconds(250)
    ) {
        self.reader = reader
        self.storeChangeObserver = reader as? any CalendarStoreChangeObserving
        self.defaults = defaults
        self.storeChangeCoalescingInterval = storeChangeCoalescingInterval
        self.accessState = reader.accessState()
        self.selectedCalendarIDs = Set(defaults.stringArray(forKey: Self.selectionKey) ?? [])
        self.calendarAttentionRoles = Self.loadAttentionRoles(from: defaults)
        observeStoreChanges()
    }

    deinit {
        pendingStoreChangeRefresh?.cancel()
        let observer = storeChangeObserver
        Task { @MainActor in observer?.setStoreChangeHandler(nil) }
    }

    var isConnected: Bool {
        accessState == .fullAccess
            && !selectedCalendarIDs.subtracting(unavailableCalendarIDs).isEmpty
            && hasCompletedConnectedRefresh
    }

    var availableCalendarGroups: [CalendarSourceGroup] {
        Dictionary(grouping: availableCalendars, by: \.sourceID)
            .map { sourceID, calendars in
                let sourceTitle = calendars.first?.sourceTitle.trimmingCharacters(in: .whitespacesAndNewlines)
                return CalendarSourceGroup(
                    id: sourceID,
                    title: sourceTitle.flatMap { $0.isEmpty ? nil : $0 } ?? "Other calendars",
                    calendars: calendars.sorted {
                        $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending
                    }
                )
            }
            .sorted {
                let titleOrder = $0.title.localizedCaseInsensitiveCompare($1.title)
                return titleOrder == .orderedSame ? $0.id < $1.id : titleOrder == .orderedAscending
            }
    }

    func prepare() async {
        accessState = reader.accessState()
        guard accessState == .fullAccess else {
            invalidateRefresh(for: lifecycle(for: accessState))
            return
        }
        await loadCalendarsAndRefresh()
    }

    func requestAccess() async {
        isWorking = true
        errorMessage = nil
        defer { isWorking = false }
        do {
            accessState = try await reader.requestEventReadAccess()
            if accessState == .fullAccess {
                await loadCalendarsAndRefresh()
            } else {
                invalidateRefresh(for: lifecycle(for: accessState))
            }
        } catch {
            errorMessage = "Minder couldn’t request Calendar access. Try again."
            accessState = .unavailable(error.localizedDescription)
            invalidateRefresh(for: .offlineOrUnavailable)
        }
    }

    func toggleCalendar(_ id: String) {
        if selectedCalendarIDs.contains(id) {
            selectedCalendarIDs.remove(id)
        } else {
            selectedCalendarIDs.insert(id)
        }
        invalidateRefresh(for: .selectionChanged)
    }

    func saveSelectionAndRefresh() async {
        defaults.set(Array(selectedCalendarIDs).sorted(), forKey: Self.selectionKey)
        persistAttentionRoles()
        await refresh()
    }

    func saveSelectionAndRefresh(_ selection: Set<String>) async {
        if selectedCalendarIDs != selection {
            selectedCalendarIDs = selection
            invalidateRefresh(for: .selectionChanged)
        }
        await saveSelectionAndRefresh()
    }

    func saveSelectionAndRefresh(
        _ selection: Set<String>,
        attentionRoles: [String: CalendarAttentionRole]
    ) async {
        if selectedCalendarIDs != selection {
            selectedCalendarIDs = selection
            invalidateRefresh(for: .selectionChanged)
        }
        calendarAttentionRoles = attentionRoles
        await saveSelectionAndRefresh()
    }

    func attentionRole(for calendarID: String) -> CalendarAttentionRole {
        calendarAttentionRoles[calendarID] ?? .myDay
    }

    func refresh() async {
        guard accessState == .fullAccess, !selectedCalendarIDs.isEmpty else {
            connectedActivities = []
            invalidateRefresh(for: lifecycle(for: accessState))
            return
        }
        invalidateRefresh(for: .refreshInFlight)
        isWorking = true
        errorMessage = nil
        defer { isWorking = false }
        do {
            let calendar = Calendar.current
            let start = calendar.date(byAdding: .day, value: -1, to: .now) ?? .now
            let end = calendar.date(byAdding: .day, value: 14, to: .now) ?? .now
            let result = try reader.refresh(
                selectedCalendarIDs: selectedCalendarIDs,
                interval: DateInterval(start: start, end: end)
            )
            connectedActivities = result.occurrences.map { occurrence in
                var occurrence = occurrence
                occurrence.sourceAttentionRole = attentionRole(for: occurrence.id.calendarIdentifier)
                return occurrence
            }
            lastCalendarRefresh = result
            unavailableCalendarIDs = result.unavailableCalendarIDs
            lastRefresh = result.fetchedAt
            lastRefreshInterval = result.queriedInterval
            hasCompletedConnectedRefresh = true
            trustedDayFreshnessLifecycle = .active
        } catch {
            errorMessage = "Minder couldn’t refresh the selected calendars. Check the connection and try again."
            invalidateRefresh(for: .refreshFailed)
        }
    }

    /// Called by the app lifecycle owner before it leaves an active Calendar
    /// session. It deliberately does not initiate a replacement read, and it
    /// cancels one that a store change had already scheduled.
    func suspendCalendarRefresh() {
        pendingStoreChangeRefresh?.cancel()
        pendingStoreChangeRefresh = nil
        storeChangeGeneration += 1
        invalidateRefresh(for: .suspended)
    }

    private func loadCalendarsAndRefresh() async {
        do {
            availableCalendars = try reader.availableCalendars()
            await refresh()
        } catch {
            errorMessage = "Minder couldn’t load the available calendars."
            invalidateRefresh(for: .offlineOrUnavailable)
        }
    }

    private func observeStoreChanges() {
        storeChangeObserver?.setStoreChangeHandler { [weak self] in
            self?.handleStoreChange()
        }
    }

    /// Calendar reported a change, so the held receipt is no longer evidence of
    /// anything and is dropped at once. The last displayed occurrences stay in
    /// place until the replacement read lands, otherwise Today would blank for the
    /// length of the coalescing window on every sync. The read itself replaces the
    /// whole queried range, so a rescheduled event leaves its old day and appears
    /// on its new one without a duplicate.
    private func handleStoreChange() {
        lastCalendarRefresh = nil
        pendingStoreChangeRefresh?.cancel()
        pendingStoreChangeRefresh = nil
        storeChangeGeneration += 1
        // While the scene is suspended the receipt is already invalid and the
        // next `.active` transition reads through `prepare()`; scheduling a read
        // here would turn "suspended" back into "active" behind the scene's back.
        guard trustedDayFreshnessLifecycle != .suspended else { return }
        trustedDayFreshnessLifecycle = .storeChanged
        let generation = storeChangeGeneration
        pendingStoreChangeRefresh = Task { @MainActor [weak self, interval = storeChangeCoalescingInterval] in
            do {
                try await Task.sleep(for: interval)
            } catch {
                return
            }
            guard let self, !Task.isCancelled, self.storeChangeGeneration == generation else { return }
            self.pendingStoreChangeRefresh = nil
            await self.refresh()
        }
    }

    private func invalidateRefresh(for lifecycle: TrustedDayCalendarFreshnessPolicy.Lifecycle) {
        lastCalendarRefresh = nil
        hasCompletedConnectedRefresh = false
        trustedDayFreshnessLifecycle = lifecycle
    }

    private func lifecycle(for access: CalendarAccessState) -> TrustedDayCalendarFreshnessPolicy.Lifecycle {
        switch access {
        case .fullAccess: .offlineOrUnavailable
        case .unavailable: .offlineOrUnavailable
        case .notDetermined, .denied, .restricted, .writeOnly: .permissionLost
        }
    }

    private func persistAttentionRoles() {
        defaults.set(
            calendarAttentionRoles.mapValues(\.rawValue),
            forKey: Self.attentionRolesKey
        )
    }

    private static func loadAttentionRoles(from defaults: UserDefaults) -> [String: CalendarAttentionRole] {
        guard let storedRoles = defaults.dictionary(forKey: attentionRolesKey) as? [String: String] else {
            return [:]
        }
        return storedRoles.reduce(into: [:]) { result, entry in
            guard let role = CalendarAttentionRole(rawValue: entry.value) else { return }
            result[entry.key] = role
        }
    }
}
