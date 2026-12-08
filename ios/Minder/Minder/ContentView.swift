import SwiftUI
import SwiftData

struct ContentView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.openURL) private var openURL
    @Query(sort: \MinderOverlay.updatedAt) private var overlays: [MinderOverlay]
    @Query private var leaveAlertReceipts: [LeaveAlertReceipt]
    @Query private var activityAppearances: [ActivityAppearance]
    @Query(sort: \MinderActivity.updatedAt) private var minderActivities: [MinderActivity]
    @Query private var assistantReviewedApplications: [AssistantReviewedCommandApplication]
    @Query private var assistantReviewAudits: [AssistantReviewAuditRecord]
    @Query(sort: \TripSegment.startInstant) private var tripSegments: [TripSegment]
    @Query private var reviewedCalendarDestinations: [ReviewedCalendarDestination]
    @Query private var reviewedCalendarOrigins: [ReviewedCalendarOrigin]
    @Query(sort: \PreparationRoutine.updatedAt, order: .reverse) private var preparationRoutines: [PreparationRoutine]
    @Query(sort: \ActivityContextMetadata.updatedAt) private var activityContextMetadata: [ActivityContextMetadata]
    @State private var calendarModel = CalendarSetupModel()
    @State private var selectedPerson = "All"
    @State private var alertMessage: String?
    @State private var trustedDayShortcutMessage: String?
    @State private var operationError: String?
    @State private var selectedActivity: ActivityOccurrence?
    @State private var selectedDetailItem: TodayCardItem?
    @State private var pendingDetailRoute: PendingDetailRoute?
    @State private var removalCandidate: ActivityOccurrence?
    @State private var saveNotice: SaveNotice?
    @State private var unmatchedNotice: UnmatchedChangeNotice?
    @State private var showsCalendarSetup = false
    @State private var selectedReviewCandidate: OverlayReviewCandidate?
    @State private var selectedAppearanceActivity: ActivityOccurrence?
    @State private var settingsMessage: String?
    @State private var travelModel = ActivityTravelModel()
    @State private var showsWelcome = false
    @State private var opensCalendarAfterWelcome = false
    @State private var showsSettings = false
    @State private var opensCalendarAfterSettings = false
    @State private var notificationAuthorization: LeaveAlertAuthorization = .notDetermined
    @State private var selectedDay: Date
    @State private var visibleWeekAnchor: Date
    @State private var referenceNow: Date
    @State private var activityEditorPresentation = ActivityEditorPresentationState()
    @State private var keptSharedDraftIDs: Set<UUID> = []
    @State private var resolvedUITestSharedDraftIDs: Set<UUID> = []
    @State private var deferredSharedSaveMessage: String?
    @State private var minderRemovalCandidate: MinderActivity?
    @State private var removedMinderActivity: MinderActivitySnapshot?
    @State private var minderActivityMessage: String?
    @State private var localUndoQueue = LocalUndoQueue()
    @State private var pendingWidgetDeepLink: MinderWidgetDeepLink?
    @State private var showsRoutineLibrary = false
    @State private var routineTarget: TodayCardItem?
    @State private var assistantProposalReviewFixture: AssistantProposalReviewFixture?
    @State private var assistantExactTargetRoute: AssistantExactTargetRoute?
    @State private var assistantExactTargetReturnItem: TodayCardItem?
    @State private var showsOnDeviceAssistantAnalysis = false
    @State private var showsReviewSweep = false
    @State private var localSuggestionPreferences = LocalSuggestionPreferenceState()
    @State private var showsMinderNoticesList = false
    @State private var explainedMinderNotice: MinderNoticePresentation?
    @State private var selectedTodaySource: String?
    @State private var selectedTodayContext: ActivityContext?
    @State private var selectedDuplicateDisclosure: TodayDuplicateDisclosure?
    @State private var duplicatePreferenceStore = TodayDuplicatePreferenceStore()
    @State private var planningWidth: CGFloat = 0
    @State private var showsReviewSweepInDetail = false
    @State private var showsHiddenToday = false
    @State private var reviewedDestinationActivity: ActivityOccurrence?
    @State private var isAttachingReviewedDetails = false
    /// The sole UI owner for the exact trusted pair. It observes the existing
    /// Calendar setup model; it never opens a second Calendar read.
    @State private var trustedDayRuntime: TrustedDayTodayRuntime
    /// Persists only an explicit local freshness-policy acknowledgement. It
    /// does not persist a Calendar receipt or read Calendar itself.
    @State private var trustedDayCalendarLifecycleOwner: TrustedDayCalendarLifecycleOwner
    /// App-owned singleton local offline store. ContentView never creates a
    /// second key/store authority.
    private let trustedDayOfflineTransportRuntime: TrustedDayOfflineTransportRuntime?
    @State private var calendarOfflineProvenance = CalendarOfflineProvenanceStore()
    /// Only a deliberate Save/Update action may pass an otherwise-valid
    /// Calendar refresh into the offline publisher.
    @State private var offlineSaveRequested = false
    @State private var offlineStatus = OfflineContinuityPresentation(state: .unavailable)
    @State private var offlineCachedProjection: OfflineContinuityProjection?
    @State private var offlineReviewedDisplays: [OfflineContinuityReviewedDisplay] = []
    @State private var reviewedRouteCoordinator = ReviewedTransportRouteCoordinator()
    @State private var reviewedRouteReachability = TrustedDayReachability()
    @State private var reviewedOriginName = ""
    @State private var reviewedOriginLatitude = ""
    @State private var reviewedOriginLongitude = ""
    @State private var reviewedRouteRequestID = ""
    @State private var showsTrustedDaySourceInspection = false
    @State private var crossViewConflictReviewRequest: CrossViewConflictReviewRequest?
    @State private var showsKeepSeparateConfirmation = false
    /// Owns only reviewed Minder-side planning receipts. It has no Calendar,
    /// provider, task, household, or source mutation authority.
    @State private var trustedDayPlanningCoordinator: TrustedDayPlanningCoordinator
    @State private var showsTrustedDayPlanningReview = false
    @State private var selectedCommunicationRuntime: SelectedCommunicationRuntime
    @State private var businessOperationsRuntime: MinderBusinessOperationsRuntime
    @State private var showsSelectedCommunicationReview = false
    @State private var showsSelectedCommunicationHostedConsent = false
#if DEBUG
    @State private var uiTestFixturesReady = false
#endif
    @AppStorage("minder.setup-intro-version") private var setupIntroVersion = 0
    @AccessibilityFocusState private var localNoticeFocused: Bool
    private let usesPilotFixtures: Bool
    private let leaveAlertScheduler = UserNotificationLeaveAlertScheduler()
    /// Release passes `calendarTrustMount`, and the lifecycle owner holds the
    /// release freshness policy (ADR-0020). DEBUG passes the same flags unless
    /// a scenario seed brings its own or a pilot day keeps them off.
    private let trustedDayFeatureFlags: TrustedDayFeatureFlags
    private let usesTrustedDayDebugSeed: Bool
    private let personalSyncOwner: PersonalSyncRuntimeOwner

    private var usesAppStoreScreenshotFixtures: Bool {
#if DEBUG
        ProcessInfo.processInfo.arguments.contains("-uiTestAppStoreDay")
#else
        false
#endif
    }

    /// UI-test-only appearance injection. The shipped app keeps the app-level
    /// light appearance; this nested override exists only to render a
    /// deterministic accessibility matrix in DEBUG test builds.
    private var uiTestColorScheme: ColorScheme? {
#if DEBUG
        switch uiTestArgumentValue(after: "-MinderUITestColorScheme") {
        case "dark": .dark
        case "light": .light
        default: nil
        }
#else
        nil
#endif
    }

    private func uiTestArgumentValue(after flag: String) -> String? {
        let arguments = ProcessInfo.processInfo.arguments
        guard let index = arguments.firstIndex(of: flag) else { return nil }
        let valueIndex = arguments.index(after: index)
        guard valueIndex < arguments.endIndex else { return nil }
        return arguments[valueIndex]
    }

    private let ink = Color.minderInk
    private let ivory = Color.minderCanvas
    private let lavender = Color.minderViolet
    private let butter = Color.minderGold
    private let sage = Color.minderGold

    @MainActor init(
        usesPilotFixtures: Bool = false,
        trustedDayFeatureFlags: TrustedDayFeatureFlags? = nil,
        trustedDayRuntime: TrustedDayTodayRuntime? = nil,
        trustedDayCalendarLifecycleOwner: TrustedDayCalendarLifecycleOwner? = nil,
        selectedCommunicationRuntime: SelectedCommunicationRuntime? = nil,
        trustedDayReferenceNow: Date? = nil,
        usesTrustedDayDebugSeed: Bool = false,
        trustedDayOfflineTransportRuntime: TrustedDayOfflineTransportRuntime? = nil,
        businessOperationsRuntime: MinderBusinessOperationsRuntime? = nil,
        personalSyncOwner: PersonalSyncRuntimeOwner? = nil
    ) {
        let usesAppStoreFixtures = ProcessInfo.processInfo.arguments.contains("-uiTestAppStoreDay")
        let referenceNow = trustedDayReferenceNow ?? (usesPilotFixtures
            ? (usesAppStoreFixtures ? AppStorePreviewFixtures.now : PilotFixtures.now)
            : Date.now)
        _calendarModel = State(initialValue: CalendarSetupModel())
        _selectedDay = State(initialValue: Calendar.current.startOfDay(for: referenceNow))
        _visibleWeekAnchor = State(initialValue: Calendar.current.startOfDay(for: referenceNow))
        _referenceNow = State(initialValue: referenceNow)
        self.usesPilotFixtures = usesPilotFixtures
        self.trustedDayFeatureFlags = trustedDayFeatureFlags ?? .init()
        self.usesTrustedDayDebugSeed = usesTrustedDayDebugSeed
        _trustedDayRuntime = State(initialValue: trustedDayRuntime ?? .init())
        _trustedDayCalendarLifecycleOwner = State(initialValue: trustedDayCalendarLifecycleOwner ?? .init())
        _trustedDayPlanningCoordinator = State(initialValue: .init())
        self.trustedDayOfflineTransportRuntime = trustedDayOfflineTransportRuntime
        _selectedCommunicationRuntime = State(initialValue: selectedCommunicationRuntime ?? .init())
        _businessOperationsRuntime = State(initialValue: businessOperationsRuntime ?? .init())
        self.personalSyncOwner = personalSyncOwner ?? PersonalSyncRuntimeOwner()
    }

    @MainActor init(
        calendarModel: CalendarSetupModel,
        usesPilotFixtures: Bool = false,
        trustedDayFeatureFlags: TrustedDayFeatureFlags? = nil,
        trustedDayRuntime: TrustedDayTodayRuntime? = nil,
        trustedDayCalendarLifecycleOwner: TrustedDayCalendarLifecycleOwner? = nil,
        selectedCommunicationRuntime: SelectedCommunicationRuntime? = nil,
        trustedDayReferenceNow: Date? = nil,
        usesTrustedDayDebugSeed: Bool = false,
        trustedDayOfflineTransportRuntime: TrustedDayOfflineTransportRuntime? = nil,
        businessOperationsRuntime: MinderBusinessOperationsRuntime? = nil,
        personalSyncOwner: PersonalSyncRuntimeOwner? = nil
    ) {
        let usesAppStoreFixtures = ProcessInfo.processInfo.arguments.contains("-uiTestAppStoreDay")
        let referenceNow = trustedDayReferenceNow ?? (usesPilotFixtures
            ? (usesAppStoreFixtures ? AppStorePreviewFixtures.now : PilotFixtures.now)
            : Date.now)
        _calendarModel = State(initialValue: calendarModel)
        _selectedDay = State(initialValue: Calendar.current.startOfDay(for: referenceNow))
        _visibleWeekAnchor = State(initialValue: Calendar.current.startOfDay(for: referenceNow))
        _referenceNow = State(initialValue: referenceNow)
        self.usesPilotFixtures = usesPilotFixtures
        self.trustedDayFeatureFlags = trustedDayFeatureFlags ?? .init()
        self.usesTrustedDayDebugSeed = usesTrustedDayDebugSeed
        _trustedDayRuntime = State(initialValue: trustedDayRuntime ?? .init())
        _trustedDayCalendarLifecycleOwner = State(initialValue: trustedDayCalendarLifecycleOwner ?? .init())
        _trustedDayPlanningCoordinator = State(initialValue: .init())
        self.trustedDayOfflineTransportRuntime = trustedDayOfflineTransportRuntime
        _selectedCommunicationRuntime = State(initialValue: selectedCommunicationRuntime ?? .init())
        _businessOperationsRuntime = State(initialValue: businessOperationsRuntime ?? .init())
        self.personalSyncOwner = personalSyncOwner ?? PersonalSyncRuntimeOwner()
    }

    private var activities: [ActivityOccurrence] {
        var source: [ActivityOccurrence]
        if usesAppStoreScreenshotFixtures {
            source = AppStorePreviewFixtures.activities
        } else if usesPilotFixtures {
            source = PilotFixtures.activities
        } else {
            source = calendarModel.isConnected ? calendarModel.connectedActivities : []
        }
#if DEBUG
        if usesPilotFixtures, ProcessInfo.processInfo.arguments.contains("-uiTestTravelGuidanceDuplicate") {
            source.append(UITestFixtures.travelGuidanceDuplicateCalendarActivity)
        }
#endif
        let snapshots = activityAppearances.reduce(into: [String: ActivityAppearanceSnapshot]()) {
            $0[$1.stableKey] = ActivityAppearanceStore.snapshot(of: $1)
        }
        return source.map { activity in
            var resolved = ActivityAppearanceStore.apply(
                snapshots[ActivityAppearanceIdentity(activity: activity).stableKey],
                to: activity
            )
            if resolved.exactDestination == nil,
               let record = reviewedCalendarDestinations.first(where: {
                   $0.occurrenceKey == resolved.id.occurrenceKey
                       && $0.sourceLocationFingerprint == ReviewedCalendarDestination.fingerprint(for: resolved.locationName)
               }) {
                resolved.exactDestination = record.destination
            }
            return resolved
        }
    }

    private var legacyUnscheduledMinderActivities: [MinderActivity] {
        minderActivities.filter { $0.scheduleKind == .unscheduled }
    }

    /// Tasks intentionally stay outside Today’s time-based timeline. This keeps
    /// an untimed task visible even after the day’s activities have ended.
    private var legacyMinderTasks: [MinderActivity] {
        minderActivities
            .filter { $0.scheduleKind == .task }
            .sorted {
                if $0.isComplete != $1.isComplete { return !$0.isComplete }
                return $0.updatedAt > $1.updatedAt
            }
    }

    private var widgetItems: [TodayCardItem] {
        let imported = activities
            .filter { Calendar.current.isDate($0.start, inSameDayAs: referenceNow) }
            .map(TodayCardItem.calendar)
        let owned = minderActivities
            .filter { activity in
                guard activity.scheduleKind.requiresSchedule, let start = activity.start else { return false }
                return Calendar.current.isDate(start, inSameDayAs: referenceNow)
            }
            .map(TodayCardItem.minder)
        return attentionItems(in: imported + owned, matching: .priority)
        .sorted { $0.sortDate < $1.sortDate }
    }

    private var completedWidgetItemIDs: Set<String> {
        Set(
            minderActivities
                .filter(\.isComplete)
                .map { "minder:\($0.id.uuidString)" }
        )
    }

    private var widgetSnapshotStateKey: String {
        let itemState = widgetItems.map { item in
            [
                item.id,
                item.title,
                item.emoji,
                String(Int(item.sortDate.timeIntervalSince1970)),
                String(Int((item.end ?? .distantPast).timeIntervalSince1970)),
                String(item.isActive),
                String(item.isAllDay),
                item.attentionRole.rawValue,
            ].joined(separator: "|")
        }
        let completionState = completedWidgetItemIDs.sorted()
        let refreshState = calendarModel.lastRefresh.map { String(Int($0.timeIntervalSince1970)) } ?? "no-refresh"
        return (itemState + completionState + [refreshState]).joined(separator: "\n")
    }

    private var widgetRoutingStateKey: String {
        let ids = activities.map { "calendar:\($0.id.occurrenceKey)" }
            + minderActivities.map { "minder:\($0.id.uuidString)" }
        return (ids.sorted() + [String(calendarModel.hasCompletedConnectedRefresh)]).joined(separator: "|")
    }

    private var todayPresentationInput: TodayPresentationInput {
        TodayPresentationInput(
            importedActivities: activities,
            minderActivities: minderActivities,
            tripSegments: tripSegments,
            selectedDay: displayDate,
            selectedPerson: selectedPerson,
            referenceDate: referenceNow
        )
    }

    private var todaySelection: TodayPresentationSelection {
        return TrustedTodayPresentationSelector.select(
            legacyPresentation: todayPresentationInput.presentation,
            legacyTasks: legacyMinderTasks,
            legacyUnscheduledActivities: legacyUnscheduledMinderActivities,
            flags: trustedDayFeatureFlags,
            trustedProjection: trustedDayRuntime.snapshot?.trustedProjection,
            selectedDay: displayDate,
            referenceDate: referenceNow
        )
    }

    private var todayPresentation: TodayTravelDuplicateResolution {
        todaySelection.presentation.applyingDisplayPreferences(duplicatePreferenceStore.values)
    }

    private var minderTasks: [MinderActivity] {
        todaySelection.tasks
    }

    private var unscheduledMinderActivities: [MinderActivity] {
        todaySelection.unscheduledActivities
    }

    private var filteredTodayItems: [TodayCardItem] {
        todayPresentation.items.filter {
            TodayContextFilter.matches(
                $0,
                in: todayPresentation,
                selectedSource: selectedTodaySource,
                selectedContext: selectedTodayContext,
                contextsByKey: contextsByActivityKey
            )
        }
    }

    private var todayTimeline: TodayTimeline {
        TodayTimeline(
            items: filteredTodayItems,
            day: displayDate,
            referenceDate: referenceNow
        )
    }

    private var todaySourceLabels: [String] {
        Array(Set(todayPresentation.items.flatMap { todayPresentation.sourceLabels(for: $0) })).sorted()
    }

    private var contextsByActivityKey: [String: Set<ActivityContext>] {
        activityContextMetadata.reduce(into: [:]) { result, metadata in
            result[metadata.activityKey] = metadata.approvedContexts
        }
    }

    private var availableTodayContexts: [ActivityContext] {
        ActivityContext.allCases.filter { context in
            todayPresentation.items.contains { item in
                todayPresentation.members(for: item).contains { contexts(for: $0).contains(context) }
            }
        }
    }

    private var reviewSweepCandidates: [ReviewSweepCandidate] {
        ReviewSweepCandidate.candidates(
            from: todayPresentation.items.flatMap(todayPresentation.members(for:)),
            contextsByKey: contextsByActivityKey
        )
    }

    private func contexts(for item: TodayCardItem) -> Set<ActivityContext> {
        contextsByActivityKey[ActivityContextIdentity.key(for: item)] ?? []
    }

    private var priorityTimeline: TodayTimeline {
        TodayTimeline(
            items: attentionItems(in: todayTimeline.activeItems, matching: .priority),
            day: displayDate,
            referenceDate: referenceNow
        )
    }

    private var informationalTodayItems: [TodayCardItem] {
        attentionItems(in: todayTimeline.activeItems, matching: .informational)
    }

    private var hiddenTodayItems: [TodayCardItem] {
        attentionItems(in: todayTimeline.activeItems, matching: .hiddenToday)
    }

    private var minderNotices: [MinderNoticePresentation] {
        MinderNoticePresentation.active(
            items: todayTimeline.activeItems,
            overlays: overlays,
            preferences: localSuggestionPreferences,
            now: referenceNow,
            selectedDay: displayDate
        )
    }

    private func attention(for item: TodayCardItem) -> ActivityAttention {
        switch item {
        case .calendar(let activity):
            MinderOverlayStore.attention(for: activity, overlay: overlay(for: activity))
        case .minder(let activity):
            activity.attention
        case .trip(let segment):
            segment.attention
        case .importedTask:
            .informational
        }
    }

    private func attentionItems(
        in items: [TodayCardItem],
        matching attention: ActivityAttention
    ) -> [TodayCardItem] {
        items.filter { self.attention(for: $0) == attention }
    }

    private var currentTodayItem: TodayCardItem? {
        priorityTimeline.current
    }

    private var nextTodayItem: TodayCardItem? {
        priorityTimeline.upNext
    }

    private var travelActivity: ActivityOccurrence? {
        guard let nextTodayItem else { return nil }
        return todayPresentation.travelGuidanceActivity(for: nextTodayItem)
    }

    private var assignedPersonNames: [String] {
        let imported = activities.map(\.childName).filter { $0 != "Unassigned" }
        let owned = minderActivities.flatMap(\.people)
        return Array(Set(imported + owned)).sorted()
    }

    private var displayDate: Date {
        selectedDay
    }

    private var showsActivitySurface: Bool {
        usesPilotFixtures || calendarModel.isConnected || !minderActivities.isEmpty || !tripSegments.isEmpty
    }

    /// Census of the selected day before Right Now and before Filters.
    /// A quiet Right Now is not an empty day.
    private var unfilteredDayItems: [TodayCardItem] {
        TodayPresentationInput(
            importedActivities: activities,
            minderActivities: minderActivities,
            tripSegments: tripSegments,
            selectedDay: displayDate,
            selectedPerson: "All",
            referenceDate: referenceNow
        ).presentation.items
    }

    private var selectedDayIsEmpty: Bool {
        unfilteredDayItems.isEmpty
            && legacyMinderTasks.isEmpty
            && legacyUnscheduledMinderActivities.isEmpty
    }

    private var unfilteredScheduledCount: Int {
        TodayTimeline(
            items: unfilteredDayItems,
            day: displayDate,
            referenceDate: referenceNow
        ).activeItems.count
    }

    private var todayFilterIsActive: Bool {
        selectedPerson != "All" || selectedTodaySource != nil || selectedTodayContext != nil
    }

    /// One scheduled item has nothing to filter. An active filter stays, even if it hides every result.
    private var showsScheduleControls: Bool {
        unfilteredScheduledCount > 1 || todayFilterIsActive
    }

    /// Refresh and unavailable-service failures stay on Today.
    /// Choosing not to connect a calendar does not: that path stays in More and Settings.
    private var calendarConnectionReportsFailure: Bool {
        if calendarModel.errorMessage != nil { return true }
        switch calendarModel.accessState {
        case .unavailable:
            return true
        case .fullAccess
            where !calendarModel.selectedCalendarIDs.subtracting(calendarModel.unavailableCalendarIDs).isEmpty
                && !calendarModel.isConnected:
            return true
        default:
            return false
        }
    }

    private var showsCalendarConnectionCard: Bool {
        !usesPilotFixtures && calendarConnectionReportsFailure
    }

    /// Keeps the synthetic assistant entry point out of the ordinary pilot Today
    /// surface while leaving one deterministic route for UI acceptance coverage.
    private var showsAssistantProposalTestRoute: Bool {
#if DEBUG
        usesPilotFixtures && ProcessInfo.processInfo.arguments.contains("-uiTestAssistantProposalFixture")
#else
        false
#endif
    }

    @MainActor private var overlaySnapshots: [MinderOverlaySnapshot] {
        overlays.map(MinderOverlayStore.snapshot(of:))
    }

    private var reviewCandidates: [OverlayReviewCandidate] {
        guard calendarModel.hasCompletedConnectedRefresh else { return [] }
        return OverlayReviewClassifier.candidates(
            overlays: overlaySnapshots,
            occurrences: calendarModel.connectedActivities,
            selectedCalendarIDs: calendarModel.selectedCalendarIDs,
            unavailableCalendarIDs: calendarModel.unavailableCalendarIDs,
            queriedInterval: calendarModel.lastRefreshInterval
        )
    }

    /// A strong one-to-one match belongs beside the current Today item instead
    /// of appearing as a duplicate standalone card below it.
    private var inlineReviewCandidateIDs: Set<String> {
        Set(todayTimeline.activeItems.compactMap { reviewCandidate(for: $0)?.id })
    }

    private var standaloneReviewCandidates: [OverlayReviewCandidate] {
        reviewCandidates.filter { !inlineReviewCandidateIDs.contains($0.id) }
    }

    private func reviewCandidate(for item: TodayCardItem) -> OverlayReviewCandidate? {
        let matches = todayPresentation.members(for: item).compactMap { member -> OverlayReviewCandidate? in
            guard case .calendar(let occurrence) = member else { return nil }
            return OverlayReviewClassifier.uniqueReviewCandidate(
                forPossibleMatch: occurrence,
                in: reviewCandidates
            )
        }
        let uniqueMatches = Dictionary(matches.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        return uniqueMatches.count == 1 ? uniqueMatches.values.first : nil
    }

    private var savedNoteSnapshots: [MinderOverlaySnapshot] {
        overlaySnapshots
            .filter { $0.reviewState == .keptAsNote }
            .sorted { ($0.occurrenceStart ?? .distantPast) < ($1.occurrenceStart ?? .distantPast) }
    }

    private var statusAlertPlanningSurface: some View {
        adaptivePlanningSurface
            .alert("Leave alert", isPresented: Binding(
                get: { alertMessage != nil },
                set: { if !$0 { alertMessage = nil } }
            )) {
                Button("Done", role: .cancel) { alertMessage = nil }
            } message: {
                Text(alertMessage ?? "")
            }
            .alert("Minder Day view", isPresented: Binding(
                get: { trustedDayShortcutMessage != nil },
                set: { if !$0 { trustedDayShortcutMessage = nil } }
            )) {
                Button("Done", role: .cancel) { trustedDayShortcutMessage = nil }
            } message: {
                Text(trustedDayShortcutMessage ?? "")
            }
            .alert("Minder couldn’t make that change", isPresented: Binding(
                get: { operationError != nil },
                set: { if !$0 { operationError = nil } }
            )) {
                Button("Done", role: .cancel) { operationError = nil }
            } message: {
                Text(operationError ?? "")
            }
            .alert("Kept separate", isPresented: $showsKeepSeparateConfirmation) {
                Button("Done", role: .cancel) {}
            } message: {
                Text("No relationship was saved. Calendar was not changed.")
            }
            .alert("Minder Settings", isPresented: Binding(
                get: { settingsMessage != nil },
                set: { if !$0 { settingsMessage = nil } }
            )) {
                Button("Done", role: .cancel) { settingsMessage = nil }
            } message: {
                Text(settingsMessage ?? "")
            }
            .alert("Minder updated", isPresented: Binding(
                get: { minderActivityMessage != nil },
                set: { if !$0 { minderActivityMessage = nil } }
            )) {
                if removedMinderActivity != nil {
                    Button("Undo") { restoreRemovedMinderActivity() }
                }
                Button("Done", role: .cancel) { minderActivityMessage = nil }
            } message: {
                Text(minderActivityMessage ?? "")
            }
    }

    private var destructiveAlertPlanningSurface: some View {
        AnyView(statusAlertPlanningSurface)
            .modifier(RoutinePresentationModifier(
                isLibraryPresented: $showsRoutineLibrary,
                target: $routineTarget,
                overlays: overlays,
                onApply: { routine, target in apply(routine, to: target) }
            ))
            .alert(
                minderRemovalCandidate?.scheduleKind == .task
                    ? "Delete this task?"
                    : "Delete this activity?",
                isPresented: Binding(
                    get: { minderRemovalCandidate != nil },
                    set: { if !$0 { minderRemovalCandidate = nil } }
                ),
                presenting: minderRemovalCandidate
            ) { activity in
                Button(
                    activity.scheduleKind == .task ? "Delete task" : "Delete activity",
                    role: .destructive
                ) { removeMinderActivity(activity) }
                Button("Cancel", role: .cancel) { minderRemovalCandidate = nil }
            } message: { activity in
                Text("\(activity.title) will be deleted from Minder. Imported calendars are unchanged.")
            }
            .alert(
                "Remove Minder details?",
                isPresented: Binding(
                    get: { removalCandidate != nil },
                    set: { if !$0 { removalCandidate = nil } }
                ),
                presenting: removalCandidate
            ) { activity in
                Button("Remove details", role: .destructive) {
                    removeFromMinder(activity)
                }
                Button("Cancel", role: .cancel) {
                    removalCandidate = nil
                }
            } message: { activity in
                Text(removalConfirmationMessage(for: activity))
                    .accessibilityIdentifier("remove-minder-confirmation-message")
            }
    }

    private var coreSheetPlanningSurface: some View {
        AnyView(destructiveAlertPlanningSurface)
            .sheet(item: $selectedActivity) { activity in
                AddToMinderFlow(
                    activity: activity,
                    existing: localDetails(for: activity)
                ) { receipt, _ in
                    unmatchedNotice = nil
                    saveNotice = SaveNotice(
                        activity: activity,
                        change: .saved(receipt: receipt)
                    )
                }
            }
            .sheet(item: $selectedAppearanceActivity) { activity in
                ActivityAppearanceEditor(
                    activity: activity,
                    existing: appearanceSnapshot(for: activity),
                    onSaved: { receipt in
                        offerAppearanceUndo(.init(change: .importedSaved(activity: activity, receipt: receipt)))
                    },
                    onReset: { receipt in
                        offerAppearanceUndo(.init(change: .importedReset(activity: activity, receipt: receipt)))
                    }
                )
            }
            .sheet(item: compactSelectedDetailItem, onDismiss: presentPendingDetailRoute) { item in
                activityDetailSheet(for: item)
            }
            .sheet(isPresented: activityEditorIsPresented) {
                ActivityEditorSheetContent(
                    route: Binding(
                        get: { activityEditorPresentation.route },
                        set: { activityEditorPresentation.replaceRouteForPresentedSheet($0) }
                    ),
                    selectedDay: displayDate,
                    onCancel: dismissActivityEditor,
                    onKeepIncoming: keepSharedDraftForLater,
                    onDiscardIncoming: discardSharedDraft,
                    onStartManualTravel: { activityEditorPresentation.present(.manualTravel) },
                    onSaved: finishSavingActivity
                )
                .modifier(ActivityEditorSheetPresentation())
            }
            .sheet(isPresented: $showsCalendarSetup) {
                CalendarSetupView(model: calendarModel)
            }
            .sheet(isPresented: $showsTrustedDaySourceInspection) {
                NavigationStack {
                    SourceListView(
                        sourceStatuses: trustedDayTrustPresentation?.sourceStatuses ?? [],
                        dayViews: trustedDayTrustPresentation?.dayViews ?? [],
                        onRecovery: handleTrustedDayRecovery,
                        onManageViews: nil
                    )
                    .navigationTitle("Sources")
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button("Done") { showsTrustedDaySourceInspection = false }
                        }
                    }
                }
                // Opens at half height so a short list does not sit above an
                // empty sheet; the person drags up when the list is longer.
                // At accessibility text sizes half height cuts off the first
                // card, so the sheet opens at full height there.
                .presentationDetents(dynamicTypeSize.isAccessibilitySize ? [.large] : [.medium, .large])
                .presentationDragIndicator(dynamicTypeSize.isAccessibilitySize ? .hidden : .visible)
                // A half-height sheet is translucent by default, which blurs
                // Today into the sheet behind its title; keep it on Minder's canvas.
                .presentationBackground(Color.minderCanvas)
                .accessibilityIdentifier("trusted-day-source-inspection")
            }
            .sheet(item: $crossViewConflictReviewRequest) { request in
                NavigationStack {
                    CrossViewConflictReviewView(
                        presentation: trustedDayTrustPresentation,
                        visibleTarget: request.visibleTarget,
                        requestedRoute: request.requestedRoute,
                        onAction: { action in
                            handleCrossViewConflictReview(action, request: request)
                        }
                    )
                }
            }
            .sheet(item: $reviewedDestinationActivity) { activity in
                ReviewedDestinationResolutionView(activity: activity) {}
            }
            .sheet(isPresented: $showsSettings, onDismiss: {
                if opensCalendarAfterSettings {
                    opensCalendarAfterSettings = false
                    showsCalendarSetup = true
                }
            }) {
                MinderSettingsView(
                    status: settingsStatus,
                    onManageCalendars: {
                        opensCalendarAfterSettings = true
                        showsSettings = false
                    },
                    onResetMinderData: {
                        Task { await resetMinderData() }
                    },
                    localSuggestionPreferences: localSuggestionPreferences,
                    dismissedSuggestions: dismissedMinderNotices.map { presentation in
                        .init(dismissal: presentation.dismissal, targetTitle: presentation.targetTitle)
                    },
                    onSetLocalSuggestionEnabled: { kind, enabled in
                        setLocalSuggestionEnabled(enabled, for: kind)
                    },
                    onRestoreLocalSuggestion: restoreMinderNoticeFromSettings
                    , businessOperationsRuntime: businessOperationsRuntime,
                    personalSync: personalSyncOwner.settings,
                    onEnablePersonalSync: personalSyncOwner.enable,
                    onDisablePersonalSync: personalSyncOwner.disable,
                    onRetryPersonalSync: personalSyncOwner.retry,
                    onRecreatePersonalSyncZone: personalSyncOwner.approveZoneRecreationAndRetry,
                    onDeletePersonalSyncCloudCopy: personalSyncOwner.deleteCloudCopyAfterConfirmation
                    , onRemovePersonalSyncLocalCopy: personalSyncOwner.removeLocalCopyAfterConfirmation
                    , onRebindPersonalSyncAccount: personalSyncOwner.rebindToCurrentAccountKeepingLocalData
                    , onApprovePersonalSyncDevice: personalSyncOwner.approvePendingDevice
                    , onRejectPersonalSyncDevice: personalSyncOwner.rejectPendingDevice
                    , onRevokePersonalSyncDevice: personalSyncOwner.revokeDevice
                )
            }
    }

    private var presentedPlanningSurface: some View {
        AnyView(coreSheetPlanningSurface)
            .sheet(isPresented: $showsMinderNoticesList) {
                NavigationStack {
                    MinderNoticesListView(
                        notices: minderNotices,
                        onOpen: { notice in
                            showsMinderNoticesList = false
                            openMinderNotice(notice)
                        },
                        onHide: hideMinderNotice,
                        onMute: muteMinderNotice,
                        onExplain: { explainedMinderNotice = $0 }
                    )
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button("Done") { showsMinderNoticesList = false }
                        }
                    }
                }
            }
            .sheet(item: $explainedMinderNotice) { notice in
                NavigationStack {
                    ContentUnavailableView(
                        "Why you are seeing this",
                        systemImage: "checklist",
                        description: Text(notice.explanation)
                    )
                    .padding()
                    .navigationTitle("Minder noticed")
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button("Done") { explainedMinderNotice = nil }
                        }
                    }
                }
                .accessibilityIdentifier("minder-notice-explanation")
            }
            .fullScreenCover(isPresented: $showsWelcome, onDismiss: {
                if opensCalendarAfterWelcome {
                    opensCalendarAfterWelcome = false
                    showsCalendarSetup = true
                }
            }) {
                MinderWelcomeView(
                    isWorking: calendarModel.isWorking,
                    onContinue: {
                        Task {
                            await calendarModel.requestAccess()
                            setupIntroVersion = 1
                            opensCalendarAfterWelcome = true
                            showsWelcome = false
                        }
                    }
                )
            }
            .sheet(item: $selectedReviewCandidate) { candidate in
                UnmatchedDetailReviewView(
                    candidate: candidate,
                    isAttaching: isAttachingReviewedDetails,
                    onAttach: { occurrence in
                        Task { await attachSavedDetails(candidate, to: occurrence) }
                    },
                    onKeepAsNote: { keepAsNote(candidate) },
                    onRemove: { removeUnmatched(candidate) }
                )
            }
            .sheet(item: $assistantProposalReviewFixture) { fixture in
                AssistantProposalReviewFlow(
                    fixture: fixture,
                    onDecline: { assistantProposalReviewFixture = nil },
                    onCancel: { assistantProposalReviewFixture = nil }
                )
            }
            .sheet(item: $assistantExactTargetRoute, onDismiss: restoreAssistantExactTargetDetail) { route in
                NavigationStack {
                    OnDeviceAssistantSelectedItemReviewHost(
                        model: .init(
                            record: route.record,
                            fields: OnDeviceAssistantSelectedItemReviewHostModel.defaultFields(for: route.record),
                            manifest: .selectedItemV1,
                            generator: OnDeviceAssistantSelectedItemGeneratorFactory.makeDefault(),
                            resolveCurrent: { currentAssistantExactTargetRecord(for: route.record) },
                            currentDayContext: {
                                let view = trustedDayRuntime.snapshot?.dayViewStore.activeDayView
                                return [String(selectedDay.timeIntervalSinceReferenceDate), view.map { $0.id.rawValue.uuidString } ?? "no-view", view.map { String($0.updatedAt.timeIntervalSinceReferenceDate) } ?? "no-incarnation", route.record.identity.assistantReviewDescription].joined(separator: "|")
                            }
                        ),
                        onExit: {
                            assistantExactTargetReturnItem = route.returnItem
                            assistantExactTargetRoute = nil
                        }
                    )
                }
            }
            .sheet(isPresented: $showsOnDeviceAssistantAnalysis) {
                OnDeviceAssistantAnalysisFlow()
            }
            .sheet(isPresented: $showsReviewSweep) {
                ReviewSweepView(candidates: reviewSweepCandidates) { changes in
                    applyContextChanges(changes)
                    showsReviewSweep = false
                }
            }
            .sheet(item: $selectedDuplicateDisclosure) { disclosure in
                NavigationStack {
                    ScrollView {
                        TodayDuplicateDisclosureView(
                            disclosure: disclosure,
                            isCombined: duplicatePreferenceStore.values[disclosure.id]?.showsSeparately != true
                        ) { choice in
                            duplicatePreferenceStore.apply(choice, to: disclosure)
                            selectedDuplicateDisclosure = nil
                        }
                        .padding(MinderLayout.contentInset)
                    }
                    .background(Color.minderCanvas)
                    .navigationTitle(disclosure.kind.navigationTitle)
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button("Done") { selectedDuplicateDisclosure = nil }
                        }
                    }
                }
            }
            .sheet(isPresented: $showsTrustedDayPlanningReview) {
                NavigationStack {
                    TrustedDayPlanningReviewSurface(coordinator: trustedDayPlanningCoordinator)
                        .navigationTitle("Plan review")
                        .toolbar {
                            ToolbarItem(placement: .cancellationAction) {
                                Button("Done") { showsTrustedDayPlanningReview = false }
                            }
                        }
                }
            }
            .sheet(isPresented: $showsSelectedCommunicationReview) {
                NavigationStack {
                    SelectedCommunicationReviewSurface(
                        model: selectedCommunicationRuntime.review,
                        onCorrect: { selectedCommunicationRuntime.correct($0) },
                        onDiscard: { selectedCommunicationRuntime.discard() },
                        onSave: { selectedCommunicationRuntime.save() },
                        onDelete: { selectedCommunicationRuntime.deleteOrRevoke() },
                        onRevokeSource: {
                            guard let pointer = selectedCommunicationRuntime.review.draft?.pointer else { return }
                            selectedCommunicationRuntime.deleteOrRevoke(accountID: pointer.accountID, sourceAppID: pointer.sourceAppID)
                        },
                        onOpenOriginal: { operationError = selectedCommunicationRuntime.originalRoute.map { "Open the original selected item in its source: \($0)" } ?? "The original selected item is unavailable." },
                        onUseOnlineHelp: { selectedCommunicationRuntime.hostedConsent.ask(for: selectedCommunicationRuntime.review.draft); showsSelectedCommunicationHostedConsent = true },
                    )
                        .navigationTitle("Selected item")
                        .toolbar {
                            ToolbarItem(placement: .cancellationAction) { Button("Done") { showsSelectedCommunicationReview = false } }
                        }
                }
                .accessibilityIdentifier("selected-communication-review")
            }
            .sheet(isPresented: $showsSelectedCommunicationHostedConsent) {
                NavigationStack {
                    SelectedCommunicationHostedConsentSurface(coordinator: selectedCommunicationRuntime.hostedConsent) {
                        guard let draft = selectedCommunicationRuntime.review.draft else { return }
                        Task { await selectedCommunicationRuntime.hostedConsent.continueAfterConsent(draft: draft, consentID: UUID().uuidString, version: 1) }
                    }
                    .navigationTitle("Online help")
                }
            }
    }

    var body: some View {
        uiTestAppearanceSurface
            .onOpenURL { url in
                // A Share handoff names one opaque envelope UUID.  It is not a
                // request to inspect the rest of the App Group queue.
                guard url.scheme == "minder", url.host == "selected-share",
                      let id = UUID(uuidString: url.lastPathComponent),
                      selectedCommunicationRuntime.receiveSharedSelection(id: id) else { return }
                showsSelectedCommunicationReview = true
            }
#if DEBUG
            .overlay(alignment: .topLeading) {
                if uiTestFixturesReady {
                    Color.clear
                        .frame(width: 1, height: 1)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel("UI test fixtures ready")
                        .accessibilityIdentifier("ui-test-fixtures-ready")
                        .allowsHitTesting(false)
                }
            }
#endif
            .task {
                LeaveAlertForegroundVerifier.shared.install { identifier in
                    await verifyLeaveAlertShouldPresent(identifier: identifier)
                }
                migrateMinderNoticePreferences()
                loadLocalSuggestionPreferences()
                await resetPilotDataIfRequested()
                seedUITestMixedDayIfRequested()
                seedUITestMinderNoticePackingIfRequested()
                enableUITestMinderNoticePackingIfRequested()
                seedUITestTravelGuidanceDuplicateIfRequested()
                seedUITestTripOnlyIfRequested()
                seedUITestFilterPersonIfRequested()
                applyUITestPersonFilterIfRequested()
                seedUITestUnmatchedDetailIfRequested()
                seedUITestStaleDetailReviewIfRequested()
                seedUITestImportedDetailsIfRequested()
                ingestFinalizedShareCommands()
                routePendingSharedDraftIfPossible()
                // Restore only the sealed reviewed checkpoint before Calendar
                // starts a live refresh. Cached values never join live rows.
                refreshOfflineStatus()
                reviewedRouteReachability.start()
                await calendarModel.prepare()
                synchronizeTrustedDayRuntimeFromCalendarReceipt()
                consumeTrustedDayShortcutRoute()
                routeUITestWidgetDeepLinkIfRequested()
                prepareFirstLaunchIfNeeded()
                // Only the Settings sheet reads this, and its button reads it
                // again before opening, so the rest of launch does not wait for
                // the answer. On a simulator that has just booted, the
                // notification service answers only once it finishes starting
                // up: 240 s and 279 s under load, which held the UI-test
                // readiness marker (docs/evidence/launch-readiness-2026-09-25.md).
                Task {
                    notificationAuthorization = await leaveAlertScheduler.authorization()
                }
                travelModel.resetIfNeeded(for: travelActivity)
                await reconcileLeaveAlerts()
                publishWidgetSnapshot()
                resolvePendingWidgetDeepLinkIfPossible()
#if DEBUG
                if ProcessInfo.processInfo.arguments.contains("-resetPilotData") {
                    await Task.yield()
                    uiTestFixturesReady = true
                }
#endif
            }
            .task {
                await keepReferenceTimeCurrent()
            }
            .task {
                while !Task.isCancelled {
                    refreshTrustedDayAppIntentAuthority()
                    consumeTrustedDayShortcutRoute()
                    do {
                        try await Task.sleep(for: .seconds(1))
                    } catch {
                        return
                    }
                }
            }
            .onChange(of: scenePhase) { _, newPhase in
                switch newPhase {
                case .active:
                    personalSyncOwner.applicationBecameActive()
                    refreshReferenceTime()
                    reviewedRouteReachability.start()
                    Task {
                        ingestFinalizedShareCommands()
                        routePendingSharedDraftIfPossible()
                        await calendarModel.prepare()
                        synchronizeTrustedDayRuntimeFromCalendarReceipt()
                        notificationAuthorization = await leaveAlertScheduler.authorization()
                        travelModel.resetIfNeeded(for: travelActivity)
                        await reconcileLeaveAlerts()
                        publishWidgetSnapshot()
                        resolvePendingWidgetDeepLinkIfPossible()
                    }
                case .inactive, .background:
                    calendarModel.suspendCalendarRefresh()
                    reviewedRouteReachability.stop()
                    // Backgrounding is not new source evidence. Keep the
                    // authenticated reviewed cache for a later cold relaunch.
                    synchronizeTrustedDayRuntimeFromCalendarReceipt()
                @unknown default:
                    calendarModel.suspendCalendarRefresh()
                    reviewedRouteReachability.stop()
                    synchronizeTrustedDayRuntimeFromCalendarReceipt()
                }
            }
            .onChange(of: calendarModel.trustedDayFreshnessLifecycle) { _, _ in
                if calendarModel.trustedDayFreshnessLifecycle != .active,
                   calendarModel.trustedDayFreshnessLifecycle != .suspended,
                   calendarModel.trustedDayFreshnessLifecycle != .refreshInFlight {
                    invalidateOfflineForCalendarLifecycleChange()
                }
                synchronizeTrustedDayRuntimeFromCalendarReceipt()
            }
            .onChange(of: calendarModel.selectedCalendarIDs) { _, _ in
                invalidateOfflineForCalendarLifecycleChange()
                synchronizeTrustedDayRuntimeFromCalendarReceipt()
            }
            .onChange(of: travelActivityStateKey) { _, _ in
                travelModel.resetIfNeeded(for: travelActivity)
            }
            .onChange(of: calendarModel.lastCalendarRefresh?.fetchedAt) { _, _ in
                // Fresh source-row reconnect is performed by the publication
                // owner before replacement. Do not overwrite its conflict with
                // a generic invalidation here.
                synchronizeTrustedDayRuntimeFromCalendarReceipt()
                if trustedDayOfflineTransportRuntime?.reconnectState == .conflict {
                    offlineStatus = .init(state: .reconnectConflict)
                }
            }
            .onChange(of: calendarModel.hasCompletedConnectedRefresh) { _, _ in
                synchronizeTrustedDayRuntimeFromCalendarReceipt()
            }
            .onChange(of: calendarModel.selectedCalendarIDs) { _, _ in
                // handled by the authoritative selection observer above
            }
            .onChange(of: widgetSnapshotStateKey) { _, _ in
                publishWidgetSnapshot()
            }
            .onChange(of: widgetRoutingStateKey) { _, _ in
                resolvePendingWidgetDeepLinkIfPossible()
            }
            .onOpenURL(perform: openWidgetDeepLink)
    }

    private var uiTestAppearanceSurface: some View {
#if DEBUG
        Group {
            if let uiTestColorScheme {
                presentedPlanningSurface
                    .environment(\.colorScheme, uiTestColorScheme)
            } else {
                presentedPlanningSurface
            }
        }
#else
        presentedPlanningSurface
#endif
    }

    private var adaptivePlanningSurface: some View {
        GeometryReader { proxy in
            Group {
                if planningLayout == .regular {
                    regularPlanningView
                } else {
                    compactPlanningView
                }
            }
            .onAppear { planningWidth = proxy.size.width }
            .onChange(of: proxy.size) { _, size in planningWidth = size.width }
            .onChange(of: assignedPersonNames) { _, names in
                if selectedPerson != "All" && !names.contains(selectedPerson) {
                    selectedPerson = "All"
                }
            }
        }
        .tint(lavender)
    }

    private var planningLayout: AdaptivePlanningLayout {
        AdaptivePlanningLayout.resolve(
            availableWidth: planningWidth,
            dynamicTypeSize: dynamicTypeSize
        )
    }

    private var compactSelectedDetailItem: Binding<TodayCardItem?> {
        Binding(
            get: { planningLayout == .compact ? selectedDetailItem : nil },
            set: { selectedDetailItem = $0 }
        )
    }

    private var compactPlanningView: some View {
        NavigationStack {
            todayCollection
        }
        .toolbar(.hidden, for: .navigationBar)
    }

    @ViewBuilder
    private var regularPlanningView: some View {
        if showsRegularPlanningDetail {
            HStack(spacing: 0) {
                regularTodayCanvas

                Divider()

                regularPlanningDetail
                    .frame(width: AdaptivePlanningLayout.inspectorWidth(for: planningWidth))
                    .frame(maxHeight: .infinity)
            }
            .accessibilityIdentifier("adaptive-planning-two-column")
        } else if !minderNotices.isEmpty, planningWidth >= 1_120 {
            HStack(spacing: 0) {
                regularTodayCanvas

                Divider()

                regularMinderNoticeRail
                    .frame(width: AdaptivePlanningLayout.inspectorWidth(for: planningWidth))
                    .frame(maxHeight: .infinity)
            }
            .accessibilityIdentifier("adaptive-planning-notice-rail")
        } else {
            regularTodayCanvas
                .accessibilityIdentifier("adaptive-planning-regular")
        }
    }

    private var showsRegularPlanningDetail: Bool {
        showsReviewSweepInDetail || selectedDetailItem != nil
    }

    private var regularTodayCanvas: some View {
        NavigationStack {
            todayCollection
                .navigationTitle("Today")
                .navigationBarTitleDisplayMode(.inline)
        }
        .accessibilityIdentifier("adaptive-planning-day")
    }

    @ViewBuilder
    private var regularPlanningDetail: some View {
        if showsReviewSweepInDetail {
            NavigationStack {
                ReviewSweepView(
                    candidates: reviewSweepCandidates,
                    embedsInNavigation: false,
                    onApply: { changes in
                        applyContextChanges(changes)
                        showsReviewSweepInDetail = false
                    },
                    onCancel: { showsReviewSweepInDetail = false }
                )
            }
            .accessibilityIdentifier("adaptive-review-detail")
        } else if let item = selectedDetailItem {
            NavigationStack {
                activityDetailContent(for: item)
                    .navigationTitle("Activity details")
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button("Close") { selectedDetailItem = nil }
                                .keyboardShortcut(.escape, modifiers: [])
                                .accessibilityIdentifier("adaptive-detail-close")
                        }
                    }
            }
            .accessibilityIdentifier("adaptive-activity-detail")
        } else {
            EmptyView()
        }
    }

    private var todayCollection: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: MinderLayout.sectionSpacing) {
                if showsAssistantProposalTestRoute {
                    assistantProposalFixtureCard
                }
                dayHeader
                if showsLeadingRightNow {
                    rightNowCard
                }
                if showsQuietIdleNow {
                    quietIdleNowStatus
                }
                if !demotesRoutineControlsBelowSchedule {
                    todayRoutineControls
                }
                if showsActivitySurface {
                    if showsScheduleControls {
                        scheduledTimelineControls
                    }
                    allDayActivities
                    upNextSection
                    if demotesRoutineControlsBelowSchedule {
                        todayRoutineControls
                    }
                    laterActivities
                    informationalActivities
                    earlierActivities
                    unscheduledActivities
                    tasksSection
                    hiddenTodayActivities
                } else if demotesRoutineControlsBelowSchedule {
                    todayRoutineControls
                }
                if showsCalendarConnectionCard {
                    calendarConnectionCard
                }
                actionableTodayNotices
                needsReview
                savedNotes
            }
            .padding(.horizontal, MinderLayout.contentInset)
            .padding(.bottom, 36)
        }
        .accessibilityIdentifier("today-scroll-view")
        .background {
            ivory
                .ignoresSafeArea()
                .accessibilityElement()
                .accessibilityIdentifier("today-light-surface")
        }
        .safeAreaInset(edge: .top, spacing: 0) {
            Rectangle()
                .fill(ivory.opacity(0.97))
                .frame(height: 8)
                .overlay(alignment: .bottom) {
                    Divider()
                        .opacity(0.20)
                }
                .background(ivory.ignoresSafeArea(edges: .top))
                .accessibilityHidden(true)
        }
        .safeAreaInset(edge: .bottom) {
            // While the compact Details sheet is up it shows this banner itself.
            if compactSelectedDetailItem.wrappedValue == nil {
                localUndoBanner
            }
        }
    }

    private var localUndoBanner: some View {
        LocalUndoBannerSlot(isPresented: localUndoQueue.current != nil) {
            if let presentation = localUndoQueue.current {
                LocalUndoBanner(
                    presentation: presentation,
                    queuedCount: localUndoQueue.queuedCount,
                    onUndo: undoCurrentLocalChange,
                    onDismiss: dismissCurrentLocalUndo
                )
                .padding(.horizontal, MinderLayout.contentInset)
                .padding(.bottom, 8)
            }
        }
    }

    private var trustedDayPlanningEntry: some View {
        Button {
            showsTrustedDayPlanningReview = true
        } label: {
            HStack(alignment: .center, spacing: 12) {
                Image(systemName: "checklist")
                    .font(.title3)
                    .frame(width: 32, height: 32)
                    .background(lavender.opacity(0.14), in: RoundedRectangle(cornerRadius: 10))
                VStack(alignment: .leading, spacing: 2) {
                    Text("Plan review")
                        .font(.headline)
                    Text(trustedDayPlanningSummary)
                        .font(.subheadline)
                        .foregroundStyle(ink.opacity(0.70))
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(ink.opacity(0.55))
            }
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .padding(MinderLayout.standardSpacing)
        }
        .buttonStyle(.plain)
        .background(Color.minderSurface, in: RoundedRectangle(cornerRadius: MinderLayout.cardCornerRadius))
        .overlay { RoundedRectangle(cornerRadius: MinderLayout.cardCornerRadius).stroke(Color.minderDivider, lineWidth: 1) }
        .accessibilityLabel("Plan review")
        .accessibilityValue(trustedDayPlanningSummary)
        .accessibilityHint("Shows source, scope, freshness, effect, and recovery for planning results")
        .accessibilityIdentifier("trusted-day-planning-entry")
    }

    /// The day comes first. These cards appear only when a person can make a
    /// useful decision, and always after the scheduled commitments they affect.
    @ViewBuilder
    private var actionableTodayNotices: some View {
        if let saveNotice {
            savedNotice(saveNotice)
        }
        if let unmatchedNotice {
            unmatchedChangeNotice(unmatchedNotice)
        }
        calendarAttention
        if showsTrustedDayPlanningEntry {
            trustedDayPlanningEntry
        }
        if showsOfflineContinuityAction {
            offlineContinuityControls
        }
        if let presentation = trustedDayTrustPresentation,
           requiresTrustedDayAttention(presentation) {
            TrustedDayTrustStatusSurface(
                presentation: presentation,
                onSelectView: selectTrustedDayView,
                onInspectSources: inspectTrustedDaySources,
                onManageViews: nil,
                onRecovery: handleTrustedDayRecovery,
                onCompareConflict: presentCrossViewConflictReview
            )
        }
        if planningLayout == .compact || planningWidth < 1_120 {
            minderNoticesSection
        }
    }

    private var showsTrustedDayPlanningEntry: Bool {
        trustedDayPlanningCoordinator.presentation.state == .needsReview
    }

    private var showsOfflineContinuityAction: Bool {
        offlineStatus.state == .reconnectConflict
    }

    private func requiresTrustedDayAttention(_ presentation: TrustedDayTrustStatusPresentation) -> Bool {
        guard let sourceStatus = presentation.sourceStatus else {
            return !presentation.conflicts.isEmpty
        }
        switch sourceStatus.kind {
        case .partial, .limited, .noSources:
            return true
        case .current, .refreshing:
            return !presentation.conflicts.isEmpty
        }
    }

    @ViewBuilder
    private var scheduledTimelineControls: some View {
        VStack(alignment: .leading, spacing: MinderLayout.compactSpacing) {
            HStack(alignment: .center, spacing: MinderLayout.standardSpacing) {
                Text("Schedule")
                    .font(.headline)
                    .foregroundStyle(ink)
                Spacer(minLength: 0)
                TodayQuickFilterBar(
                    personLabels: assignedPersonNames,
                    sourceLabels: todaySourceLabels,
                    availableContexts: availableTodayContexts,
                    selectedPerson: $selectedPerson,
                    selectedSource: $selectedTodaySource,
                    selectedContext: $selectedTodayContext
                )
            }
            if selectedPerson != "All" || selectedTodaySource != nil || selectedTodayContext != nil {
                Text("Filters change scheduled items only. Unscheduled activities and Tasks stay visible.")
                    .font(.subheadline)
                    .foregroundStyle(ink.opacity(0.70))
                    .accessibilityIdentifier("today-filter-scope")
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Schedule filters")
        .accessibilityIdentifier("today-schedule-controls")
    }

    private var trustedDayPlanningSummary: String {
        switch trustedDayPlanningCoordinator.presentation.state {
        case .ready: "Current planning results ready to review"
        case .needsReview: "Some planning inputs need review"
        case .unavailable: "Waiting for current planning evidence"
        }
    }

    private func openPlanningDetail(_ item: TodayCardItem) {
        showsReviewSweepInDetail = false
        selectedDetailItem = item
    }

    private func openReviewSweep() {
        if planningLayout == .regular {
            selectedDetailItem = nil
            showsReviewSweepInDetail = true
        } else {
            showsReviewSweep = true
        }
    }

    private func publishWidgetSnapshot() {
        do {
            try MinderWidgetSnapshotPublisher().publish(
                items: widgetItems,
                completedItemIDs: completedWidgetItemIDs,
                at: .now
            )
        } catch {
            // Today remains authoritative if the extension container is unavailable.
            // The widget will show its honest unavailable or stale state until a later refresh succeeds.
        }
    }

    private func openWidgetDeepLink(_ url: URL) {
        if url.scheme == MinderWidgetDeepLink.scheme, url.host == "today" {
            selectedPerson = "All"
            selectedDay = Calendar.current.startOfDay(for: .now)
            visibleWeekAnchor = selectedDay
            return
        }
        guard let deepLink = MinderWidgetDeepLink(url: url) else { return }
        pendingWidgetDeepLink = deepLink
        resolvePendingWidgetDeepLinkIfPossible()
    }

    private func routeUITestWidgetDeepLinkIfRequested() {
#if DEBUG
        guard ProcessInfo.processInfo.arguments.contains("-uiTestWidgetDeepLink") else { return }
        guard
            let activity = PilotFixtures.activities.first,
            let url = MinderWidgetDeepLink(
                source: .calendar,
                activityID: activity.id.occurrenceKey
            ).url
        else { return }
        openWidgetDeepLink(url)
#endif
    }

    private func resolvePendingWidgetDeepLinkIfPossible() {
        guard let deepLink = pendingWidgetDeepLink else { return }

        switch deepLink.source {
        case .calendar:
            if let activity = activities.first(where: { $0.id.occurrenceKey == deepLink.activityID }) {
                presentWidgetActivity(.calendar(activity))
            } else if calendarModel.hasCompletedConnectedRefresh
                || calendarModel.accessState != .fullAccess
                || calendarModel.selectedCalendarIDs.isEmpty {
                pendingWidgetDeepLink = nil
                operationError = "That imported activity is no longer available in the selected calendars."
            }

        case .minder:
            guard
                let activityID = UUID(uuidString: deepLink.activityID),
                let activity = minderActivities.first(where: { $0.id == activityID })
            else {
                pendingWidgetDeepLink = nil
                operationError = "That Minder activity is no longer available."
                return
            }
            presentWidgetActivity(.minder(activity))
        }
    }

    private func presentWidgetActivity(_ item: TodayCardItem) {
        pendingWidgetDeepLink = nil
        selectedPerson = "All"
        selectedDay = Calendar.current.startOfDay(for: item.sortDate)
        visibleWeekAnchor = selectedDay
        openPlanningDetail(item)
    }

    private func prepareFirstLaunchIfNeeded() {
#if DEBUG
        let arguments = ProcessInfo.processInfo.arguments
        if arguments.contains("-uiTestFirstLaunch") {
            setupIntroVersion = 0
        } else if arguments.contains("-uiTestCalendarFixture") || usesPilotFixtures {
            return
        }
#endif
        if calendarModel.isConnected || !calendarModel.selectedCalendarIDs.isEmpty {
            setupIntroVersion = 1
        } else if setupIntroVersion < 1 {
            showsWelcome = true
        }
    }

    private var settingsStatus: MinderSettingsStatus {
        MinderSettingsStatus(
            calendarAccess: calendarModel.accessState,
            selectedCalendarCount: calendarModel.selectedCalendarIDs.count,
            unavailableCalendarCount: calendarModel.unavailableCalendarIDs.count,
            notificationAuthorization: notificationAuthorization,
            locationAuthorization: travelModel.locationAuthorization
        )
    }

    private var statusBanner: some View {
        Text(statusBannerText)
            .font(.caption.weight(.semibold))
            .foregroundStyle(ink.opacity(0.72))
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8)
            .background(Color.minderVioletSoft, in: Capsule())
            .overlay { Capsule().stroke(Color.minderViolet.opacity(0.28), lineWidth: 1) }
            .padding(.top, 8)
    }

    private var statusBannerText: String {
        if usesAppStoreScreenshotFixtures {
            return "Sample day · fictional details"
        }
        if usesPilotFixtures {
            return "Synthetic pilot day · no family data"
        }
        if calendarModel.isConnected {
            return "Calendar connected · imported events stay read-only"
        }
        if !minderActivities.isEmpty {
            return "Activities saved in Minder · calendar optional"
        }
        return "Start in Minder or connect a calendar"
    }

    private var assistantProposalFixtureCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("Local assistant review example", systemImage: "sparkles")
                .font(.headline)
                .foregroundStyle(ink)
            Text("Synthetic fixture only. It does not send data, save an activity, or change Calendar.")
                .font(.subheadline)
                .foregroundStyle(ink.opacity(0.70))
            Button("Open local review example") {
                assistantProposalReviewFixture = .synthetic
            }
            .buttonStyle(.bordered)
            .frame(minHeight: 44)
            .accessibilityIdentifier("open-assistant-proposal-fixture")
            Button("Open unresolved local review example") {
                assistantProposalReviewFixture = .syntheticUnresolved
            }
            .buttonStyle(.bordered)
            .frame(minHeight: 44)
            .accessibilityIdentifier("open-assistant-proposal-unresolved-fixture")
            Button("Try on-device analysis spike") {
                showsOnDeviceAssistantAnalysis = true
            }
            .buttonStyle(.bordered)
            .frame(minHeight: 44)
            .accessibilityIdentifier("open-on-device-analysis-spike")
        }
        .padding()
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.white.opacity(0.72), in: RoundedRectangle(cornerRadius: 16))
    }

    private var dayHeader: some View {
        dayHeaderTitle
    }

    /// Right Now leads when something is happening, or when nothing is coming.
    /// Idle now with Up Next omits the raised card so the clear window cannot outweigh the next move.
    private var showsLeadingRightNow: Bool {
        currentTodayItem != nil || nextTodayItem == nil
    }

    /// When now is idle and something is coming, a non-card line still answers
    /// "what is happening now" without competing with Up Next.
    private var showsQuietIdleNow: Bool {
        currentTodayItem == nil && nextTodayItem != nil
    }

    private var quietIdleNowStatus: some View {
        HStack(alignment: .firstTextBaseline, spacing: MinderLayout.standardSpacing) {
            Label("RIGHT NOW", systemImage: "circle.fill")
                .font(.caption.weight(.bold))
                .foregroundStyle(ink.opacity(0.62))
                .labelStyle(.titleAndIcon)
            Text(rightNowTitle)
                .font(.subheadline)
                .foregroundStyle(.minderSecondaryInk)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("right-now-quiet")
    }

    /// Right Now owns the first decision in the day. On an empty day, create
    /// and day-picking follow that signal. When something is coming, they wait
    /// until after Up Next so the next move is not under two toolbars.
    private var demotesRoutineControlsBelowSchedule: Bool {
        currentTodayItem != nil || nextTodayItem != nil
    }

    private var todayRoutineControls: some View {
        VStack(alignment: .leading, spacing: MinderLayout.standardSpacing) {
            dayHeaderActions
            weekRail
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Today controls")
        .accessibilityIdentifier("today-routine-controls")
    }

    private var dayHeaderTitle: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(usesAppStoreScreenshotFixtures ? "Your Day" : (usesPilotFixtures ? "Harper’s Day" : dayTitle))
                .font(.system(.largeTitle, design: .rounded, weight: .bold))
                .foregroundStyle(ink)
            Text(
                usesAppStoreScreenshotFixtures
                    ? displayDate.formatted(.dateTime.weekday(.wide).month(.wide).day())
                    : usesPilotFixtures
                    ? "Pilot family · \(displayDate.formatted(.dateTime.weekday(.wide).month(.wide).day()))"
                    : displayDate.formatted(.dateTime.weekday(.wide).month(.wide).day())
            )
                .font(.headline)
                .foregroundStyle(ink.opacity(0.62))
                .accessibilityIdentifier("today-date-header")
            if usesAppStoreScreenshotFixtures || usesPilotFixtures {
                Label(statusBannerText, systemImage: calendarModel.isConnected ? "calendar.badge.checkmark" : "calendar.badge.exclamationmark")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(ink.opacity(0.68))
                    .accessibilityIdentifier("today-status-inline")
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var dayHeaderActions: some View {
        let layout = dynamicTypeSize >= .xxxLarge
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
            : AnyLayout(HStackLayout(spacing: 8))
        return layout {
            addActivityHeaderButton

            Button("Add task", systemImage: "checklist") {
                presentActivityEditor(.addTask)
            }
            .buttonStyle(MinderSecondaryButtonStyle())
            .frame(minHeight: 44)
            .accessibilityHint("Creates an untimed task saved in Minder")
            .accessibilityIdentifier("add-task-header")

            dayHeaderMoreMenu
        }
    }

    @ViewBuilder
    private var addActivityHeaderButton: some View {
        if demotesRoutineControlsBelowSchedule {
            Button("Add activity", systemImage: "plus.circle.fill") {
                presentActivityEditor(.add)
            }
            .buttonStyle(MinderSecondaryButtonStyle())
            .frame(minHeight: 44)
            .keyboardShortcut("n", modifiers: .command)
            .accessibilityHint("Creates a scheduled or unscheduled activity saved in Minder")
            .accessibilityIdentifier("add-activity-header")
        } else {
            Button("Add activity", systemImage: "plus.circle.fill") {
                presentActivityEditor(.add)
            }
            .buttonStyle(MinderPrimaryButtonStyle())
            .frame(minHeight: 44)
            .keyboardShortcut("n", modifiers: .command)
            .accessibilityHint("Creates a scheduled or unscheduled activity saved in Minder")
            .accessibilityIdentifier("add-activity-header")
        }
    }

    @ViewBuilder
    private var dayHeaderMoreMenu: some View {
        let menu = Menu {
            Button("Routines", systemImage: "list.bullet.clipboard") {
                routineTarget = nil
                showsRoutineLibrary = true
            }
            .accessibilityIdentifier("open-routines")

            Button(calendarStatusLabel, systemImage: "calendar") {
                showsCalendarSetup = true
            }
            .accessibilityIdentifier("calendar-setup-link")

            // Today shows source status only when something needs attention
            // (`requiresTrustedDayAttention`), so this is the route to the
            // sources when they are healthy. DIRECTION.md Thesis: source
            // status is "reachable and quiet".
            if trustedDayTrustPresentation?.authority == .trusted {
                Button("Sources", systemImage: "square.stack.3d.up") {
                    inspectTrustedDaySources()
                }
                .accessibilityIdentifier("open-trusted-day-sources")
            }

            Button("Review categories", systemImage: "tag.fill") {
                openReviewSweep()
            }
            .accessibilityIdentifier("review-sweep-quick-link")

            SelectedCommunicationEntrySurface(runtime: selectedCommunicationRuntime) {
                showsSelectedCommunicationReview = true
            }
            .accessibilityIdentifier("add-selected-item-from-more")

            Button("Settings", systemImage: "gearshape") {
                Task {
                    notificationAuthorization = await leaveAlertScheduler.authorization()
                    showsSettings = true
                }
            }
            .accessibilityIdentifier("open-minder-settings")
        } label: {
            if dynamicTypeSize >= .xxxLarge {
                Label("More", systemImage: "ellipsis.circle")
                    .frame(minHeight: MinderLayout.minimumControlHeight)
            } else {
                Label("More", systemImage: "ellipsis.circle")
                    .labelStyle(.iconOnly)
                    .frame(minHeight: MinderLayout.minimumControlHeight)
            }
        }
        .accessibilityHint("Routines, Calendar, sources, review categories, selected-item intake, and Settings")
        .accessibilityIdentifier("today-more-menu")

        if dynamicTypeSize >= .xxxLarge {
            menu.buttonStyle(MinderSecondaryButtonStyle())
        } else {
            menu.buttonStyle(MinderCompactIconButtonStyle())
        }
    }

    private var dayTitle: String {
        todayTimeline.isReferenceDay ? "Today" : displayDate.formatted(.dateTime.weekday(.wide))
    }

    private var weekRail: some View {
        VStack(alignment: .leading, spacing: MinderLayout.compactSpacing) {
            if dynamicTypeSize.isAccessibilitySize {
                accessibleDayPicker
            } else {
                HStack(spacing: 8) {
                    dayNavigationButton(title: "Previous day", systemImage: "chevron.left", offset: -1)
                    weekRailChips
                    dayNavigationButton(title: "Next day", systemImage: "chevron.right", offset: 1)
                }
            }
            if !todayTimeline.isReferenceDay && !usesPilotFixtures {
                Button("Return to Today") {
                    let today = Calendar.current.startOfDay(for: referenceNow)
                    visibleWeekAnchor = today
                    selectDay(today)
                }
                .font(.subheadline.weight(.semibold))
                .frame(minHeight: 44)
                .accessibilityIdentifier("return-to-today")
            }
        }
    }

    private var accessibleDayPicker: some View {
        VStack(spacing: MinderLayout.compactSpacing) {
            Menu {
                ForEach(weekDates, id: \.self) { date in
                    Button(date.formatted(date: .complete, time: .omitted)) {
                        selectDay(date)
                    }
                }
            } label: {
                Label(displayDate.formatted(date: .complete, time: .omitted), systemImage: "calendar")
                    .font(.headline)
                    .frame(maxWidth: .infinity, minHeight: MinderLayout.minimumControlHeight, alignment: .leading)
            }
            .buttonStyle(MinderSecondaryButtonStyle())
            .accessibilityLabel("Selected day, \(displayDate.formatted(date: .complete, time: .omitted))")
            .accessibilityHint("Choose a day from this week")
            .accessibilityIdentifier("accessible-day-picker")

            HStack {
                dayNavigationButton(title: "Previous day", systemImage: "chevron.left", offset: -1)
                Spacer(minLength: MinderLayout.standardSpacing)
                dayNavigationButton(title: "Next day", systemImage: "chevron.right", offset: 1)
            }
        }
        .accessibilityElement(children: .contain)
    }

    private var weekRailChips: some View {
        GeometryReader { geo in
            let spacing: CGFloat = 5
            let sevenWidth = weekChipWidth(in: geo.size.width, count: 7, spacing: spacing)
            let count = sevenWidth >= MinderLayout.minimumControlHeight ? 7 : 5
            let chipWidth = weekChipWidth(in: geo.size.width, count: count, spacing: spacing)
            HStack(spacing: spacing) {
                ForEach(railDates(count: count), id: \.self) { date in
                    weekRailChip(for: date, width: chipWidth)
                }
            }
        }
        .frame(maxWidth: .infinity, minHeight: 58, maxHeight: 58)
    }

    private func weekChipWidth(in width: CGFloat, count: Int, spacing: CGFloat) -> CGFloat {
        guard count > 0 else { return 0 }
        return (width - CGFloat(count - 1) * spacing) / CGFloat(count)
    }

    private func railDates(count: Int) -> [Date] {
        let calendar = Calendar.current
        let selected = calendar.startOfDay(for: displayDate)
        let leading = count / 2
        let start = calendar.date(byAdding: .day, value: -leading, to: selected) ?? selected
        return (0..<count).compactMap { calendar.date(byAdding: .day, value: $0, to: start) }
    }

    private func weekRailChip(for date: Date, width: CGFloat) -> some View {
        let isSelected = Calendar.current.isDate(date, inSameDayAs: displayDate)
        let isToday = Calendar.current.isDate(date, inSameDayAs: referenceNow)
        return Button {
            selectDay(date)
        } label: {
            VStack(spacing: 3) {
                Text(isToday ? "TODAY" : date.formatted(.dateTime.weekday(.abbreviated)).uppercased())
                    .font(.caption)
                    .bold()
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                Text(date.formatted(.dateTime.day()))
                    .font(.title3)
                    .bold()
            }
            .foregroundStyle(isSelected ? Color.minderCanvas : .minderInk)
            .frame(width: width, height: 58)
            .background(isSelected ? Color.minderViolet : Color.minderSurface, in: RoundedRectangle(cornerRadius: MinderLayout.controlCornerRadius))
            .overlay {
                RoundedRectangle(cornerRadius: MinderLayout.controlCornerRadius)
                    .stroke(isToday && !isSelected ? Color.minderRose : Color.minderDivider, lineWidth: isToday && !isSelected ? 2 : 1)
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(date.formatted(date: .long, time: .omitted))
        .accessibilityValue(isToday ? "Today" : "")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier("day-\(Int(Calendar.current.startOfDay(for: date).timeIntervalSince1970))")
    }

    private var weekDates: [Date] {
        railDates(count: 7)
    }

    private func dayNavigationButton(title: String, systemImage: String, offset: Int) -> some View {
        Button {
            moveSelectedDay(by: offset)
        } label: {
            Image(systemName: systemImage)
                .frame(width: 44, height: 44)
                .foregroundStyle(ink.opacity(0.72))
                .background(Color.minderSurface, in: Circle())
                .overlay { Circle().stroke(Color.minderDivider, lineWidth: 1) }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .accessibilityIdentifier(offset < 0 ? "previous-day" : "next-day")
    }

    private func selectDay(_ date: Date) {
        selectedDay = Calendar.current.startOfDay(for: date)
        selectedPerson = "All"
    }

    private func moveSelectedDay(by offset: Int) {
        let calendar = Calendar.current
        guard let date = calendar.date(byAdding: .day, value: offset, to: displayDate) else { return }
        visibleWeekAnchor = calendar.startOfDay(for: date)
        selectDay(date)
    }

    private var calendarStatusLabel: String {
        switch calendarModel.accessState {
        case .fullAccess where !calendarModel.unavailableCalendarIDs.isEmpty:
            "Calendar needs attention"
        case .fullAccess where calendarModel.selectedCalendarIDs.isEmpty:
            "Choose calendars"
        case .fullAccess:
            "Calendar"
        case .denied, .restricted, .writeOnly:
            "Calendar access off"
        case .notDetermined:
            "Connect calendar"
        case .unavailable:
            "Calendar needs attention"
        }
    }

    private var calendarConnectionCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label(calendarConnectionTitle, systemImage: "calendar.badge.plus")
                .font(.system(.title2, design: .rounded, weight: .bold))
            Text(calendarConnectionMessage)
                .foregroundStyle(ink.opacity(0.68))
            Button(calendarConnectionAction) {
                showsCalendarSetup = true
            }
            .buttonStyle(MinderPrimaryButtonStyle())
            .accessibilityIdentifier("calendar-empty-state-action")
        }
        .foregroundStyle(ink)
        .frame(maxWidth: .infinity, alignment: .leading)
        .minderCard(.raised)
        .accessibilityIdentifier("calendar-empty-state")
    }

    private var calendarConnectionTitle: String {
        if calendarModel.errorMessage != nil { return "Calendar could not refresh" }
        switch calendarModel.accessState {
        case .notDetermined:
            return "Connect your calendar"
        case .fullAccess where calendarModel.selectedCalendarIDs.isEmpty:
            return "Choose calendars"
        case .fullAccess:
            return "Calendar needs attention"
        case .denied, .restricted, .writeOnly:
            return "Calendar access is off"
        case .unavailable:
            return "Calendar is unavailable"
        }
    }

    private var calendarConnectionMessage: String {
        if let error = calendarModel.errorMessage { return error }
        switch calendarModel.accessState {
        case .notDetermined:
            return "Choose which calendars Minder may read. No events are displayed until you connect one."
        case .fullAccess where calendarModel.selectedCalendarIDs.isEmpty:
            return "Select at least one calendar to show its events in Minder."
        case .fullAccess:
            return "Review the selected calendars and try the read-only refresh again."
        case .denied, .restricted, .writeOnly:
            return "Allow Calendar access in Settings to show events. Minder does not replace them with sample activities."
        case .unavailable(let message):
            return message
        }
    }

    private var calendarConnectionAction: String {
        switch calendarModel.accessState {
        case .notDetermined, .denied, .restricted, .writeOnly:
            return "Open Calendar setup"
        default:
            return "Review Calendar setup"
        }
    }

    @ViewBuilder
    private var calendarAttention: some View {
        if !calendarModel.unavailableCalendarIDs.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                Label("A selected calendar is no longer available", systemImage: "exclamationmark.triangle.fill")
                    .font(.headline)
                Text("Events from that calendar are hidden. Saved Minder details stay local and may need review.")
                    .font(.subheadline)
                Button("Open Calendar setup") { showsCalendarSetup = true }
                    .font(.subheadline.weight(.bold))
                    .frame(minHeight: 44)
            }
            .foregroundStyle(ink)
            .minderCard(.gold)
            .accessibilityIdentifier("calendar-needs-attention")
        }
    }

    /// Status authority is deliberately independent from the Today takeover
    /// selector. A partial but exact source receipt can explain itself here
    /// while the existing Today hierarchy remains on screen.
    private var trustedDayTrustPresentation: TrustedDayTrustStatusPresentation? {
        guard let snapshot = trustedDayRuntime.snapshot else { return nil }
        return TrustedDayTrustSurfaceMountGate.presentation(
            flags: trustedDayFeatureFlags,
            projection: snapshot.trustedProjection.projection,
            dayViewStore: snapshot.dayViewStore,
            now: referenceNow
        )
    }

    private var offlineContinuityControls: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(offlineStatus.title).font(.headline)
            Text(offlineStatus.detail).font(.subheadline)
            if offlineStatus.state == .reconnectConflict {
                Button("Review changes") { showsTrustedDaySourceInspection = true }
                    .accessibilityIdentifier("offline-review-source-changes")
                Button("Keep saved day") { refreshOfflineStatus() }
                    .accessibilityIdentifier("offline-keep-saved-day")
            }
            if let cached = offlineCachedProjection {
                ForEach(cached.values, id: \.exactTargetID) { value in
                    if let display = offlineReviewedDisplays.first(where: { $0.exactTargetID == value.exactTargetID }) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(display.title).font(.caption.weight(.semibold))
                            Text(display.isAllDay ? "All day" : "\(display.start.formatted(date: .omitted, time: .shortened))–\(display.end?.formatted(date: .omitted, time: .shortened) ?? "time needs review")")
                                .font(.caption2)
                            Text("From \(display.sourceDisplayLabel) · \(display.recoveryLabel)").font(.caption2)
                        }
                        .accessibilityElement(children: .combine)
                        .accessibilityIdentifier("offline-saved-item-\(value.exactTargetID)")
                    } else {
                        Text("Saved calendar item needs a fresh review")
                            .font(.caption)
                            .accessibilityIdentifier("offline-saved-item-unavailable-\(value.exactTargetID)")
                    }
                }
                ForEach(cached.sourceMarkers, id: \.sourceKey) { marker in
                    let label = offlineReviewedDisplays.first(where: { $0.sourceKey == marker.sourceKey })?.sourceDisplayLabel ?? "Selected Calendar source"
                    Text("\(label): \(marker.status.rawValue.capitalized)")
                        .font(.caption)
                        .accessibilityIdentifier("offline-source-marker-\(marker.sourceKey)")
                }
            }
            Button(offlineSaveRequested ? "Update saved trusted day" : "Save this trusted day for offline use") {
                offlineSaveRequested = true
                synchronizeTrustedDayRuntimeFromCalendarReceipt()
                refreshOfflineStatus()
            }
            .disabled(trustedDayRuntime.snapshot == nil)
            .accessibilityIdentifier("offline-save-trusted-day")
            Button("Remove saved trusted day", role: .destructive) {
                offlineSaveRequested = false
                _ = trustedDayOfflineTransportRuntime?.removeReviewedDay()
                offlineStatus = .init(state: .unavailable)
            }
            .accessibilityIdentifier("offline-remove-trusted-day")
        }
        .foregroundStyle(ink)
        .minderCard(.raised)
        .accessibilityElement(children: .contain)
    }

    private func refreshOfflineStatus() {
        guard let runtime = trustedDayOfflineTransportRuntime else { offlineStatus = .init(state: .unavailable); return }
        switch runtime.offlineState() {
        case .ready:
            let result = runtime.offlineProjection(viewID: "All", kind: .today)
            switch result {
            case let .projection(value):
                guard let displays = runtime.reviewedDisplays(), Set(displays.map(\.exactTargetID)).isSuperset(of: Set(value.values.map(\.exactTargetID))) else {
                    offlineCachedProjection = nil
                    offlineReviewedDisplays = []
                    offlineStatus = .init(state: .unavailable)
                    return
                }
                offlineCachedProjection = value
                offlineReviewedDisplays = displays
                let ages = value.sourceMarkers.map(\.age)
                offlineStatus = .init(state: ages.isEmpty ? .current : .cached(age: ages.max() ?? 0))
            case let .unavailable(markers):
                offlineCachedProjection = nil; offlineReviewedDisplays = []
                offlineStatus = .init(state: markers.contains(where: { $0.status == .expired }) ? .expired : .stale)
            case .corrupt: offlineCachedProjection = nil; offlineReviewedDisplays = []; offlineStatus = .init(state: .unavailable)
            }
        case .unavailable: offlineCachedProjection = nil; offlineReviewedDisplays = []; offlineStatus = .init(state: .unavailable)
        }
    }

    private func invalidateOfflineForCalendarLifecycleChange() {
        // Selection, permission, refresh, suspension, and source lifecycle
        // changes share one fail-closed path. This does not write Calendar.
        offlineSaveRequested = false
        offlineCachedProjection = nil
        _ = trustedDayOfflineTransportRuntime?.invalidateAllKnownTargets()
        offlineStatus = .init(state: .unavailable)
    }

    @ViewBuilder
    private var reviewedRouteControls: some View {
        if let activity = travelActivity {
            VStack(alignment: .leading, spacing: 8) {
                Text("Reviewed route").font(.headline)
                Text(reviewedRouteCopy)
                    .font(.subheadline)
                TextField("Starting place name", text: $reviewedOriginName)
                    .accessibilityIdentifier("reviewed-route-origin-name")
                TextField("Starting latitude", text: $reviewedOriginLatitude)
                    .keyboardType(.numbersAndPunctuation)
                TextField("Starting longitude", text: $reviewedOriginLongitude)
                    .keyboardType(.numbersAndPunctuation)
                TextField("Reviewed travel plan ID", text: $reviewedRouteRequestID)
                    .textInputAutocapitalization(.never)
                    .accessibilityIdentifier("reviewed-route-plan-id")
                Button("Save reviewed starting place") { saveReviewedOrigin(for: activity) }
                    .accessibilityIdentifier("reviewed-route-save-origin")
                Button("Calculate reviewed route") {
                    Task { await calculateReviewedRoute(for: activity) }
                }
                .accessibilityIdentifier("reviewed-route-calculate")
                if let route = reviewedRouteCoordinator.presentation {
                    Text("\(route.mode.rawValue.capitalized): \(Int(route.duration / 60)) min. Leave \(route.departure.formatted(date: .omitted, time: .shortened)); arrive \(route.arrival.formatted(date: .omitted, time: .shortened)).")
                        .font(.subheadline)
                        .accessibilityIdentifier("reviewed-route-summary")
                    Button("Open route") { _ = reviewedRouteCoordinator.openRoute() }
                        .accessibilityIdentifier("reviewed-route-open")
                }
            }
            .foregroundStyle(ink)
            .minderCard(.raised)
        }
    }

    private var reviewedRouteCopy: String {
        switch reviewedRouteCoordinator.state {
        case .idle: "Save both endpoints and a current reviewed travel plan before calculating. Minder will not use your device location."
        case .missingReviewedOrigin: "Choose and save a starting place for this exact activity."
        case .changedOrigin: "The activity location changed. Review and save the starting place again."
        case .missingReviewedDestination: "Choose a reviewed destination for this exact activity first."
        case .stale: "The reviewed travel timing is missing or out of date. Refresh and review it first."
        case .calculating: "Calculating your reviewed route."
        case .ready: "Reviewed route is ready. Check it before you leave."
        case .offline: "A route needs a network connection. No route was applied."
        case .noRoute: "Apple Maps found no route. Review this trip manually."
        case .failed: "Minder could not calculate a route. Review this trip manually."
        case .manual: "This travel mode needs manual route review."
        }
    }

    private func saveReviewedOrigin(for activity: ActivityOccurrence) {
        guard let latitude = Double(reviewedOriginLatitude), let longitude = Double(reviewedOriginLongitude),
              (-90...90).contains(latitude), (-180...180).contains(longitude),
              !reviewedOriginName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        do {
            try ReviewedCalendarOriginStore.save(.init(name: reviewedOriginName, displayAddress: nil, latitude: latitude, longitude: longitude), for: activity, in: modelContext)
            reviewedRouteCoordinator.didSaveOrigin()
        } catch { operationError = "Minder could not save that reviewed starting place. Nothing changed." }
    }

    private func calculateReviewedRoute(for activity: ActivityOccurrence) async {
        let origin = reviewedCalendarOrigins.compactMap { ReviewedCalendarOriginBinding(persistedReview: $0, for: activity) }.first
        let destination = reviewedCalendarDestinations.compactMap { ReviewedCalendarDestinationBinding(persistedReview: $0, for: activity) }.first
        let requestID = reviewedRouteRequestID.trimmingCharacters(in: .whitespacesAndNewlines)
        let readiness = trustedDayOfflineTransportRuntime?.openTransportLedger()?.snapshot(
            requestID: requestID,
            clock: TransportReadinessSystemClock()
        )
        await reviewedRouteCoordinator.calculate(activity: activity, origin: origin, destination: destination, readiness: readiness, networkAvailable: reviewedRouteReachability.isOnline, now: referenceNow)
    }

    private func selectTrustedDayView(_ id: DayViewID) {
        do {
            try trustedDayRuntime.selectDayView(id)
            refreshTrustedDayAppIntentAuthority()
        } catch {
            operationError = "Minder could not change this Day view. Calendar was not changed."
        }
    }

    private func inspectTrustedDaySources() {
        switch TrustedDayRecoveryRouter.inspectionDecision(in: trustedDayTrustPresentation) {
        case .inspectSources, .inspectSource:
            showsTrustedDaySourceInspection = true
        case let .staleOrUnavailable(message), let .unsupportedDayViewEdit(message):
            operationError = message
        case .readOnlyRefresh, .calendarSetup, .exactReview:
            operationError = "This source action is not available here. Calendar was not changed."
        }
    }

    private func handleTrustedDayRecovery(_ route: SourceRecoveryRoute) {
        switch TrustedDayRecoveryRouter.decision(for: route, in: trustedDayTrustPresentation) {
        case .readOnlyRefresh:
            Task {
                await calendarModel.refresh()
                synchronizeTrustedDayRuntimeFromCalendarReceipt()
            }
        case .calendarSetup:
            showsCalendarSetup = true
        case .inspectSource, .inspectSources:
            showsTrustedDaySourceInspection = true
        case .exactReview:
            operationError = "This exact review is not available here. Calendar was not changed."
        case let .unsupportedDayViewEdit(message), let .staleOrUnavailable(message):
            operationError = message
        }
    }

    private func presentCrossViewConflictReview(_ route: SourceRecoveryRoute) {
        guard let presentation = trustedDayTrustPresentation,
              case let .exactReview(authorizedRoute) = TrustedDayRecoveryRouter.decision(
                for: route,
                in: presentation
              ),
              authorizedRoute == route else {
            operationError = "This exact review is not available here. Calendar was not changed."
            return
        }

        let currentDisclosures = presentation.conflicts.filter {
            $0.freshness == .current && $0.reviewRoute == route
        }
        guard currentDisclosures.count == 1,
              case .ready = CrossViewConflictReviewResolver.resolve(
                presentation: presentation,
                visibleTarget: currentDisclosures[0].visibleTarget,
                requestedRoute: route
              ) else {
            operationError = "This exact review is not available here. Calendar was not changed."
            return
        }

        crossViewConflictReviewRequest = .init(
            visibleTarget: currentDisclosures[0].visibleTarget,
            requestedRoute: route
        )
    }

    private func handleCrossViewConflictReview(
        _ action: CrossViewConflictReviewResolver.Action,
        request: CrossViewConflictReviewRequest
    ) {
        guard let presentation = trustedDayTrustPresentation,
              case .ready = CrossViewConflictReviewResolver.resolve(
                presentation: presentation,
                visibleTarget: request.visibleTarget,
                requestedRoute: request.requestedRoute
              ) else {
            operationError = "This exact review is no longer available. Calendar was not changed."
            return
        }

        switch action {
        case .openAllSources:
            guard let allSourcesView = presentation.dayViews.first(where: { $0.kind == .builtInAllSources }) else {
                operationError = "All sources is not available for this review. Calendar was not changed."
                return
            }
            selectTrustedDayView(allSourcesView.id)
        case .keepSeparate:
            showsKeepSeparateConfirmation = true
        case .close:
            break
        }
    }

    /// This only consumes CalendarSetupModel's existing read receipt. The
    /// lifecycle owner mints authority from the release policy (ADR-0020) and
    /// an active, current selected-calendar refresh.
    @MainActor private func replaceTrustedDaySnapshotFromCurrentCalendarReceipt() {
        guard let refresh = calendarModel.lastCalendarRefresh else {
            trustedDayRuntime.clearSnapshot()
            TrustedDayAppIntentRuntime.shared.refreshAuthority()
            return
        }
        trustedDayRuntime.replace(with: .init(
            calendarRefresh: refresh,
            calendarAccess: calendarModel.accessState,
            selectedCalendarIDs: calendarModel.selectedCalendarIDs.sorted(),
            availableCalendars: calendarModel.availableCalendars,
            attentionRoles: calendarModel.calendarAttentionRoles,
            resolvedCalendarPresentationOccurrences: CalendarTrustedDayPresentationResolver.resolve(
                rawEventSnapshots: refresh.rawEventSnapshots,
                legacyOccurrences: activities,
                appearanceSnapshots: activityAppearances.map(ActivityAppearanceStore.snapshot(of:)),
                reviewedDestinations: reviewedCalendarDestinations.map(CalendarTrustedDayPresentationResolver.ReviewedDestination.init)
            ),
            minderActivities: minderActivities,
            relationships: [],
            readinessPlans: [],
            selectedDay: displayDate,
            now: referenceNow,
            calendar: .current,
            flags: trustedDayFeatureFlags,
            freshness: trustedDayCalendarLifecycleOwner.authority(
                refresh: refresh,
                access: calendarModel.accessState,
                lifecycle: calendarModel.trustedDayFreshnessLifecycle,
                selectedCalendarIDs: calendarModel.selectedCalendarIDs,
                now: referenceNow
            ),
            offlinePublication: offlinePublication(for: refresh),
            projectionID: UUID()
        ))
        refreshTrustedDayAppIntentAuthority()
    }

    /// Offline identity has its own review receipt. Calendar selection and a
    /// current refresh are insufficient: source/account identity must still
    /// match an explicit stored binding, and the complete payload composer must
    /// have all authority it needs. Until then the normal live Today view stays
    /// live while offline continuity honestly remains unavailable.
    private func offlinePublication(for refresh: CalendarRefresh) -> TrustedTodayOfflinePublication? {
        guard let runtime = trustedDayOfflineTransportRuntime,
              let expiresAt = trustedDayCalendarLifecycleOwner.authority(refresh: refresh, access: calendarModel.accessState, lifecycle: calendarModel.trustedDayFreshnessLifecycle, selectedCalendarIDs: calendarModel.selectedCalendarIDs, now: referenceNow).map(\.validUntil),
              let accountIDs = CalendarOfflineProvenanceComposer.accountIDs(refresh: refresh, availableCalendars: calendarModel.availableCalendars, selectedCalendarIDs: calendarModel.selectedCalendarIDs, store: calendarOfflineProvenance) else { return nil }
        return TrustedTodayOfflinePayloadComposer.available(runtime: runtime, accountIDs: accountIDs, expiresAt: expiresAt, allowsSave: offlineSaveRequested)
    }

    /// One observation path consumes the Calendar setup receipt after prepare,
    /// explicit refresh, and selection changes. It never overwrites the exact
    /// DEBUG pair. Failed policy or lifecycle validation clears the pair.
    private func synchronizeTrustedDayRuntimeFromCalendarReceipt() {
        if !usesTrustedDayDebugSeed {
            // A receipt carries the wall clock of its read; the reference clock
            // only advances every 30 seconds. Judged against a stale reference,
            // a new receipt reads as a future read, the freshness policy mints
            // nothing (ADR-0014), and the next tick expires snapshots without
            // re-evaluating receipts. Bring the reference forward first.
            refreshReferenceTime()
            replaceTrustedDaySnapshotFromCurrentCalendarReceipt()
        }
        refreshTrustedDayAppIntentAuthority()
    }

    /// The central Today owner triggers a refresh from the canonical persisted
    /// Day-view record. It supplies no flags, views, targets, or time.
    private func refreshTrustedDayAppIntentAuthority() {
        TrustedDayAppIntentRuntime.shared.refreshAuthority()
    }

    /// Consumes one exact, already-verified route. It never routes by a title,
    /// never changes a source, and uses the existing reversible Day-view
    /// selector for the only allowed local presentation change.
    private func consumeTrustedDayShortcutRoute() {
        guard let route = TrustedDayAppIntentRuntime.shared.takePendingRoute() else { return }
        switch route.request {
        case .openToday:
            let today = Calendar.current.startOfDay(for: .now)
            selectedDay = today
            visibleWeekAnchor = today
        case let .openNamedDayView(target):
            guard let current = trustedDayRuntime.snapshot?.dayViewStore.dayViews.first(where: { $0.id == target.id }),
                  current.name == target.name,
                  current.membership == target.membership,
                  current.createdAt == target.createdAt,
                  current.updatedAt == target.updatedAt,
                  current.contractVersion == target.contractVersion,
                  (try? TrustedDayContractValidator.validate(current)) != nil else {
                trustedDayShortcutMessage = TrustedDayAppIntentManualFallback.changedOrCollidingDayView.message
                return
            }
            selectTrustedDayView(current.id)
        case .returnToAllSources:
            if let snapshot = trustedDayRuntime.snapshot {
                guard let allSources = snapshot.dayViewStore.dayViews.first(where: {
                    $0.kind == .builtInAllSources && $0.id == DayViewStore.allSourcesViewID
                }), (try? TrustedDayContractValidator.validate(allSources)) != nil else {
                    trustedDayShortcutMessage = TrustedDayAppIntentManualFallback.missingSelectedDayView.message
                    return
                }
                selectTrustedDayView(allSources.id)
                guard trustedDayRuntime.snapshot?.dayViewStore.activeDayViewID == allSources.id else { return }
            } else {
                // Before the first current read Today is on its original path,
                // which already shows every selected calendar. Record the choice
                // so the pair that mounts next opens on All sources too.
                do {
                    try trustedDayRuntime.returnToAllSources()
                    refreshTrustedDayAppIntentAuthority()
                } catch {
                    operationError = "Minder could not change this Day view. Calendar was not changed."
                    return
                }
            }
        case .startReviewedDraft, .openNextExactReview, .showCurrentLeavePlan:
            trustedDayShortcutMessage = TrustedDayAppIntentManualFallback.unavailableNavigation.message
            return
        }
        trustedDayShortcutMessage = route.visibleReason
    }

    private var rightNowCard: some View {
        RightNowCard(
            // The section label already says Right Now and the timing line says
            // "Now · until …"; a third "Now" chip repeated both.
            status: "",
            emptyTitle: rightNowTitle,
            emptySummary: rightNowSummary,
            currentContent: makeRightNowContent(),
            emptyAccessibilityIdentifier: currentTodayItem == nil ? "right-now-clear" : nil,
            emptySummaryAccessibilityIdentifier: nil
        )
    }

    private func makeRightNowContent() -> AnyView? {
        guard let current = currentTodayItem else { return nil }

        // The physical build hit recursive SwiftUI generic metadata while expanding this
        // content inside ContentView.body. This intentional boundary keeps that expansion
        // out of the screen's root view while preserving the existing controls and labels.
        return AnyView(
            VStack(alignment: .leading, spacing: 16) {
                timelineItemHeader(
                    current,
                    titleFont: .system(.title, design: .rounded, weight: .bold),
                    timing: current.currentTimingDescription
                )
                timelineContextContent(for: current)
                savedDetailReviewPrompt(for: current)
                activityActionRow(current, includesHandoff: true)

                if !priorityTimeline.concurrent.isEmpty {
                    Divider().overlay(ink.opacity(0.08))
                    Text("Also happening now")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(ink.opacity(0.52))
                    ForEach(priorityTimeline.concurrent) { item in
                        compactTimelineRow(item)
                    }
                }
            }
        )
    }

    private var travelActivityStateKey: String? {
        travelActivity.map {
            "\($0.id.occurrenceKey)|\(Int($0.start.timeIntervalSince1970))|\($0.exactDestination?.fingerprintSource ?? "none")"
        }
    }

    private func keepReferenceTimeCurrent() async {
        guard !usesPilotFixtures else { return }
        while !Task.isCancelled {
            refreshReferenceTime()
            do {
                try await Task.sleep(for: .seconds(30))
            } catch {
                return
            }
        }
    }

    private func refreshReferenceTime(now: Date = .now) {
        // Named Trusted Day scenarios own one immutable day/now/calendar pair.
        // Replacing that clock after launch can unmount the exact projection
        // before a slow large-text UI traversal reaches it.
        guard !usesPilotFixtures, !usesTrustedDayDebugSeed else { return }
        let calendar = Calendar.current
        let wasShowingReferenceDay = calendar.isDate(selectedDay, inSameDayAs: referenceNow)
        let referenceDayChanged = !calendar.isDate(referenceNow, inSameDayAs: now)
        referenceNow = now
        trustedDayRuntime.clearSnapshotIfExpired(now: now)
        if wasShowingReferenceDay && referenceDayChanged {
            let today = calendar.startOfDay(for: now)
            visibleWeekAnchor = today
            selectDay(today)
        }
    }

    private func reconcileLeaveAlerts() async {
        guard !usesPilotFixtures, calendarModel.hasCompletedConnectedRefresh else { return }
        var canceledMessages: [String] = []
        var plansToRestoreAfterPersistenceFailure: [LeaveAlertPlan] = []

        for receipt in leaveAlertReceipts {
            let decision = LeaveAlertReconciler.decision(
                receipt: LeaveAlertReceiptSnapshot(receipt: receipt),
                selectedCalendarIDs: calendarModel.selectedCalendarIDs,
                unavailableCalendarIDs: calendarModel.unavailableCalendarIDs,
                refreshedInterval: calendarModel.lastRefreshInterval,
                activities: calendarModel.connectedActivities
            )
            guard case .cancel(let reason) = decision else { continue }

            if reason != .expired {
                plansToRestoreAfterPersistenceFailure.append(receipt.plan)
                let currentStart = calendarModel.connectedActivities
                    .first { $0.id.occurrenceKey == receipt.occurrenceKey }?.start
                if let message = LeaveAlertReconciliationCopy.message(
                    for: reason,
                    activityTitle: receipt.title,
                    previousStart: receipt.sourceStart,
                    currentStart: currentStart,
                    leaveBy: receipt.leaveBy
                ) {
                    canceledMessages.append(message)
                }
            }
            await leaveAlertScheduler.cancel(identifier: receipt.notificationIdentifier)
            modelContext.delete(receipt)
        }

        guard modelContext.hasChanges else { return }
        do {
            try modelContext.save()
            if let message = LeaveAlertReconciliationCopy.summarize(canceledMessages) {
                alertMessage = message
            }
        } catch {
            modelContext.rollback()
            guard !plansToRestoreAfterPersistenceFailure.isEmpty else {
                operationError = "Minder couldn’t remove its expired local leave-alert record. It will try again after the next Calendar refresh."
                return
            }
            var restoredEveryAlert = true
            for plan in plansToRestoreAfterPersistenceFailure {
                do {
                    try await leaveAlertScheduler.replace(with: plan)
                } catch {
                    restoredEveryAlert = false
                }
            }
            operationError = restoredEveryAlert
                ? "Minder couldn’t update its local leave-alert record. Your existing alert was kept; try again after refreshing Calendar."
                : "Minder couldn’t update its local leave-alert record, and its notification state may need attention. Open the activity to remove or recalculate the alert."
        }
    }

    private var rightNowTitle: String {
        if !priorityTimeline.isReferenceDay {
            if selectedDayIsEmpty { return "Nothing scheduled" }
            if priorityTimeline.activeItems.isEmpty && informationalTodayItems.isEmpty {
                return "Nothing else scheduled today"
            }
            return priorityTimeline.hasDrivingItems ? "Your day at a glance" : "Informational items at a glance"
        }
        if currentTodayItem != nil { return "Happening right now" }
        if nextTodayItem != nil { return "Nothing scheduled" }
        if !informationalTodayItems.isEmpty { return "Nothing driving your day right now" }
        if selectedDayIsEmpty { return "Nothing scheduled" }
        return "Nothing else scheduled today"
    }

    /// Answers `LeaveAlertForegroundVerifier`'s one question when a leave
    /// alert is about to present while Minder is already in the foreground:
    /// does the receipt still match the Calendar source. A stale match is
    /// canceled the same way `reconcileLeaveAlerts()` cancels one, and the
    /// specific reason replaces the banner instead of a misleading "Time to
    /// leave" that nothing between now and delivery could have corrected.
    private func verifyLeaveAlertShouldPresent(identifier: String) async -> Bool {
        guard let receipt = leaveAlertReceipts.first(where: { $0.notificationIdentifier == identifier }) else {
            return true
        }
        let currentStart = calendarModel.connectedActivities
            .first { $0.id.occurrenceKey == receipt.occurrenceKey }?.start
        let decision = LeaveAlertForegroundPresentation.decide(
            receipt: LeaveAlertReceiptSnapshot(receipt: receipt),
            selectedCalendarIDs: calendarModel.selectedCalendarIDs,
            unavailableCalendarIDs: calendarModel.unavailableCalendarIDs,
            refreshedInterval: calendarModel.lastRefreshInterval,
            activities: calendarModel.connectedActivities
        )
        guard case .suppress(let reason) = decision else { return true }

        await leaveAlertScheduler.cancel(identifier: receipt.notificationIdentifier)
        let message = LeaveAlertReconciliationCopy.message(
            for: reason,
            activityTitle: receipt.title,
            previousStart: receipt.sourceStart,
            currentStart: currentStart,
            leaveBy: receipt.leaveBy
        )
        modelContext.delete(receipt)
        try? modelContext.save()
        if let message {
            alertMessage = message
        }
        return false
    }

    private var rightNowSummary: String {
        if let currentTodayItem {
            return currentTodayItem.currentSummary
        }
        guard nextTodayItem == nil else { return "" }
        if !informationalTodayItems.isEmpty {
            return "Informational activities are still visible below."
        }
        return ""
    }

    @ViewBuilder
    private var upNextSection: some View {
        if let next = nextTodayItem {
            VStack(alignment: .leading, spacing: MinderLayout.standardSpacing) {
                MinderSectionHeader("Up Next")

                // Attention changes by swipe or VoiceOver action, the same as Later rows;
                // the card stays free of a visible attention button (PRD attention
                // contract: visible control, swipe, or VoiceOver; Up Next uses the last two).
                ActivitySwipeActionCard(
                    actions: attentionSwipeActions(for: next),
                    resetToken: attention(for: next).rawValue
                ) {
                VStack(alignment: .leading, spacing: 14) {
                    timelineItemHeader(
                        next,
                        titleFont: .system(.title3, design: .rounded, weight: .bold),
                        timing: next.startDescription(relativeTo: referenceNow)
                    )

                    timelineContextContent(for: next)
                    upNextTravelContent(for: next)
                    savedDetailReviewPrompt(for: next)
                    // One primary action on screen: when Right Now already offers Join or
                    // Directions, Up Next's handoff steps down to an outline button.
                    activityActionRow(
                        next,
                        includeAttention: false,
                        includesHandoff: true,
                        handoffIsSecondary: currentTodayItem.flatMap(primaryHandoff(for:)) != nil
                    )
                }
                .minderCard(.gold)
                .accessibilityElement(children: .contain)
                .accessibilityValue("State: \(attention(for: next).title). \(activityIdentityPhrase(next))")
                .accessibilityIdentifier("up-next-card")
                .accessibilityHint(supportsAttention(next) ? "Swipe left for attention actions" : "")
                }

            }
            .id("up-next-section")
        }
    }

    @ViewBuilder
    private var minderNoticesSection: some View {
        if !minderNotices.isEmpty {
            MinderNoticeShelf(
                notices: minderNotices,
                onOpen: openMinderNotice,
                onHide: hideMinderNotice,
                onMute: muteMinderNotice,
                onExplain: { explainedMinderNotice = $0 },
                onShowMore: { showsMinderNoticesList = true }
            )
        }
    }

    private var regularMinderNoticeRail: some View {
        ScrollView {
            MinderNoticeShelf(
                notices: minderNotices,
                onOpen: openMinderNotice,
                onHide: hideMinderNotice,
                onMute: muteMinderNotice,
                onExplain: { explainedMinderNotice = $0 },
                onShowMore: { showsMinderNoticesList = true }
            )
            .padding()
        }
        .background(Color.minderCanvas)
        .accessibilityIdentifier("minder-noticed-rail")
    }

    @ViewBuilder
    private var allDayActivities: some View {
        if !priorityTimeline.allDay.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                Text("All day")
                    .font(.headline)
                    .foregroundStyle(ink)
                ForEach(priorityTimeline.allDay) { item in
                    compactTimelineRow(item)
                }
            }
        }
    }

    @ViewBuilder
    private var laterActivities: some View {
        if !priorityTimeline.later.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                Text("Later")
                    .font(.system(.title2, design: .rounded, weight: .bold))
                    .foregroundStyle(ink)
                    .accessibilityIdentifier("later-heading")
                ForEach(priorityTimeline.later) { item in
                    compactTimelineRow(item)
                }
            }
        }
    }

    @ViewBuilder
    private var informationalActivities: some View {
        if !informationalTodayItems.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                Text("Informational")
                    .font(.system(.title2, design: .rounded, weight: .bold))
                    .foregroundStyle(ink)
                    .accessibilityIdentifier("informational-heading")
                Text("Visible for awareness. These never change Right Now, Up Next, the widget, or Minder notices.")
                    .font(.subheadline)
                    .foregroundStyle(ink.opacity(0.70))
                ForEach(informationalTodayItems) { item in
                    compactTimelineRow(item)
                }
            }
        }
    }

    @ViewBuilder
    private var hiddenTodayActivities: some View {
        if !hiddenTodayItems.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                Button {
                    showsHiddenToday.toggle()
                } label: {
                    HStack(spacing: 8) {
                        Text("Hidden today (\(hiddenTodayItems.count))")
                            .accessibilityIdentifier("hidden-today-heading")
                        Spacer(minLength: 0)
                        Image(systemName: showsHiddenToday ? "chevron.up" : "chevron.down")
                            .font(.subheadline.weight(.semibold))
                            .accessibilityHidden(true)
                    }
                    .padding(.horizontal, 14)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .frame(minHeight: 44)
                .background(Color.minderSurface, in: RoundedRectangle(cornerRadius: MinderLayout.controlCornerRadius))
                .overlay { RoundedRectangle(cornerRadius: MinderLayout.controlCornerRadius).stroke(Color.minderDivider, lineWidth: 1) }
                .accessibilityLabel("Hidden today, \(hiddenTodayItems.count) item\(hiddenTodayItems.count == 1 ? "" : "s")")
                .accessibilityValue(showsHiddenToday ? "Expanded" : "Collapsed")
                .accessibilityHint(showsHiddenToday ? "Collapses hidden activities" : "Shows hidden activities")
                .accessibilityIdentifier("hidden-today-disclosure")

                if showsHiddenToday {
                    VStack(alignment: .leading, spacing: 10) {
                        ForEach(hiddenTodayItems) { item in
                            hiddenTodayRow(item)
                        }
                    }
                    .padding(.top, 8)
                }
            }
            .font(.headline)
            .foregroundStyle(ink)
        }
    }

    private func hiddenTodayRow(_ item: TodayCardItem) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 10) {
                ActivityIdentityMark(emoji: item.emoji, date: item.sortDate, compact: true)
                    .background(item.color.color.opacity(0.14), in: RoundedRectangle(cornerRadius: 12))
                VStack(alignment: .leading, spacing: 3) {
                    Text(item.title)
                        .font(.headline)
                        .foregroundStyle(ink)
                    Text(item.compactTimingDescription)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(ink.opacity(0.72))
                }
                Spacer(minLength: 0)
            }
            .accessibilityElement(children: .combine)

            savedDetailReviewPrompt(for: item)

            HStack(spacing: 8) {
                Button("Restore", systemImage: "arrow.uturn.backward") {
                    changeAttention(for: item, to: .priority)
                }
                .buttonStyle(MinderPrimaryButtonStyle())
                .frame(minHeight: 44)
                .accessibilityHint("Returns this activity to Today’s priority lists")
                .accessibilityIdentifier("restore-hidden-\(item.accessibilityKey)")

                Button("Details", systemImage: "info.circle") {
                    openPlanningDetail(item)
                }
                .buttonStyle(MinderSecondaryButtonStyle())
                .frame(minHeight: 44)
                .accessibilityIdentifier("activity-details-\(item.accessibilityKey)")
            }
        }
        .padding(MinderLayout.standardSpacing)
        .background(Color.minderSurface, in: RoundedRectangle(cornerRadius: MinderLayout.cardCornerRadius))
        .overlay(alignment: .leading) {
            RoundedRectangle(cornerRadius: 3)
                .fill(stateAccentColor(for: item))
                .frame(width: 4)
                .padding(.vertical, 12)
                .accessibilityIdentifier("today-card-state-accent-\(attention(for: item).rawValue)")
        }
        .accessibilityElement(children: .contain)
        .accessibilityValue("State: \(attention(for: item).title). \(activityIdentityPhrase(item))")
        .accessibilityIdentifier("hidden-timeline-item-\(item.accessibilityKey)")
    }

    @ViewBuilder
    private var earlierActivities: some View {
        if !priorityTimeline.earlier.isEmpty {
            DisclosureGroup("Earlier") {
                VStack(spacing: 10) {
                    ForEach(priorityTimeline.earlier) { item in
                        compactTimelineRow(item)
                    }
                }
                .padding(.top, 8)
            }
            .font(.headline)
            .foregroundStyle(ink)
            .accessibilityIdentifier("earlier-activities")
        }
    }

    @ViewBuilder
    private var unscheduledActivities: some View {
        if !unscheduledMinderActivities.isEmpty {
            VStack(alignment: .leading, spacing: 14) {
                Text("Unscheduled")
                    .font(.system(.title2, design: .rounded, weight: .bold))
                    .foregroundStyle(ink)
                    .accessibilityIdentifier("unscheduled-section")
                ForEach(unscheduledMinderActivities) { activity in
                    minderActivityCard(activity)
                }
            }
        }
    }

    @ViewBuilder
    private var tasksSection: some View {
        if !minderTasks.isEmpty {
            VStack(alignment: .leading, spacing: 14) {
                MinderSectionHeader("Tasks", detail: "No date or time")
                    .accessibilityIdentifier("tasks-section")
                ForEach(minderTasks) { task in
                    minderActivityCard(task)
                }
            }
        }
    }

    @ViewBuilder
    private var needsReview: some View {
        if !standaloneReviewCandidates.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                Text("Needs review")
                    .font(.system(.title2, design: .rounded, weight: .bold))
                    .foregroundStyle(ink)
                    .accessibilityIdentifier("needs-review-section")

                ForEach(standaloneReviewCandidates) { candidate in
                    VStack(alignment: .leading, spacing: 6) {
                        Label(reviewHeading(for: candidate.reason), systemImage: "exclamationmark.triangle.fill")
                            .font(.headline)
                        Text(candidate.snapshot.sourceTitle ?? "Previously linked activity")
                            .font(.subheadline.weight(.semibold))
                        if let calendar = candidate.snapshot.sourceCalendarTitle {
                            Text(calendar)
                                .font(.caption)
                                .foregroundStyle(ink.opacity(0.70))
                        }
                        if let date = candidate.snapshot.occurrenceStart {
                            Text(date.formatted(date: .abbreviated, time: .shortened))
                                .font(.caption)
                                .foregroundStyle(ink.opacity(0.70))
                        }
                        let details = ImportedMinderDetailsDraft(
                            arrivalInstructions: candidate.snapshot.detailText,
                            people: candidate.snapshot.localPeople,
                            localNotes: candidate.snapshot.localNotes,
                            reminders: candidate.snapshot.localReminders,
                            tasks: candidate.snapshot.localTasks
                        ).normalized
                        if !details.arrivalInstructions.isEmpty {
                            LabeledContent("Arrival instructions", value: details.arrivalInstructions)
                        }
                        if !details.people.isEmpty {
                            LabeledContent("People", value: details.people.joined(separator: ", "))
                        }
                        if !details.localNotes.isEmpty {
                            LabeledContent("Notes", value: details.localNotes.joined(separator: "\n"))
                        }
                        if !details.reminders.isEmpty {
                            LabeledContent("Reminders", value: details.reminders.joined(separator: "\n"))
                        }
                        if !details.tasks.isEmpty {
                            LabeledContent("Related tasks", value: details.tasks.joined(separator: "\n"))
                        }
                        Text("This detail has not been attached to another event. Your family calendar stays unchanged.")
                            .font(.caption)
                            .foregroundStyle(ink.opacity(0.70))
                        Button("Review detail") {
                            selectedReviewCandidate = candidate
                        }
                        .font(.subheadline.weight(.bold))
                        .frame(minHeight: 44)
                        .accessibilityLabel("Review saved detail for \(candidate.snapshot.sourceTitle ?? "previously linked activity")")
                        .accessibilityIdentifier("review-unmatched-\(candidate.accessibilityKey)")
                    }
                    .padding(16)
                    .background(butter.opacity(0.34), in: RoundedRectangle(cornerRadius: 18))
                    .accessibilityIdentifier("needs-review-\(candidate.accessibilityKey)")
                }
            }
        }
    }

    @ViewBuilder
    private var savedNotes: some View {
        if !savedNoteSnapshots.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                Text("Saved notes")
                    .font(.system(.title2, design: .rounded, weight: .bold))
                    .foregroundStyle(ink)

                ForEach(savedNoteSnapshots) { note in
                    VStack(alignment: .leading, spacing: 6) {
                        Label("Kept as a Minder note", systemImage: "note.text")
                            .font(.headline)
                        Text(note.sourceTitle ?? "Previously linked activity")
                            .font(.subheadline.weight(.semibold))
                        if let date = note.occurrenceStart {
                            Text("Previously linked activity · \(date.formatted(date: .abbreviated, time: .shortened))")
                                .font(.caption)
                                .foregroundStyle(ink.opacity(0.70))
                        }
                        let details = ImportedMinderDetailsDraft(
                            arrivalInstructions: note.detailText,
                            people: note.localPeople,
                            localNotes: note.localNotes,
                            reminders: note.localReminders,
                            tasks: note.localTasks
                        ).normalized
                        if !details.arrivalInstructions.isEmpty {
                            LabeledContent("Arrival instructions", value: details.arrivalInstructions)
                        }
                        if !details.people.isEmpty {
                            LabeledContent("People", value: details.people.joined(separator: ", "))
                        }
                        if !details.localNotes.isEmpty {
                            LabeledContent("Notes", value: details.localNotes.joined(separator: "\n"))
                        }
                        if !details.reminders.isEmpty {
                            LabeledContent("Reminders", value: details.reminders.joined(separator: "\n"))
                        }
                        if !details.tasks.isEmpty {
                            LabeledContent("Related tasks", value: details.tasks.joined(separator: "\n"))
                        }
                        Text("Local to Minder · family calendar unchanged")
                            .font(.caption)
                            .foregroundStyle(ink.opacity(0.70))
                    }
                    .padding(16)
                    .background(lavender.opacity(0.10), in: RoundedRectangle(cornerRadius: 18))
                    .accessibilityIdentifier("saved-note-\(note.id)")
                }
            }
        }
    }

    private func reviewHeading(for reason: OverlayReviewReason) -> String {
        switch reason {
        case .missingOccurrence:
            "Saved detail can’t find its calendar activity"
        case .unavailableCalendar:
            "Saved detail’s calendar is unavailable"
        case .canceledOccurrence:
            "Saved detail is attached to a canceled activity"
        }
    }

    private func activityIdentityPhrase(_ item: TodayCardItem) -> String {
        if ActivityIdentityMark.showsEventDate(for: item.emoji) {
            return "Identity: \(item.sortDate.formatted(.dateTime.month(.wide).day()))"
        }
        return "Identity: \(item.emoji)"
    }

    private func timelineItemHeader(
        _ item: TodayCardItem,
        titleFont: Font,
        timing: String
    ) -> some View {
        HStack(alignment: .top, spacing: 12) {
            if !ActivityIdentityMark.showsEventDate(for: item.emoji) {
                ActivityIdentityMark(emoji: item.emoji, date: item.sortDate)
                    .background(item.color.color.opacity(0.14), in: RoundedRectangle(cornerRadius: 15))
            }

            VStack(alignment: .leading, spacing: 4) {
                Text(item.title)
                    .font(titleFont)
                    .foregroundStyle(ink)
                    .strikethrough(isComplete(item), color: ink.opacity(0.65))
                Text(timing)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(ink.opacity(0.72))
            }
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
        .accessibilityValue("State: \(attention(for: item).title). \(activityIdentityPhrase(item))")
        .accessibilityIdentifier(
            ActivityIdentityMark.showsEventDate(for: item.emoji) ? "activity-date-mark" : "activity-identity-mark"
        )
    }

    @ViewBuilder
    private func timelineContextContent(for item: TodayCardItem, showsProvenance: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 4) {
                if let people = item.peopleLabel {
                    Text(people)
                        .font(.subheadline)
                        .foregroundStyle(ink.opacity(0.70))
                }
                if let location = item.locationName {
                    Label(location, systemImage: "mappin.and.ellipse")
                        .font(.subheadline)
                        .foregroundStyle(ink.opacity(0.70))
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if showsProvenance {
                    Text(item.provenanceLabel)
                        .font(.subheadline)
                        .foregroundStyle(ink.opacity(0.70))
                }
                if todayPresentation.sourceCount(for: item) > 1 {
                    duplicateDisclosureButton(for: item)
                } else if todayPresentation.duplicateDisclosure(for: item) != nil {
                    duplicateDisclosureButton(for: item)
                }
        }
    }

    @ViewBuilder
    private func savedDetailReviewPrompt(for item: TodayCardItem) -> some View {
        if let candidate = reviewCandidate(for: item) {
            Button {
                selectedReviewCandidate = candidate
            } label: {
                VStack(alignment: .leading, spacing: 4) {
                    Label("Saved details need review", systemImage: "exclamationmark.triangle.fill")
                        .font(.subheadline.weight(.bold))
                    Text("Review before attaching them to this Calendar item.")
                        .font(.caption)
                }
                .foregroundStyle(ink)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(12)
                .background(butter.opacity(0.34), in: RoundedRectangle(cornerRadius: 14))
            }
            .buttonStyle(.plain)
            .frame(minHeight: 44)
            .accessibilityHint("Opens the saved Minder details and the possible Calendar match for explicit review")
            .accessibilityIdentifier("review-possible-match-\(candidate.accessibilityKey)")
        }
    }

    @ViewBuilder
    private func upNextTravelContent(for item: TodayCardItem) -> some View {
        if shouldShowTravelGuidance(for: item),
           let activity = todayPresentation.travelGuidanceActivity(for: item),
           hasRoutablePlace(activity) {
            VStack(alignment: .leading, spacing: 0) {
                TravelGuidanceView(
                    travelModel: travelModel,
                    activity: activity,
                    foregroundColor: ink,
                    onChooseMapPlace: activity.locationName?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false ? {
                        reviewedDestinationActivity = activity
                    } : nil,
                    showsDestinationRepair: activity.locationName?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == true
                )
            }
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("up-next-travel-guidance")
                .id(activity.id.occurrenceKey)
        } else {
            upNextTravelFallbackContent(for: item)
        }
    }

    /// Travel time only for a place Maps can route to: a chosen map place, or a location
    /// with a street address. A meeting room such as "Austin-8-Armadillo (824)" is not
    /// one (Nino, 2026-09-23). Choose map place stays in Details for those.
    private func hasRoutablePlace(_ activity: ActivityOccurrence) -> Bool {
        activity.exactDestination != nil
            || CalendarLocationHandoffResolver.recognizedAddress(in: activity.locationName) != nil
    }

    private func shouldShowTravelGuidance(for item: TodayCardItem) -> Bool {
        !TodayTravelDuplicateResolver.isDetectedTravel(item)
            || TodayTravelDuplicateResolver.requiresAirportReadiness(item)
    }

    @ViewBuilder
    private func duplicateDisclosureButton(for item: TodayCardItem) -> some View {
        if let disclosure = todayPresentation.duplicateDisclosure(for: item) {
            let isCombined = todayPresentation.matchingRecordCount(for: item) > 1
            Button {
                selectedDuplicateDisclosure = disclosure
            } label: {
                Label(
                    isCombined
                        ? "Combined from \(disclosure.matchingRecordCount) matching records"
                        : "Shown separately from \(disclosure.matchingRecordCount) matching records",
                    systemImage: "square.stack.3d.up"
                )
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.minderViolet)
            }
            .buttonStyle(.plain)
            .frame(minHeight: MinderLayout.minimumControlHeight, alignment: .leading)
            .accessibilityHint("Names each source and lets you change how these records are shown")
            .accessibilityIdentifier("today-duplicate-disclosure-\(item.accessibilityKey)")
        }
    }

    @ViewBuilder
    private func upNextTravelFallbackContent(for item: TodayCardItem) -> some View {
        switch item {
        case .calendar:
            EmptyView()

        case .minder(let activity):
            if activity.locationName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Label("Add a location to prepare directions", systemImage: "mappin.slash")
                        .font(.subheadline.weight(.semibold))
                    Button("Add location") {
                        presentActivityEditor(.edit(activity))
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.large)
                }
            } else {
                Label(
                    "Travel time is not available for this Minder location yet.",
                    systemImage: "car"
                )
                .font(.subheadline)
                .foregroundStyle(ink.opacity(0.70))
            }

        case .trip(let segment):
            Label(
                "Trip details are ready in Minder.",
                systemImage: "airplane"
            )
            .font(.subheadline)
            .foregroundStyle(ink.opacity(0.70))
            .accessibilityLabel("\(segment.accessibilitySummary) Trip details are ready in Minder.")
        case .importedTask:
            Label("This imported task is available in Source status.", systemImage: "doc.text.magnifyingglass")
                .font(.subheadline)
                .foregroundStyle(ink.opacity(0.70))
        }
    }

    /// A card's actions: the one handoff that matters (Up Next only), completion for a
    /// Minder activity that has it, then Details and attention as icons at the trailing
    /// edge. The icons replaced two full-width rows (\"Details\", \"Attention: Priority\")
    /// to give the card's facts the space (Nino, 2026-09-23; nitpick audit 2026-09-05).
    private func activityActionRow(
        _ item: TodayCardItem,
        includeAttention: Bool = true,
        includesHandoff: Bool = false,
        handoffIsSecondary: Bool = false
    ) -> AnyView {
        let handoff = includesHandoff ? primaryHandoff(for: item) : nil
        if dynamicTypeSize >= .xxxLarge {
            return AnyView(
                VStack(spacing: 8) {
                    if let handoff { handoffButton(handoff, for: item, secondary: handoffIsSecondary) }
                    if case .minder = item { completionToggle(item) }
                    HStack(spacing: 4) {
                        Spacer(minLength: 0)
                        cardIconActions(item, includeAttention: includeAttention)
                    }
                }
            )
        } else {
            return AnyView(
                HStack(spacing: 8) {
                    if let handoff { handoffButton(handoff, for: item, secondary: handoffIsSecondary) }
                    if case .minder = item { completionToggle(item) }
                    Spacer(minLength: 0)
                    cardIconActions(item, includeAttention: includeAttention)
                }
            )
        }
    }

    private func cardIconActions(_ item: TodayCardItem, includeAttention: Bool = true) -> some View {
        HStack(spacing: 4) {
            detailsIconButton(item)
            if includeAttention {
                supportedAttentionControl(for: item)
            }
            activityManagementButton(for: item, compact: true)
        }
        .fixedSize()
    }

    private func detailsIconButton(_ item: TodayCardItem) -> some View {
        let showsSelectedDetail = planningLayout == .regular && selectedDetailItem?.id == item.id
        let isTrip: Bool = { if case .trip = item { return true } else { return false } }()
        let isImportedTask: Bool = { if case .importedTask = item { return true } else { return false } }()
        let title = isImportedTask ? "Source status" : (showsSelectedDetail ? "Hide details" : (isTrip ? "Trip details" : "Details"))
        let icon = isImportedTask ? "doc.text.magnifyingglass" : (showsSelectedDetail ? "xmark.circle.fill" : "info.circle")
        return Button {
            if isImportedTask {
                showsTrustedDaySourceInspection = true
            } else if showsSelectedDetail {
                selectedDetailItem = nil
            } else {
                openPlanningDetail(item)
            }
        } label: {
            Label(title, systemImage: icon)
                .labelStyle(.iconOnly)
                .frame(minWidth: MinderLayout.minimumControlHeight, minHeight: MinderLayout.minimumControlHeight)
        }
        .buttonStyle(MinderCompactIconButtonStyle())
        .accessibilityLabel(
            isImportedTask ? "Inspect source status for \(item.title)"
                : showsSelectedDetail ? "Hide details for \(item.title)"
                : isTrip ? "Open Trip details for \(item.title)" : "Open details for \(item.title)"
        )
        .accessibilityValue(showsSelectedDetail ? "Shown beside Today" : "")
        .accessibilityAddTraits(showsSelectedDetail ? .isSelected : [])
        .accessibilityIdentifier(isTrip ? "trip-details-\(item.accessibilityKey)" : "activity-details-\(item.accessibilityKey)")
    }

    /// Up Next's one handoff: Join while a meeting link exists and the occurrence hasn't
    /// ended, otherwise Directions for a street address or chosen map place, otherwise none.
    private func primaryHandoff(for item: TodayCardItem) -> CalendarLocationHandoff? {
        switch item {
        case .calendar(let activity):
            if activity.end > referenceNow,
               let join = CalendarLocationHandoffResolver.joinHandoff(
                   sourceURL: activity.sourceURL,
                   locationName: activity.locationName,
                   conferenceURL: activity.conferenceURL
               ) {
                return join
            }
            if case .directions = CalendarLocationHandoffResolver.locationHandoff(
                locationName: activity.locationName,
                exactDestination: activity.exactDestination
            ) {
                return CalendarLocationHandoffResolver.locationHandoff(
                    locationName: activity.locationName,
                    exactDestination: activity.exactDestination
                )
            }
            return nil
        case .minder(let activity):
            if case .directions(let url) = CalendarLocationHandoffResolver.locationHandoff(
                locationName: activity.locationName,
                exactDestination: nil
            ) {
                return .directions(url)
            }
            return nil
        case .trip, .importedTask:
            return nil
        }
    }

    @ViewBuilder
    private func handoffButton(_ handoff: CalendarLocationHandoff, for item: TodayCardItem, secondary: Bool = false) -> some View {
        if secondary {
            handoffButtonBase(handoff, for: item).buttonStyle(MinderSecondaryButtonStyle())
        } else {
            handoffButtonBase(handoff, for: item).buttonStyle(MinderPrimaryButtonStyle())
        }
    }

    private func handoffButtonBase(_ handoff: CalendarLocationHandoff, for item: TodayCardItem) -> some View {
        let isJoin: Bool = { if case .join = handoff { return true } else { return false } }()
        return Button {
            openURL(handoff.url)
        } label: {
            Label(isJoin ? "Join" : "Directions", systemImage: isJoin ? "video.fill" : "car.fill")
                .fixedSize(horizontal: true, vertical: false)
                .frame(minHeight: MinderLayout.minimumControlHeight)
        }
        .accessibilityLabel(isJoin ? "Join \(item.title)" : "Directions to \(item.title)")
        .accessibilityHint(handoff.accessibilityHint)
        .accessibilityIdentifier("up-next-\(isJoin ? "join" : "directions")-\(item.accessibilityKey)")
    }

    @ViewBuilder
    private func supportedAttentionControl(for item: TodayCardItem) -> some View {
        if supportsAttention(item) {
            attentionControl(for: item)
        }
    }

    private func supportsAttention(_ item: TodayCardItem) -> Bool {
        switch item {
        case .minder(let activity):
            activity.scheduleKind.requiresSchedule
        case .calendar, .trip:
            true
        case .importedTask:
            false
        }
    }

    private func attentionAction(for item: TodayCardItem) -> ((ActivityAttention) -> Void)? {
        guard supportsAttention(item) else { return nil }
        return { value in changeAttention(for: item, to: value) }
    }

    @ViewBuilder
    private func activityManagementButton(for item: TodayCardItem, compact: Bool) -> some View {
        switch item {
        case .calendar:
            EmptyView()
        case .minder(let activity):
            minderActivityOptions(activity, compact: compact)
        case .trip:
            EmptyView()
        case .importedTask:
            EmptyView()
        }
    }

    private func completionToggle(_ item: TodayCardItem) -> some View {
        Group {
            if isComplete(item) {
                Button {
                    toggleCompletion(for: item)
                } label: {
                    Label("Mark not done", systemImage: "checkmark.circle.fill")
                        .fixedSize(horizontal: dynamicTypeSize < .xxxLarge, vertical: false)
                        .frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(MinderSecondaryButtonStyle())
            } else {
                Button {
                    toggleCompletion(for: item)
                } label: {
                    Label("Mark done", systemImage: "circle")
                        .fixedSize(horizontal: dynamicTypeSize < .xxxLarge, vertical: false)
                        .frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(MinderPrimaryButtonStyle())
            }
        }
        .accessibilityValue(isComplete(item) ? "Completed" : "Not completed")
        .accessibilityHint(
            isComplete(item)
                ? "Moves this item back to not completed."
                : "Marks this item completed."
        )
        .accessibilityIdentifier("activity-completion-\(item.accessibilityKey)")
    }

    @ViewBuilder
    private func minderActivityOptions(_ activity: MinderActivity, compact: Bool) -> some View {
        let isTask = activity.scheduleKind == .task
        let menu = Menu {
            Button(isTask ? "Duplicate task" : "Duplicate activity") {
                duplicateMinderActivity(activity)
            }
            Button(isTask ? "Delete task" : "Delete activity", role: .destructive) {
                minderRemovalCandidate = activity
            }
        } label: {
            if compact {
                Label(isTask ? "Manage task" : "Manage activity", systemImage: "ellipsis.circle")
                    .labelStyle(.iconOnly)
                    .frame(minHeight: MinderLayout.minimumControlHeight)
            } else {
                Label(isTask ? "Manage task" : "Manage activity", systemImage: "ellipsis.circle")
                    .frame(maxWidth: .infinity, minHeight: MinderLayout.minimumControlHeight)
            }
        }
        .accessibilityLabel("Manage \(isTask ? "task" : "activity") \(activity.title)")
        .accessibilityIdentifier("activity-options-\(activity.id.uuidString)")

        if compact {
            menu.buttonStyle(MinderCompactIconButtonStyle())
        } else {
            menu
                .buttonStyle(FamilyActionButtonStyle(background: Color.minderSurface, foreground: .minderViolet))
        }
    }

    private func attentionControl(for item: TodayCardItem) -> some View {
        let currentValue = attention(for: item)
        return Menu {
            // The header names what the star sets; each option says what it does,
            // since a lone star icon can read as "favorite".
            Section("On Today") {
                ForEach(ActivityAttention.allCases, id: \.self) { choice in
                    Button {
                        changeAttention(for: item, to: choice)
                    } label: {
                        if choice == currentValue {
                            // A Label whose title holds two Texts drops the second in a
                            // menu; a Label plus a sibling Text keeps the subtitle.
                            Label(choice.title, systemImage: "checkmark")
                            Text(attentionSummary(choice))
                        } else {
                            Text(choice.title)
                            Text(attentionSummary(choice))
                        }
                    }
                    .accessibilityLabel("Set attention to \(choice.title)")
                    .accessibilityHint(attentionSummary(choice))
                    .accessibilityIdentifier("activity-attention-choice-\(choice.rawValue)")
                }
            }
        } label: {
            // Icon only: the card's left accent bar already shows the state, and swipe
            // changes it. The glyph is the current state's own symbol.
            Label(currentValue.title, systemImage: currentValue.systemImage)
                .labelStyle(.iconOnly)
                .frame(minWidth: MinderLayout.minimumControlHeight, minHeight: MinderLayout.minimumControlHeight)
        }
        .menuIndicator(.hidden)
        .buttonStyle(MinderCompactIconButtonStyle())
        .accessibilityLabel("Attention for \(item.title): \(currentValue.title)")
        .accessibilityHint("Choose Priority, Informational, or Hidden today")
        .accessibilityIdentifier("activity-attention-\(item.accessibilityKey)")
    }

    private func compactTimelineRow(_ item: TodayCardItem) -> some View {
        ActivitySwipeActionCard(
            actions: attentionSwipeActions(for: item),
            resetToken: attention(for: item).rawValue
        ) {
            VStack(alignment: .leading, spacing: 8) {
                // What, when, where. Where it came from, and every control the old inline
                // expander held, live in Details (Nino, 2026-09-23).
                HStack(alignment: .top, spacing: 10) {
                    if !ActivityIdentityMark.showsEventDate(for: item.emoji) {
                        ActivityIdentityMark(emoji: item.emoji, date: item.sortDate, compact: true)
                            .background(item.color.color.opacity(0.14), in: RoundedRectangle(cornerRadius: 12))
                    }
                    VStack(alignment: .leading, spacing: 3) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(item.title)
                                .font(.headline)
                                .foregroundStyle(ink)
                                .strikethrough(isComplete(item), color: ink.opacity(0.65))
                            Text(item.compactTimingDescription)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(ink.opacity(0.72))
                            if let location = item.locationName {
                                Text(location)
                                    .font(.subheadline)
                                    .foregroundStyle(ink.opacity(0.70))
                                    .lineLimit(1)
                            }
                        }
                        .accessibilityElement(children: .combine)
                        // Outside the combined text so VoiceOver reaches it as its own button.
                        duplicateDisclosureButton(for: item)
                    }
                    Spacer(minLength: 0)
                    cardIconActions(item)
                }
                savedDetailReviewPrompt(for: item)
                if case .minder = item {
                    completionToggle(item)
                }
            }
            .font(.subheadline.weight(.semibold))
            .minderCard(.quiet)
            .overlay(alignment: .leading) {
                RoundedRectangle(cornerRadius: 3)
                    .fill(stateAccentColor(for: item))
                    .frame(width: 4)
                    .padding(.vertical, 12)
                    .accessibilityIdentifier("today-card-state-accent-\(attention(for: item).rawValue)")
            }
            .accessibilityElement(children: .contain)
            .accessibilityValue("State: \(attention(for: item).title). \(activityIdentityPhrase(item))")
            .accessibilityIdentifier("timeline-item-\(item.accessibilityKey)")
            .accessibilityHint("Swipe left for attention actions")
        }
    }

    private func attentionSwipeActions(for item: TodayCardItem) -> [ActivitySwipeActionChoice] {
        guard supportsAttention(item) else { return [] }
        return ActivityAttention.allCases
            .filter { $0 != attention(for: item) }
            .map { choice in
                ActivitySwipeActionChoice(
                    id: choice.rawValue,
                    title: swipeTitle(choice),
                    systemImage: swipeSystemImage(choice),
                    tint: swipeTint(choice),
                    accessibilityIdentifier: "swipe-attention-\(choice.rawValue)-\(item.accessibilityKey)",
                    perform: { changeAttention(for: item, to: choice) }
                )
            }
    }

    private func swipeTitle(_ attention: ActivityAttention) -> String {
        switch attention {
        case .priority: "Priority"
        case .informational: "Informational"
        case .hiddenToday: "Hide"
        }
    }

    private func swipeSystemImage(_ attention: ActivityAttention) -> String {
        attention.systemImage
    }

    private func swipeTint(_ attention: ActivityAttention) -> Color {
        switch attention {
        case .priority: lavender
        case .informational: .minderGold
        case .hiddenToday: .minderSecondaryInk
        }
    }

    /// State gets the card's only broad color treatment. The activity's saved
    /// color remains on the compact icon tile, where it supports recognition
    /// without competing with attention or timing.
    private func stateAccentColor(for item: TodayCardItem) -> Color {
        swipeTint(attention(for: item))
    }

    private func calendarPackingItems(for activity: ActivityOccurrence) -> [String] {
        activity.packingItems + (overlay(for: activity)?.localPackingItems ?? []).filter {
            !activity.packingItems.contains($0)
        }
    }

    private func calendarNotesDisclosure(_ activity: ActivityOccurrence) -> some View {
        DisclosureGroup("Notes & reminders") {
            VStack(alignment: .leading, spacing: 8) {
                ForEach(activity.notes, id: \.self) { note in
                    Label(note, systemImage: "pin.fill")
                }
            }
            .font(.subheadline)
            .foregroundStyle(ink.opacity(0.70))
            .padding(.top, 8)
        }
        .font(.subheadline.weight(.semibold))
    }

    private func minderNotesDisclosure(_ activity: MinderActivity) -> some View {
        DisclosureGroup("Notes, reminders & tasks") {
            VStack(alignment: .leading, spacing: 8) {
                ForEach(activity.notes, id: \.self) { note in
                    Label(note, systemImage: "note.text")
                }
                ForEach(activity.reminders, id: \.self) { reminder in
                    Label(reminder, systemImage: "bell")
                }
                ForEach(activity.tasks, id: \.self) { task in
                    Label(task, systemImage: "checkmark.circle")
                }
            }
            .font(.subheadline)
            .foregroundStyle(ink.opacity(0.70))
            .padding(.top, 8)
        }
        .font(.subheadline.weight(.semibold))
    }

    private func activityCard(_ activity: ActivityOccurrence) -> some View {
        VStack(alignment: .leading, spacing: 13) {
            HStack(alignment: .top, spacing: 12) {
                Text(activity.emoji)
                    .font(.title2)
                    .frame(width: 48, height: 48)
                    .background(activity.color.color.opacity(0.14), in: RoundedRectangle(cornerRadius: 15))

                VStack(alignment: .leading, spacing: 4) {
                    Text(activity.title)
                        .font(.headline)
                        .foregroundStyle(ink)
                    Text(activityTimingLabel(activity))
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(ink.opacity(0.72))
                    if let location = activity.locationName {
                        Label(location, systemImage: "mappin.and.ellipse")
                            .font(.subheadline)
                            .foregroundStyle(ink.opacity(0.70))
                            .lineLimit(2)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    if let source = activity.sourceCalendarTitle {
                        Text("From \(source) · read-only")
                            .font(.subheadline)
                            .foregroundStyle(ink.opacity(0.70))
                    }
                }
                Spacer()
            }

            let details = localDetails(for: activity)
            let hasMinderDetails = !details.isEmpty
            if hasMinderDetails {
                VStack(alignment: .leading, spacing: 4) {
                    Label("Saved in Minder", systemImage: "checkmark.shield.fill")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(sage)
                    if !details.arrivalInstructions.isEmpty {
                        Text(details.arrivalInstructions)
                            .font(.subheadline)
                            .foregroundStyle(ink)
                    }
                    if !details.people.isEmpty { Text("People: \(details.people.joined(separator: ", "))") }
                    if !details.localNotes.isEmpty { Text("Notes: \(details.localNotes.joined(separator: " · "))") }
                    if !details.reminders.isEmpty { Text("Reminders: \(details.reminders.joined(separator: " · "))") }
                    if !details.tasks.isEmpty { Text("Related tasks: \(details.tasks.joined(separator: " · "))") }
                }
                .accessibilityElement(children: .combine)
            }

            Button {
                selectedActivity = activity
            } label: {
                Label(
                    hasMinderDetails ? "Edit Minder details" : "Add Minder details",
                    systemImage: "square.and.pencil"
                )
                .frame(maxWidth: .infinity, minHeight: 44)
            }
            .buttonStyle(FamilyActionButtonStyle(background: lavender.opacity(0.14), foreground: ink))
            .accessibilityIdentifier("minder-details-\(activityAccessibilityKey(activity))")

            Button {
                selectedAppearanceActivity = activity
            } label: {
                Label("Appearance", systemImage: "paintpalette")
                    .frame(maxWidth: .infinity, minHeight: 44)
            }
            .buttonStyle(FamilyActionButtonStyle(background: Color.white.opacity(0.66), foreground: ink))
            .accessibilityLabel("Change appearance for \(activity.title)")
            .accessibilityIdentifier("choose-activity-appearance-\(activityAccessibilityKey(activity))")

            if hasMinderDetails {
                Button(role: .destructive) {
                    removalCandidate = activity
                } label: {
                    Label("Remove details", systemImage: "trash")
                        .frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(FamilyActionButtonStyle(background: Color.red.opacity(0.10), foreground: .red))
                .accessibilityLabel("Remove Minder details for \(activity.title) on \(activity.start.formatted(date: .abbreviated, time: .shortened))")
                .accessibilityIdentifier("remove-minder-detail-\(activityAccessibilityKey(activity))")
            }

            DisclosureGroup("Things to bring") {
                VStack(spacing: 0) {
                    ForEach(calendarPackingItems(for: activity), id: \.self) { item in
                        packingToggle(item, for: activity)
                    }
                }
                .padding(.top, 6)
            }
            .font(.subheadline.weight(.semibold))

            DisclosureGroup("View notes & reminders") {
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(activity.notes, id: \.self) { note in
                        Label(note, systemImage: "pin.fill")
                    }
                }
                .font(.subheadline)
                .foregroundStyle(ink.opacity(0.70))
                .padding(.top, 8)
            }
            .font(.subheadline.weight(.semibold))
        }
        .minderCard(.quiet)
        .overlay(alignment: .leading) {
            RoundedRectangle(cornerRadius: 3)
                .fill(stateAccentColor(for: .calendar(activity)))
                .frame(width: 4)
                .padding(.vertical, 14)
                .accessibilityIdentifier("today-card-state-accent-\(attention(for: .calendar(activity)).rawValue)")
        }
        .accessibilityValue("State: \(attention(for: .calendar(activity)).title). Identity: \(activity.emoji)")
    }

    private func minderActivityCard(_ activity: MinderActivity) -> some View {
        VStack(alignment: .leading, spacing: 13) {
            HStack(alignment: .top, spacing: 12) {
                Text(activity.emoji)
                    .font(.title2)
                    .frame(width: 48, height: 48)
                    .background(activity.color.color.opacity(0.14), in: RoundedRectangle(cornerRadius: 15))

                VStack(alignment: .leading, spacing: 4) {
                    Text(activity.title)
                        .font(.headline)
                        .foregroundStyle(ink)
                        .strikethrough(activity.isComplete, color: ink.opacity(0.65))
                    Text(minderActivityTimingLabel(activity))
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(ink.opacity(0.72))
                    if !activity.locationName.isEmpty {
                        Label(activity.locationName, systemImage: "mappin.and.ellipse")
                            .font(.subheadline)
                            .foregroundStyle(ink.opacity(0.70))
                            .lineLimit(2)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Text("In Minder · editable")
                        .font(.subheadline)
                        .foregroundStyle(ink.opacity(0.70))
                }
                Spacer()
            }

            activityActionRow(.minder(activity))

            if let sourceAction = TravelIntakePresentation.savedSourceAction(in: activity.notes) {
                Link(destination: sourceAction.url) {
                    Label(sourceLinkTitle(for: sourceAction.url), systemImage: "arrow.up.right")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Color.minderViolet)
                        .frame(
                            maxWidth: .infinity,
                            minHeight: MinderLayout.minimumControlHeight,
                            alignment: .leading
                        )
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(sourceLinkTitle(for: sourceAction.url))
                .accessibilityHint("Opens the saved travel source outside Minder")
                .accessibilityIdentifier("minder-activity-open-source")
            }

            if !activity.packingItems.isEmpty {
                DisclosureGroup("Things to bring") {
                    VStack(alignment: .leading, spacing: 8) {
                        ForEach(activity.packingItems, id: \.self) { item in
                            packingToggle(item, for: activity)
                        }
                    }
                    .padding(.top, 6)
                }
                .font(.subheadline.weight(.semibold))
            }

            let details = activity.notes + activity.reminders + activity.tasks
            if !details.isEmpty {
                DisclosureGroup("View notes & reminders") {
                    VStack(alignment: .leading, spacing: 8) {
                        ForEach(details, id: \.self) { detail in
                            Label(detail, systemImage: "pin.fill")
                        }
                    }
                    .font(.subheadline)
                    .foregroundStyle(ink.opacity(0.70))
                    .padding(.top, 8)
                }
                .font(.subheadline.weight(.semibold))
            }
        }
        .minderCard(.quiet)
        .overlay(alignment: .leading) {
            RoundedRectangle(cornerRadius: 3)
                .fill(stateAccentColor(for: .minder(activity)))
                .frame(width: 4)
                .padding(.vertical, 14)
                .accessibilityIdentifier("today-card-state-accent-\(activity.attention.rawValue)")
        }
        .accessibilityValue("State: \(activity.attention.title). Identity: \(activity.emoji)")
        .accessibilityIdentifier("minder-activity-\(activity.id.uuidString)")
    }

    private func minderActivityTimingLabel(_ activity: MinderActivity) -> String {
        if activity.scheduleKind == .task { return activity.isComplete ? "Completed task" : "Task · no time" }
        guard activity.scheduleKind.requiresSchedule, let start = activity.start else { return "Unscheduled" }
        if activity.scheduleKind == .allDay { return "All day" }
        let time = start.formatted(date: .omitted, time: .shortened)
        return activity.people.isEmpty ? time : "\(time) · \(activity.people.joined(separator: ", "))"
    }

    private func duplicateMinderActivity(_ activity: MinderActivity) {
        do {
            let copy = try MinderActivityStore.duplicate(activity, in: modelContext)
            minderActivityMessage = "\(copy.title) duplicated in Minder."
        } catch {
            operationError = activity.scheduleKind == .task
                ? "Minder could not duplicate this task. Try again."
                : "Minder could not duplicate this activity. Try again."
        }
    }

    private func removeMinderActivity(_ activity: MinderActivity) {
        do {
            removedMinderActivity = try MinderActivityStore.remove(activity, in: modelContext)
            minderRemovalCandidate = nil
            minderActivityMessage = activity.scheduleKind == .task
                ? "Task deleted from Minder."
                : "Activity deleted from Minder."
        } catch {
            minderRemovalCandidate = nil
            operationError = activity.scheduleKind == .task
                ? "Minder could not remove this task. Try again."
                : "Minder could not remove this activity. Try again."
        }
    }

    private func restoreRemovedMinderActivity() {
        guard let snapshot = removedMinderActivity else { return }
        do {
            try MinderActivityStore.restore(snapshot, in: modelContext)
            removedMinderActivity = nil
            minderActivityMessage = snapshot.draft.scheduleKind == .task
                ? "Task restored in Minder."
                : "Activity restored in Minder."
        } catch {
            operationError = snapshot.draft.scheduleKind == .task
                ? "Minder could not restore this task. Try again."
                : "Minder could not restore this activity. Try again."
        }
    }

    private func supportCard(title: String, icon: String, text: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Image(systemName: icon)
                .foregroundStyle(lavender)
            Text(title)
                .font(.headline)
                .foregroundStyle(ink)
            Text(text)
                .font(.caption)
                .foregroundStyle(ink.opacity(0.60))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .minderCard(.quiet)
    }

    private func activityTimingLabel(_ activity: ActivityOccurrence) -> String {
        let time = activity.start.formatted(date: .omitted, time: .shortened)
        return activity.childName == "Unassigned" ? time : "\(time) · \(activity.childName)"
    }

    private func activityAccessibilityKey(_ activity: ActivityOccurrence) -> String {
        let occurrenceSeconds = Int64(activity.id.occurrenceStart.timeIntervalSince1970.rounded())
        return "\(activity.id.sourceEventIdentifier)-\(occurrenceSeconds)"
    }

    private func sourceLinkTitle(for url: URL) -> String {
        guard let host = url.host?.trimmingCharacters(in: .whitespacesAndNewlines), !host.isEmpty else {
            return "Open original source"
        }
        return "Open \(host.hasPrefix("www.") ? String(host.dropFirst(4)) : host)"
    }

    private func packingToggle(_ item: String, for activity: ActivityOccurrence) -> some View {
        let isPacked = overlay(for: activity)?.packedItems.contains(item) == true
        return Button {
            togglePacking(item, for: activity)
        } label: {
            Label(isPacked ? "Packed: \(item)" : "Not packed: \(item)", systemImage: isPacked ? "checkmark.circle.fill" : "circle")
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        }
        .buttonStyle(FamilyActionButtonStyle(
            background: isPacked ? sage.opacity(0.20) : Color.white.opacity(0.66),
            foreground: ink
        ))
        .accessibilityLabel("\(item) packing")
        .accessibilityValue(isPacked ? "Packed" : "Not packed")
        .accessibilityAddTraits(isPacked ? .isSelected : [])
        .accessibilityIdentifier("packing-calendar-\(activityAccessibilityKey(activity))-\(item)")
    }

    private func packingToggle(_ item: String, for activity: MinderActivity) -> some View {
        let isPacked = activity.packedItemNames.contains(item)
        return Button {
            togglePacking(item, for: activity)
        } label: {
            Label(isPacked ? "Packed: \(item)" : "Not packed: \(item)", systemImage: isPacked ? "checkmark.circle.fill" : "circle")
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        }
        .buttonStyle(FamilyActionButtonStyle(
            background: isPacked ? sage.opacity(0.20) : Color.white.opacity(0.66),
            foreground: ink
        ))
        .accessibilityLabel("\(item) packing")
        .accessibilityValue(isPacked ? "Packed" : "Not packed")
        .accessibilityAddTraits(isPacked ? .isSelected : [])
        .accessibilityIdentifier("packing-minder-\(activity.id.uuidString)-\(item)")
    }

    private func togglePacking(_ item: String, for activity: ActivityOccurrence) {
        do {
            let receipt = try MinderOverlayStore.togglePackedItemWithReceipt(
                item,
                for: activity,
                in: modelContext
            )
            let isPacked = receipt.current.packedItems.contains(item)
            offerPackingUndo(PackingChangeNotice(
                item: item,
                isPacked: isPacked,
                change: .calendar(
                    activity: activity,
                    previous: receipt.previous,
                    current: receipt.current
                )
            ))
        } catch {
            operationError = "Minder could not update this packing item. Try again."
        }
    }

    private func togglePacking(_ item: String, for activity: MinderActivity) {
        do {
            let nextItems = activity.packedItemNames.contains(item)
                ? activity.packedItemNames.filter { $0 != item }
                : activity.packedItemNames + [item]
            let receipt = try MinderActivityStore.setPackedItemNamesWithReceipt(
                nextItems,
                for: activity,
                in: modelContext
            )
            offerPackingUndo(PackingChangeNotice(
                item: item,
                isPacked: nextItems.contains(item),
                change: .minder(activityID: activity.id, receipt: receipt)
            ))
        } catch {
            operationError = "Minder could not update this packing item. Try again."
        }
    }

    private func undoPackingChange(_ notice: PackingChangeNotice) -> Bool {
        do {
            switch notice.change {
            case .calendar(let activity, let previous, let expectedCurrent):
                guard
                    let currentOverlay = try MinderOverlayStore.overlay(for: activity.id, in: modelContext),
                    MinderOverlayStore.snapshot(of: currentOverlay) == expectedCurrent
                else {
                    operationError = "That activity changed after this Undo was offered. Nothing was changed."
                    return false
                }
                if let previous {
                    try MinderOverlayStore.restore(previous, in: modelContext)
                } else {
                    try MinderOverlayStore.removeSnapshot(occurrenceKey: activity.id.occurrenceKey, in: modelContext)
                }
            case .minder(let activityID, let receipt):
                guard let activity = minderActivities.first(where: { $0.id == activityID }) else {
                    operationError = "That activity is no longer available."
                    return false
                }
                guard try MinderActivityStore.undo(receipt, for: activity, in: modelContext) else {
                    operationError = "That activity changed after this Undo was offered. Nothing was changed."
                    return false
                }
            }
            return true
        } catch {
            operationError = "Minder could not undo that packing change. Try again."
            return false
        }
    }

    private func offerUndo(outcome: String, target: String, undo: @escaping () -> Bool) {
        localUndoQueue.enqueue(.init(outcome: outcome, targetDescription: target, undo: undo))
    }

    private func undoCurrentLocalChange() {
        _ = localUndoQueue.undoCurrent()
    }

    private func dismissCurrentLocalUndo() {
        localUndoQueue.dismissCurrent()
    }

    private func offerPackingUndo(_ notice: PackingChangeNotice) {
        offerUndo(outcome: notice.message, target: "the packing state for \(notice.item)") {
            undoPackingChange(notice)
        }
    }

    private func offerCompletionUndo(_ notice: ActivityCompletionNotice) {
        offerUndo(outcome: notice.message, target: notice.targetDescription) {
            undoCompletionChange(notice)
        }
    }

    private func offerAppearanceUndo(_ notice: AppearanceChangeNotice) {
        offerUndo(outcome: notice.message, target: notice.targetDescription) {
            undoAppearanceChange(notice)
        }
    }

    private func offerAttentionUndo(_ notice: AttentionChangeNotice) {
        offerUndo(outcome: notice.message, target: notice.item.displayTitle) {
            undoAttentionChange(notice)
        }
    }

    private func offerContextUndo(_ notice: ActivityContextChangeNotice) {
        offerUndo(outcome: notice.message, target: notice.targetDescription) {
            undoContextChanges(notice)
        }
    }

    private func overlay(for activity: ActivityOccurrence) -> MinderOverlay? {
        overlays.first { $0.occurrenceKey == activity.id.occurrenceKey }
    }

    /// The one local-details boundary for an exact imported occurrence. Calendar facts, packing,
    /// completion, appearance, and review state deliberately do not participate in this draft.
    private func localDetails(for activity: ActivityOccurrence) -> ImportedMinderDetailsDraft {
        guard let overlay = overlay(for: activity) else { return .init() }
        return ImportedMinderDetailsDraft(
            arrivalInstructions: overlay.detailText,
            people: overlay.localPeople,
            localNotes: overlay.localNotes,
            reminders: overlay.localReminders,
            tasks: overlay.localTasks
        ).normalized
    }

    @ViewBuilder
    private func activityDetailSheet(for item: TodayCardItem) -> some View {
        NavigationStack {
            activityDetailContent(for: item)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { selectedDetailItem = nil }
                }
            }
            // The sheet covers Today's banner, so changes made here (packing,
            // attention) keep their Undo within reach.
            .safeAreaInset(edge: .bottom) {
                localUndoBanner
            }
        }
    }

    @ViewBuilder
    @MainActor private func activityDetailContent(for item: TodayCardItem) -> some View {
        switch item {
                case .calendar(let activity):
                    ActivityDetailView(
                    presentation: ActivityDetailPresentation(
                        imported: activity,
                        overlay: overlay(for: activity).map(MinderOverlayStore.snapshot(of:)),
                        appearance: appearanceSnapshot(for: activity),
                        attention: attention(for: item),
                        now: referenceNow
                    ),
                    actions: ActivityDetailActions(
                        editMinderDetails: {
                            closeDetailThen(.importedDetails(activity))
                        },
                        removeMinderDetails: {
                            closeDetailThen(.importedRemoval(activity))
                        },
                        togglePacking: { row in
                            togglePacking(row.name, for: activity)
                        },
                        editAppearance: {
                            closeDetailThen(.importedAppearance(activity))
                        },
                        useMinderDefaults: {
                            if useMinderDefaults(for: activity) {
                                selectedDetailItem = nil
                            }
                        },
                        applyRoutine: {
                            closeDetailThen(.routine(item))
                        },
                        changeAttention: attentionAction(for: item),
                        askMinder: {
                            closeDetailThen(
                                .assistant(
                                    .init(
                                        record: .importedOccurrence(activity),
                                        returnItem: item
                                    )
                                )
                            )
                        },
                        reviewCalendarLocation: activity.exactDestination == nil && activity.locationName?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false ? {
                            reviewedDestinationActivity = activity
                        } : nil
                    )
                    )

                case .minder(let activity):
                    let assistantUndoReceipt = AssistantReviewedCommandApplicationStore.undoReceipt(
                        for: activity.id,
                        applications: assistantReviewedApplications,
                        audits: assistantReviewAudits
                    )
                    ActivityDetailView(
                    presentation: ActivityDetailPresentation(
                        minder: activity,
                        attention: supportsAttention(item) ? attention(for: item) : nil
                    ),
                    actions: ActivityDetailActions(
                        editMinderDetails: {
                            closeDetailThen(.minderEditor(activity))
                        },
                        toggleCompletion: {
                            let didToggle = toggleCompletion(for: item)
                            if didToggle {
                                selectedDetailItem = nil
                            }
                            return didToggle
                        },
                        togglePacking: { row in
                            togglePacking(row.name, for: activity)
                        },
                        editAppearance: {
                            closeDetailThen(.minderEditor(activity))
                        },
                        useMinderDefaults: {
                            if useMinderDefaults(for: activity) {
                                selectedDetailItem = nil
                            }
                        },
                        applyRoutine: activity.scheduleKind.requiresSchedule ? ({
                            closeDetailThen(.routine(item))
                        } as () -> Void) : nil,
                        changeAttention: attentionAction(for: item),
                        askMinder: {
                            closeDetailThen(
                                .assistant(
                                    .init(
                                        record: .minderActivity(activity),
                                        returnItem: item
                                    )
                                )
                            )
                        },
                        undoAssistantLocalDraft: assistantUndoReceipt.map { receipt in
                            {
                                do {
                                    try AssistantReviewedCommandApplicationStore.undo(
                                        requestID: receipt.requestID,
                                        proposalID: receipt.proposalID,
                                        in: modelContext
                                    )
                                    selectedDetailItem = nil
                                } catch {
                                    operationError = "Minder could not undo that local draft. The selected source was not changed."
                                }
                            }
                        }
                    )
                    )

                case .trip(let segment):
                    TripSegmentDetailView(
                        segment: segment.segment,
                        askMinder: {
                            closeDetailThen(
                                .assistant(
                                    .init(
                                        record: .tripSegment(segment.segment),
                                        returnItem: item
                                    )
                                )
                            )
                        }
                    )
                case .importedTask(let task):
                    VStack(alignment: .leading, spacing: 12) {
                        Text(task.title).font(.title3.weight(.semibold))
                        Text("Imported from \(task.sourceName)")
                        Text("Read-only. Minder cannot complete, edit, reschedule, or change this task.")
                            .foregroundStyle(ink.opacity(0.70))
                        Button("Inspect source status") {
                            showsTrustedDaySourceInspection = true
                            selectedDetailItem = nil
                        }
                        .buttonStyle(MinderSecondaryButtonStyle())
                    }
                    .padding()
        }
    }

    private func closeDetailThen(_ route: PendingDetailRoute) {
        pendingDetailRoute = route
        selectedDetailItem = nil
        if planningLayout == .regular {
            presentPendingDetailRoute()
        }
    }

    private func presentPendingDetailRoute() {
        guard let route = pendingDetailRoute else { return }
        pendingDetailRoute = nil
        switch route {
        case .importedDetails(let activity):
            selectedActivity = activity
        case .importedAppearance(let activity):
            selectedAppearanceActivity = activity
        case .importedRemoval(let activity):
            removalCandidate = activity
        case .minderEditor(let activity):
            presentActivityEditor(.edit(activity))
        case .routine(let item):
            routineTarget = item
        case let .assistant(route):
            assistantExactTargetRoute = route
        }
    }

    private func currentAssistantExactTargetRecord(
        for original: AssistantExactTargetRecord
    ) -> AssistantExactTargetRecord? {
        switch original {
        case let .importedOccurrence(activity):
            if let exact = activities.first(where: { $0.id == activity.id }) {
                return .importedOccurrence(exact)
            }
            // This is an exact local source-identity check, not a title or Calendar search.
            if let moved = activities.first(where: {
                $0.id.calendarIdentifier == activity.id.calendarIdentifier
                    && $0.id.sourceEventIdentifier == activity.id.sourceEventIdentifier
            }) {
                return .importedOccurrence(moved)
            }
            return nil
        case let .minderActivity(activity):
            return minderActivities
                .first(where: { $0.id == activity.id })
                .map(AssistantExactTargetRecord.minderActivity)
        case let .tripSegment(segment):
            return tripSegments
                .first(where: { $0.id == segment.id })
                .map(AssistantExactTargetRecord.tripSegment)
        case .uncommittedDraft:
            return original
        }
    }

    private func restoreAssistantExactTargetDetail() {
        guard let item = assistantExactTargetReturnItem else { return }
        assistantExactTargetReturnItem = nil
        openPlanningDetail(item)
    }

    private func isComplete(_ item: TodayCardItem) -> Bool {
        switch item {
        case .calendar:
            // An imported event is never "done" in Minder; an older overlay flag is ignored.
            false
        case .minder(let activity):
            activity.isComplete
        case .trip:
            false
        case .importedTask:
            false
        }
    }

    @discardableResult
    private func toggleCompletion(for item: TodayCardItem) -> Bool {
        do {
            switch item {
            case .calendar:
                return false

            case .minder(let activity):
                let nextValue = !activity.isComplete
                let receipt = try MinderActivityStore.setCompletionWithReceipt(
                    nextValue,
                    for: activity,
                    in: modelContext
                )
                offerCompletionUndo(ActivityCompletionNotice(
                    becameComplete: nextValue,
                    targetDescription: activity.title,
                    change: .minder(activityID: activity.id, receipt: receipt)
                ))

            case .trip:
                return false
            case .importedTask:
                return false
            }
            return true
        } catch {
            operationError = "Minder could not update this activity. Try again."
            return false
        }
    }

    private func undoCompletionChange(_ notice: ActivityCompletionNotice) -> Bool {
        do {
            switch notice.change {
            case .minder(let activityID, let receipt):
                guard let activity = minderActivities.first(where: { $0.id == activityID }) else {
                    operationError = "That activity is no longer available."
                    return false
                }
                guard try MinderActivityStore.undo(receipt, for: activity, in: modelContext) else {
                    operationError = "That activity changed after this Undo was offered. Nothing was changed."
                    return false
                }
            }
            return true
        } catch {
            operationError = "Minder could not undo that change. Try again."
            return false
        }
    }

    private func savedNotice(_ notice: SaveNotice) -> some View {
        HStack(spacing: 12) {
            Label(notice.message, systemImage: "checkmark.circle.fill")
                .font(.subheadline.weight(.semibold))
            Spacer()
            Button("Undo") { undo(notice) }
                .font(.subheadline.weight(.bold))
                .frame(minHeight: 44)
        }
        .foregroundStyle(ink)
        .padding(.horizontal, 14)
        .background(sage.opacity(0.14), in: RoundedRectangle(cornerRadius: 16))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("minder-save-notice")
    }

    private func unmatchedChangeNotice(_ notice: UnmatchedChangeNotice) -> some View {
        HStack(spacing: 12) {
            Label(notice.message, systemImage: "checkmark.circle.fill")
                .font(.subheadline.weight(.semibold))
            Spacer()
            Button("Undo") { undoUnmatchedChange(notice) }
                .font(.subheadline.weight(.bold))
                .frame(minHeight: 44)
        }
        .foregroundStyle(ink)
        .padding(.horizontal, 14)
        .background(sage.opacity(0.14), in: RoundedRectangle(cornerRadius: 16))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("unmatched-change-notice")
        .accessibilityFocused($localNoticeFocused)
    }

    private func keepAsNote(_ candidate: OverlayReviewCandidate) {
        do {
            guard let receipt = try MinderOverlayStore.keepAsNoteWithReceipt(
                occurrenceKey: candidate.snapshot.occurrenceKey,
                reason: candidate.reason,
                in: modelContext
            ) else {
                selectedReviewCandidate = nil
                operationError = "That Minder detail is no longer available."
                return
            }
            selectedReviewCandidate = nil
            saveNotice = nil
            unmatchedNotice = UnmatchedChangeNotice(change: .kept(receipt: receipt))
            localNoticeFocused = true
        } catch {
            selectedReviewCandidate = nil
            operationError = "Minder could not keep this note. Try again."
        }
    }

    private func attachSavedDetails(
        _ candidate: OverlayReviewCandidate,
        to occurrence: ActivityOccurrence
    ) async {
        guard !isAttachingReviewedDetails else { return }
        isAttachingReviewedDetails = true
        defer { isAttachingReviewedDetails = false }

        await calendarModel.refresh()
        guard calendarModel.hasCompletedConnectedRefresh else {
            operationError = "Minder could not refresh Calendar before attaching these details. Try again. Nothing was changed."
            return
        }

        do {
            let reattachment = try MinderOverlayStore.attachReviewedOverlay(
                candidate,
                to: occurrence,
                currentOccurrences: calendarModel.connectedActivities,
                in: modelContext
            )
            selectedReviewCandidate = nil
            saveNotice = nil
            unmatchedNotice = UnmatchedChangeNotice(change: .reattached(receipt: reattachment))
            localNoticeFocused = true
        } catch let error as MinderOverlayStore.Error {
            selectedReviewCandidate = nil
            switch error {
            case .attachmentDestinationAlreadyHasOverlay:
                operationError = "This Calendar item already has different Minder details. Nothing was changed."
            case .attachmentSourceMissing:
                operationError = "Those saved details are no longer available. Nothing was changed."
            case .attachmentSourceChanged,
                 .attachmentSourceOccurrenceNoLongerMissing,
                 .attachmentDestinationMissing,
                 .attachmentDestinationChanged,
                 .attachmentDestinationOverlayChanged,
                 .attachmentNoLongerUniquePossibleMatch:
                operationError = "This review is no longer current because the saved details or Calendar items changed. Reopen it and review again. Nothing was changed."
            default:
                operationError = "Minder could not attach these saved details. Nothing was changed."
            }
        } catch {
            selectedReviewCandidate = nil
            operationError = "Minder could not attach these saved details. Nothing was changed."
        }
    }

    private func removeUnmatched(_ candidate: OverlayReviewCandidate) {
        do {
            guard let receipt = try MinderOverlayStore.removeSnapshotWithReceipt(
                occurrenceKey: candidate.snapshot.occurrenceKey,
                in: modelContext
            ) else {
                selectedReviewCandidate = nil
                operationError = "That Minder detail is no longer available."
                return
            }
            selectedReviewCandidate = nil
            saveNotice = nil
            unmatchedNotice = UnmatchedChangeNotice(change: .removed(receipt: receipt))
            localNoticeFocused = true
        } catch {
            selectedReviewCandidate = nil
            operationError = "Minder could not remove this detail. Try again."
        }
    }

    @MainActor private func undoUnmatchedChange(_ notice: UnmatchedChangeNotice) {
        do {
            switch notice.change {
            case .kept(let receipt), .removed(let receipt):
                let current = try MinderOverlayStore.overlay(
                    forOccurrenceKey: receipt.previous.occurrenceKey,
                    in: modelContext
                ).map(MinderOverlayStore.snapshot(of:))
                guard current == receipt.current else {
                    operationError = "Those saved details changed after this Undo was offered. Nothing was changed."
                    return
                }
                try MinderOverlayStore.restore(receipt.previous, in: modelContext)
            case .reattached(let receipt):
                try MinderOverlayStore.undoReattachment(receipt, in: modelContext)
            }
            unmatchedNotice = nil
        } catch MinderOverlayStore.Error.attachmentUndoNoLongerSafe {
            operationError = "Those saved details changed after this Undo was offered. Nothing was changed."
        } catch {
            operationError = "Minder could not undo that change. Try again."
        }
    }

    @MainActor private func undo(_ notice: SaveNotice) {
        do {
            let receipt = notice.change.receipt
            let current = try MinderOverlayStore.overlay(
                forOccurrenceKey: notice.activity.id.occurrenceKey,
                in: modelContext
            ).map(MinderOverlayStore.snapshot(of:))
            guard current == receipt.current else {
                operationError = "That activity changed after this Undo was offered. Nothing was changed."
                return
            }

            switch notice.change {
            case .saved:
                if let previous = receipt.previous {
                    try MinderOverlayStore.restore(previous, in: modelContext)
                } else {
                    _ = try MinderOverlayStore.removeSnapshot(
                        occurrenceKey: notice.activity.id.occurrenceKey,
                        in: modelContext
                    )
                }
            case .removed:
                guard let previous = receipt.previous else {
                    operationError = "Minder could not undo that change. Nothing was changed."
                    return
                }
                try MinderOverlayStore.restore(previous, in: modelContext)
            }
            saveNotice = nil
        } catch {
            operationError = "Minder could not undo that change. Try again."
        }
    }

    private func undoAppearanceChange(_ notice: AppearanceChangeNotice) -> Bool {
        do {
            switch notice.change {
            case .importedSaved(_, let receipt), .importedReset(_, let receipt):
                guard try ActivityAppearanceStore.undo(receipt, in: modelContext) else {
                    operationError = "That activity’s appearance changed after this Undo was offered. Nothing was changed."
                    return false
                }
            case .minderReset(let receipt, _):
                guard let activity = minderActivities.first(where: { $0.id == receipt.previous.activityID }) else {
                    operationError = "That Minder activity is no longer available."
                    return false
                }
                guard try MinderActivityStore.undoAppearance(receipt, for: activity, in: modelContext) else {
                    operationError = "That activity’s appearance changed after this Undo was offered. Nothing was changed."
                    return false
                }
            }
            return true
        } catch {
            operationError = "Minder could not undo that appearance change. Try again."
            return false
        }
    }

    private func useMinderDefaults(for activity: ActivityOccurrence) -> Bool {
        do {
            guard let receipt = try ActivityAppearanceStore.removeWithReceipt(
                for: ActivityAppearanceIdentity(activity: activity),
                in: modelContext
            ) else {
                operationError = "That custom appearance is no longer available."
                return false
            }
            offerAppearanceUndo(.init(change: .importedReset(activity: activity, receipt: receipt)))
            return true
        } catch {
            operationError = "Minder could not restore its default appearance. Try again."
            return false
        }
    }

    private func useMinderDefaults(for activity: MinderActivity) -> Bool {
        do {
            let receipt = try MinderActivityStore.useDefaultAppearanceWithReceipt(for: activity, in: modelContext)
            offerAppearanceUndo(.init(change: .minderReset(receipt: receipt, title: activity.title)))
            return true
        } catch {
            operationError = "Minder could not restore its default appearance. Try again."
            return false
        }
    }

    private func apply(_ routine: PreparationRoutine, to target: TodayCardItem) {
        do {
            let snapshot: RoutineApplicationSnapshot
            switch target {
            case .calendar(let activity):
                snapshot = try RoutineApplicationStore.apply(routine, to: activity, in: modelContext)
            case .minder(let activity):
                guard activity.scheduleKind.requiresSchedule else {
                    operationError = "Choose a dated activity before applying a routine."
                    return
                }
                snapshot = try RoutineApplicationStore.apply(routine, to: activity, in: modelContext)
            case .trip:
                operationError = "Preparation routines are not available for reviewed Trip segments yet."
                return
            case .importedTask:
                operationError = "Preparation routines cannot change imported tasks."
                return
            }
            offerUndo(
                outcome: "Routine applied",
                target: "the reviewed details for \(target.displayTitle)"
            ) { undoRoutineApplication(snapshot) }
            routineTarget = nil
            selectedDetailItem = nil
        } catch {
            operationError = "Minder could not apply that routine. Try again."
        }
    }

    private func undoRoutineApplication(_ snapshot: RoutineApplicationSnapshot) -> Bool {
        do {
            try RoutineApplicationStore.undo(snapshot, minderActivities: minderActivities, in: modelContext)
            return true
        } catch RoutineApplicationError.changedAfterUndoOffered {
            operationError = "That activity changed after this Undo was offered. Nothing was changed."
            return false
        } catch RoutineApplicationError.targetNoLongerAvailable {
            operationError = "That activity is no longer available. Nothing was changed."
            return false
        } catch {
            operationError = "Minder could not undo that routine. Try again."
            return false
        }
    }

    private func removalConfirmationMessage(for activity: ActivityOccurrence) -> String {
        let occurrence = activity.start.formatted(
            .dateTime.month(.abbreviated).day().year().hour().minute()
        )
        return "Remove all Minder details for \(activity.childName)’s \(activity.title) on \(occurrence). Packing and completion stay saved in Minder. Your family calendar stays unchanged."
    }

    private func removeFromMinder(_ activity: ActivityOccurrence) {
        do {
            guard let receipt = try MinderOverlayStore.removeLocalDetailsWithReceipt(
                for: activity,
                in: modelContext
            ) else {
                removalCandidate = nil
                operationError = "That Minder detail is no longer available."
                return
            }
            removalCandidate = nil
            saveNotice = SaveNotice(activity: activity, change: .removed(receipt: receipt))
        } catch {
            removalCandidate = nil
            operationError = "Minder could not remove this detail. Try again."
        }
    }

    private var dismissedMinderNotices: [MinderNoticeDismissedPresentation] {
        localSuggestionPreferences.dismissals
            .map { dismissal in
                let targetTitle = todayTimeline.activeItems.first(where: { item in
                    guard let cue = PreparationCue.make(for: item, overlays: overlays, now: referenceNow) else { return false }
                    return LocalSuggestionTargetIdentity(opaqueSourceKey: cue.activityID) == dismissal.target
                        && cue.stateSignature == dismissal.evidenceDigest
                })?.displayTitle
                return .init(dismissal: dismissal, targetTitle: targetTitle)
            }
            .sorted { $0.id < $1.id }
    }

    private var localSuggestionClock: any LocalSuggestionClock {
        usesPilotFixtures
            ? PresentationLocalSuggestionClock(now: referenceNow)
            : SystemLocalSuggestionClock()
    }

    private func localSuggestionController() throws -> LocalSuggestionPreferenceController {
        try LocalSuggestionPreferenceController(clock: localSuggestionClock)
    }

    private func loadLocalSuggestionPreferences() {
        do {
            localSuggestionPreferences = try localSuggestionController().state
        } catch {
            localSuggestionPreferences = .init()
        }
    }

    private func migrateMinderNoticePreferences() {
        do {
            try MinderNoticePreferenceMigration.resetLegacyStateIfNeeded()
        } catch {
            // A failed migration must leave the new shelf disabled.
            localSuggestionPreferences = .init()
        }
    }

    @discardableResult
    private func setLocalSuggestionEnabled(_ enabled: Bool, for kind: LocalSuggestionKind) -> Bool {
        do {
            let controller = try localSuggestionController()
            try controller.setEnabled(enabled, for: kind)
            localSuggestionPreferences = controller.state
            return true
        } catch {
            return false
        }
    }

    private func dismissMinderNotice(_ notice: MinderNoticePresentation) {
        do {
            let controller = try localSuggestionController()
            try controller.dismiss(notice.suggestion)
            localSuggestionPreferences = controller.state
            offerUndo(
                outcome: "Notice hidden",
                target: notice.cue.displayTitle
            ) {
                self.restoreMinderNotice(.init(kind: notice.suggestion.kind, target: notice.suggestion.target, evidenceDigest: notice.suggestion.evidenceDigest, expiresAt: notice.suggestion.expiresAt))
            }
        } catch {
            operationError = "Minder could not hide that notice. Try again."
        }
    }

    @discardableResult
    private func restoreMinderNotice(_ dismissal: LocalSuggestionDismissal) -> Bool {
        do {
            let controller = try localSuggestionController()
            try controller.restore(dismissal)
            localSuggestionPreferences = controller.state
            return true
        } catch {
            return false
        }
    }

    @discardableResult
    private func restoreMinderNoticeFromSettings(_ dismissal: LocalSuggestionDismissal) -> Bool {
        do {
            let controller = try localSuggestionController()
            if controller.state.isEnabled(dismissal.kind) {
                try controller.restore(dismissal)
            } else {
                try controller.enableAndRestore(dismissal)
            }
            localSuggestionPreferences = controller.state
            return true
        } catch {
            return false
        }
    }

    @discardableResult
    private func removeMinderNotice(_ dismissal: LocalSuggestionDismissal) -> Bool {
        restoreMinderNotice(dismissal)
    }

    private func openMinderNotice(_ notice: MinderNoticePresentation) {
        openPlanningDetail(notice.item)
    }

    private func hideMinderNotice(_ notice: MinderNoticePresentation) {
        dismissMinderNotice(notice)
    }

    private func muteMinderNotice(_ notice: MinderNoticePresentation) {
        guard setLocalSuggestionEnabled(false, for: notice.suggestion.kind) else {
            operationError = "Minder could not mute that notice type. Try again."
            return
        }
        offerUndo(
            outcome: "Travel notices muted",
            target: "packing notices"
        ) {
            self.setLocalSuggestionEnabled(true, for: notice.suggestion.kind)
        }
    }

    private func resetPilotDataIfRequested() async {
        guard ProcessInfo.processInfo.arguments.contains("-resetPilotData") else { return }
        await resetMinderData()
    }

    private func seedUITestMixedDayIfRequested() {
#if DEBUG
        let arguments = ProcessInfo.processInfo.arguments
        guard arguments.contains("-uiTestMixedDay") else { return }
        let fixtureNow = usesAppStoreScreenshotFixtures ? AppStorePreviewFixtures.now : PilotFixtures.now
        let fixtureID = UUID(uuidString: "A2D7D72E-8121-4A1B-A97A-BD8260F60210")!
        if !arguments.contains("-resetPilotData") {
            var descriptor = FetchDescriptor<MinderActivity>(predicate: #Predicate { $0.id == fixtureID })
            descriptor.fetchLimit = 1
            do {
                if try !modelContext.fetch(descriptor).isEmpty { return }
            } catch {
                operationError = "Minder could not read the mixed-day test fixture."
                return
            }
        }
        let activity = MinderActivity(
            id: fixtureID,
            title: "Personal focus time",
            scheduleKind: .timed,
            start: fixtureNow.addingTimeInterval(-1_800),
            end: fixtureNow.addingTimeInterval(1_800),
            locationName: "Library",
            people: usesAppStoreScreenshotFixtures ? ["You"] : ["Harper"],
            notes: ["Finish the reading notes"],
            packingItems: ["Notebook"],
            reminders: ["Send the outline"],
            tasks: ["Review chapter three"],
            emoji: "📚",
            colorRaw: ActivityColor.lavender.rawValue,
            createdAt: fixtureNow,
            updatedAt: fixtureNow
        )
        modelContext.insert(activity)
        do {
            try modelContext.save()
        } catch {
            operationError = "Minder could not prepare the mixed-day test fixture."
        }
#endif
    }

    private func seedUITestMinderNoticePackingIfRequested() {
#if DEBUG
        let arguments = ProcessInfo.processInfo.arguments
        guard arguments.contains("-uiTestMinderNoticePacking") else { return }
        let activityID = UUID(uuidString: "07B43DFE-7657-4978-9F6A-7A57D5EA0D3A")!
        if !arguments.contains("-resetPilotData") {
            var descriptor = FetchDescriptor<MinderActivity>(predicate: #Predicate { $0.id == activityID })
            descriptor.fetchLimit = 1
            guard (try? modelContext.fetch(descriptor).isEmpty) == true else { return }
        }
        do {
            let start = PilotFixtures.now.addingTimeInterval(2 * 60 * 60)
            let activity = MinderActivity(
                id: activityID,
                title: "Flight to Newark",
                scheduleKind: .timed,
                start: start,
                end: start.addingTimeInterval(2 * 60 * 60),
                timeZoneIdentifier: "America/Chicago",
                packingItems: ["Passport", "Charger"],
                createdAt: PilotFixtures.now,
                updatedAt: PilotFixtures.now
            )
            modelContext.insert(activity)
            try modelContext.save()
        } catch {
            operationError = "Minder could not prepare the packing-notice test fixture."
        }
#endif
    }

    private func enableUITestMinderNoticePackingIfRequested() {
#if DEBUG
        guard ProcessInfo.processInfo.arguments.contains("-uiTestMinderNoticePackingEnabled") else { return }
        guard setLocalSuggestionEnabled(true, for: .departurePacking) else {
            operationError = "Minder could not enable the notice test fixture."
            return
        }
#endif
    }

    private func seedUITestTravelGuidanceDuplicateIfRequested() {
#if DEBUG
        let arguments = ProcessInfo.processInfo.arguments
        guard arguments.contains("-uiTestTravelGuidanceDuplicate") else { return }
        let segmentID = UUID(uuidString: "A5A2525F-E380-42D6-989A-8DE13B36A15F")!
        if !arguments.contains("-resetPilotData") {
            var descriptor = FetchDescriptor<TripSegment>(predicate: #Predicate { $0.id == segmentID })
            descriptor.fetchLimit = 1
            do {
                if try !modelContext.fetch(descriptor).isEmpty { return }
            } catch {
                operationError = "Minder could not read the travel-guidance test fixture."
                return
            }
        }

        let prepared = ManualTravelIntakeReview.prepare(
            selectedText: "United\nFlight UA 661\nORD -> EWR",
            sourceURLText: "https://travel.example.com/ua661",
            selectedDay: PilotFixtures.now,
            now: PilotFixtures.now
        )
        guard case .ready(let review) = prepared else {
            operationError = "Minder could not prepare the travel-guidance test fixture."
            return
        }

        do {
            let departure = UITestFixtures.travelGuidanceDuplicateCalendarActivity.start
            let draft = try TripSegmentDraft(
                review: review,
                title: "ORD to EWR",
                startInstant: departure,
                endInstant: departure.addingTimeInterval(2 * 60 * 60),
                startTimeZoneIdentifier: "America/Chicago",
                endTimeZoneIdentifier: "America/New_York",
                reviewedStartWallTime: "2026-08-20 15:15",
                reviewedEndWallTime: "2026-08-20 18:15"
            )
            modelContext.insert(TripSegment(
                id: segmentID,
                tripID: UUID(uuidString: "A34B9B94-0383-4B38-9053-62542399B8A3")!,
                draft: draft,
                sourceReferenceID: UUID(uuidString: "F95E20CC-62AF-493C-A7BF-7DC3438586A9")!,
                createdAt: PilotFixtures.now,
                updatedAt: PilotFixtures.now
            ))
            try modelContext.save()
        } catch {
            modelContext.rollback()
            operationError = "Minder could not prepare the travel-guidance test fixture."
        }
#endif
    }

    private func seedUITestFilterPersonIfRequested() {
#if DEBUG
        let arguments = ProcessInfo.processInfo.arguments
        guard arguments.contains("-uiTestFilterPerson") else { return }
        let taskID = UUID(uuidString: "E3A91C70-4B28-4F6D-8A15-7C2D0E9F1A44")!
        if !arguments.contains("-resetPilotData") {
            var descriptor = FetchDescriptor<MinderActivity>(predicate: #Predicate { $0.id == taskID })
            descriptor.fetchLimit = 1
            if (try? modelContext.fetch(descriptor).isEmpty) == false { return }
        }
        let now = Date.now
        modelContext.insert(MinderActivity(
            id: taskID,
            title: "Alex errand",
            scheduleKind: .task,
            people: ["Alex"],
            emoji: "📋",
            createdAt: now,
            updatedAt: now
        ))
        do {
            try modelContext.save()
        } catch {
            modelContext.rollback()
            operationError = "Minder could not prepare the filter-person test fixture."
        }
#endif
    }

    private func applyUITestPersonFilterIfRequested() {
#if DEBUG
        let arguments = ProcessInfo.processInfo.arguments
        guard let index = arguments.firstIndex(of: "-uiTestSelectedPerson"),
              arguments.indices.contains(index + 1) else { return }
        selectedPerson = arguments[index + 1]
#endif
    }

    private func seedUITestTripOnlyIfRequested() {
#if DEBUG
        let arguments = ProcessInfo.processInfo.arguments
        guard arguments.contains("-uiTestTripOnly") else { return }
        let segmentID = UUID(uuidString: "B7C1E0A4-6D2F-4A18-9C55-1E8A4F0B2D66")!
        if !arguments.contains("-resetPilotData") {
            var descriptor = FetchDescriptor<TripSegment>(predicate: #Predicate { $0.id == segmentID })
            descriptor.fetchLimit = 1
            do {
                if try !modelContext.fetch(descriptor).isEmpty { return }
            } catch {
                operationError = "Minder could not read the trip-only test fixture."
                return
            }
        }

        let now = Date.now
        let prepared = ManualTravelIntakeReview.prepare(
            selectedText: "United\nFlight UA 661\nORD -> EWR",
            sourceURLText: "https://travel.example.com/ua661",
            selectedDay: now,
            now: now
        )
        guard case .ready(let review) = prepared else {
            operationError = "Minder could not prepare the trip-only test fixture."
            return
        }

        let start = now.addingTimeInterval(60 * 60)
        let end = start.addingTimeInterval(2 * 60 * 60)
        let zone = TimeZone.current.identifier
        let wallClock = DateFormatter()
        wallClock.calendar = Calendar(identifier: .gregorian)
        wallClock.timeZone = .current
        wallClock.dateFormat = "yyyy-MM-dd HH:mm"
        let startWall = wallClock.string(from: start)
        let endWall = wallClock.string(from: end)
        do {
            let draft = try TripSegmentDraft(
                review: review,
                title: "Solo trip segment",
                startInstant: start,
                endInstant: end,
                startTimeZoneIdentifier: zone,
                endTimeZoneIdentifier: zone,
                reviewedStartWallTime: startWall,
                reviewedEndWallTime: endWall
            )
            modelContext.insert(TripSegment(
                id: segmentID,
                tripID: UUID(uuidString: "C4D8A1B2-7E33-4F90-8A16-2B5C9D0E4F71")!,
                draft: draft,
                sourceReferenceID: UUID(uuidString: "D91F6C20-3A47-4B8E-9D05-6C7A1E2F8B34")!,
                createdAt: now,
                updatedAt: now
            ))
            try modelContext.save()
        } catch {
            modelContext.rollback()
            operationError = "Minder could not prepare the trip-only test fixture."
        }
#endif
    }

    private func resetMinderData() async {
        let notificationIdentifiers = leaveAlertReceipts.map(\.notificationIdentifier)
        let result: MinderDataResetStore.Result
        do {
            result = try MinderDataResetStore.reset(in: modelContext) {
                try SharedActivityPendingLoader().clearAll()
            }
        } catch {
            operationError = "Minder could not reset its saved data. Nothing was removed. Calendar events unchanged."
            return
        }

        let suggestionResetFailed: Bool
        do {
            try localSuggestionController().reset()
            localSuggestionPreferences = .init()
            suggestionResetFailed = false
        } catch {
            // SwiftData is already durably reset. Report this as a partial
            // reset instead of claiming the saved data remained untouched.
            suggestionResetFailed = true
        }

        // Notification cancellation is external to SwiftData, so run it only
        // after its receipt deletion is durable.
        for identifier in notificationIdentifiers {
            await leaveAlertScheduler.cancel(identifier: identifier)
        }

        businessOperationsRuntime.resetLocalState()
        duplicatePreferenceStore.reset()

        keptSharedDraftIDs.removeAll()
        activityEditorPresentation.dismiss()
        saveNotice = nil
        unmatchedNotice = nil
        switch (result, suggestionResetFailed) {
        case (.complete, false):
            settingsMessage = "Minder data was removed from this iPhone. Calendar events unchanged."
        case (.pendingSharedItemsRemain, false):
            settingsMessage = "Minder saved data was removed from this iPhone, but pending shared items could not be cleared. Calendar events unchanged."
        case (.complete, true):
            settingsMessage = "Minder saved data was removed from this iPhone, but suggestion settings could not be cleared. Calendar events unchanged."
        case (.pendingSharedItemsRemain, true):
            settingsMessage = "Minder saved data was removed from this iPhone, but pending shared items and suggestion settings could not be cleared. Calendar events unchanged."
        }
    }

    private func appearanceSnapshot(for activity: ActivityOccurrence) -> ActivityAppearanceSnapshot? {
        let key = ActivityAppearanceIdentity(activity: activity).stableKey
        return activityAppearances.first { $0.stableKey == key }.map(ActivityAppearanceStore.snapshot(of:))
    }

    private func seedUITestUnmatchedDetailIfRequested() {
#if DEBUG
        guard ProcessInfo.processInfo.arguments.contains("-uiTestResetAndSeedUnmatched") else { return }
        do {
            for overlay in overlays {
                modelContext.delete(overlay)
            }
            try modelContext.save()
            try MinderOverlayStore.saveLocalDetails(
                ImportedMinderDetailsDraft(
                    arrivalInstructions: "Use the test entrance and call on arrival.",
                    people: ["Test child", "Coach Kim"],
                    localNotes: ["Bring the signed form."],
                    reminders: ["Leave ten minutes early."],
                    tasks: ["Check in at the desk."]
                ),
                for: UITestFixtures.missingActivity,
                in: modelContext
            )
        } catch {
            modelContext.rollback()
            operationError = "Minder could not prepare the unmatched-detail test fixture."
        }
#endif
    }

    private func seedUITestStaleDetailReviewIfRequested() {
#if DEBUG
        guard ProcessInfo.processInfo.arguments.contains("-uiTestStaleDetailReviewFixture") else { return }
        let savedActivity = UITestFixtures.staleDetailSavedActivity
        let currentActivity = UITestFixtures.staleDetailCurrentActivity
        do {
            if try MinderOverlayStore.overlay(for: savedActivity.id, in: modelContext) == nil {
                _ = try MinderOverlayStore.saveLocalDetails(
                    ImportedMinderDetailsDraft(
                        localNotes: ["Bring the daily status notes."],
                        tasks: ["Share the blocker list."]
                    ),
                    for: savedActivity,
                    in: modelContext
                )
                if let savedOverlay = try MinderOverlayStore.overlay(for: savedActivity.id, in: modelContext) {
                    savedOverlay.localPackingItems = ["Daily agenda"]
                    try modelContext.save()
                }
                _ = try MinderOverlayStore.setPackedItems(
                    ["Daily agenda"],
                    for: savedActivity,
                    in: modelContext
                )
                _ = try MinderOverlayStore.setCompletion(
                    true,
                    for: savedActivity,
                    in: modelContext
                )
                _ = try MinderOverlayStore.setAttention(
                    .hiddenToday,
                    for: savedActivity,
                    in: modelContext
                )
            }
            if try MinderOverlayStore.overlay(for: currentActivity.id, in: modelContext) == nil {
                _ = try MinderOverlayStore.setAttention(
                    .hiddenToday,
                    for: currentActivity,
                    in: modelContext
                )
            }
        } catch {
            modelContext.rollback()
            operationError = "Minder could not prepare the saved-detail review test fixture."
        }
#endif
    }

    private func seedUITestImportedDetailsIfRequested() {
#if DEBUG
        guard ProcessInfo.processInfo.arguments.contains("-uiTestImportedDetails") else { return }
        let activity = UITestFixtures.importedDetailsActivity
        guard overlay(for: activity) == nil else { return }
        do {
            _ = try MinderOverlayStore.saveLocalDetails(
                UITestFixtures.importedDetailsDraft,
                for: activity,
                in: modelContext
            )
        } catch {
            operationError = "Minder could not prepare the imported details test fixture."
        }
#endif
    }

    private var activityEditorIsPresented: Binding<Bool> {
        Binding(
            get: { activityEditorPresentation.isPresented },
            set: { isPresented in
                if !isPresented {
                    activityEditorPresentation.dismiss()
                }
            }
        )
    }

    private func presentActivityEditor(_ route: MinderActivityEditorRoute) {
        activityEditorPresentation.present(route)
    }

    private func dismissActivityEditor() {
        activityEditorPresentation.dismiss()
    }

    private func routePendingSharedDraftIfPossible() {
        guard !activityEditorPresentation.isPresented else { return }
        guard let incomingContext = nextPendingSharedDraft() else { return }
        activityEditorPresentation.present(.shared(incomingContext))
    }

    private func nextPendingSharedDraft() -> SharedActivityIncomingContext? {
#if DEBUG
        if let fixture = UITestFixtures.pendingShareEnvelopesIfRequested()?.first(where: {
            !resolvedUITestSharedDraftIDs.contains($0.id) && !keptSharedDraftIDs.contains($0.id)
        }) {
            return SharedActivityIncomingContext(envelope: fixture)
        }
#endif

        do {
            let loader = SharedActivityPendingLoader()
            return try loader.pendingForEditor(excluding: keptSharedDraftIDs)
        } catch {
            // An unavailable App Group or malformed handoff must not interrupt Today.
            return nil
        }
    }

    private func keepSharedDraftForLater(_ id: UUID) {
        keptSharedDraftIDs.insert(id)
        activityEditorPresentation.dismiss()
        publishDeferredSharedSaveMessage()
    }

    private func discardSharedDraft(_ id: UUID) -> Bool {
        guard resolveSharedDraft(id: id) else { return false }
        advanceSharedDraftReviewOrDismiss()
        return true
    }

    private func finishSavingActivity(_ activity: MinderActivity, incomingDraftID: UUID?) {
        selectedDay = activity.start.map { Calendar.current.startOfDay(for: $0) } ?? selectedDay
        let message = "\(activity.title) saved in Minder."

        guard let incomingDraftID else {
            minderActivityMessage = message
            activityEditorPresentation.dismiss()
            return
        }

        guard resolveSharedDraft(id: incomingDraftID) else {
            activityEditorPresentation.dismiss()
            operationError = activity.scheduleKind == .task
                ? "The task was saved, but Minder could not remove its shared draft."
                : "The activity was saved, but Minder could not remove its shared draft."
            return
        }

        deferredSharedSaveMessage = message
        advanceSharedDraftReviewOrDismiss()
    }

    private func advanceSharedDraftReviewOrDismiss() {
        if let incomingContext = nextPendingSharedDraft() {
            activityEditorPresentation.advance(to: incomingContext)
        } else {
            activityEditorPresentation.dismiss()
            publishDeferredSharedSaveMessage()
        }
    }

    private func publishDeferredSharedSaveMessage() {
        guard let deferredSharedSaveMessage else { return }
        minderActivityMessage = deferredSharedSaveMessage
        self.deferredSharedSaveMessage = nil
    }

    private func ingestFinalizedShareCommands() {
        do {
            let ingested = try SharedActivityFinalizedImporter().ingestPendingCommands(in: modelContext)
            if let newest = ingested.last {
                selectedDay = newest.start.map { Calendar.current.startOfDay(for: $0) } ?? selectedDay
                minderActivityMessage = ingested.count == 1
                    ? "\(newest.title) added to Minder."
                    : "\(ingested.count) shared activities added to Minder."
            }
        } catch {
            // Leave the durable command in place and let a later activation retry.
            operationError = "Minder could not finish a shared activity. It will stay available to retry."
        }
    }

    private func resolveSharedDraft(id: UUID) -> Bool {
#if DEBUG
        if UITestFixtures.pendingShareEnvelopesIfRequested()?.contains(where: { $0.id == id }) == true {
            resolvedUITestSharedDraftIDs.insert(id)
            return true
        }
#endif
        do {
            let consumed = try SharedActivityPendingLoader().consume(id: id)
            return consumed
        } catch {
            operationError = "Minder could not resolve that shared draft. It is still available for later."
            return false
        }
    }

    private func changeAttention(
        for item: TodayCardItem,
        to value: ActivityAttention
    ) {
        guard supportsAttention(item) else {
            operationError = "Tasks and unscheduled activities stay visible in their own lists, so they do not use Today attention."
            return
        }
        let previous = attention(for: item)
        guard previous != value else { return }

        do {
            let undo: AttentionChangeUndo
            switch item {
            case .calendar(let activity):
                let receipt = try MinderOverlayStore.setAttentionWithReceipt(
                    value,
                    for: activity,
                    in: modelContext
                )
                undo = .calendar(activity: activity, receipt: receipt)
            case .minder(let activity):
                let receipt = try MinderActivityStore.setAttentionWithReceipt(
                    value,
                    for: activity,
                    in: modelContext
                )
                undo = .minder(activityID: activity.id, receipt: receipt)
            case .trip(let segment):
                let receipt = try TripSegmentStore.setAttentionWithReceipt(
                    value,
                    for: segment.segment,
                    in: modelContext
                )
                undo = .trip(segment: segment.segment, receipt: receipt)
            case .importedTask:
                return
            }
            offerAttentionUndo(AttentionChangeNotice(item: item, current: value, undo: undo))
        } catch {
            operationError = "Minder could not update attention. Your Calendar was not changed."
        }
    }

    @MainActor private func undoAttentionChange(_ notice: AttentionChangeNotice) -> Bool {
        guard attention(for: notice.item) == notice.current else {
            operationError = "That item’s attention changed after this Undo was offered. Nothing was changed."
            return false
        }
        do {
            switch notice.undo {
            case .calendar(let activity, let receipt):
                let current = try MinderOverlayStore.overlay(
                    for: activity.id,
                    in: modelContext
                ).map(MinderOverlayStore.snapshot(of:))
                guard current == receipt.current else {
                    operationError = "That item changed after this Undo was offered. Nothing was changed."
                    return false
                }
                if let previous = receipt.previous {
                    try MinderOverlayStore.restore(previous, in: modelContext)
                } else {
                    _ = try MinderOverlayStore.removeSnapshot(
                        occurrenceKey: activity.id.occurrenceKey,
                        in: modelContext
                    )
                }
            case .minder(let activityID, let receipt):
                guard let activity = minderActivities.first(where: { $0.id == activityID }) else {
                    operationError = "That activity is no longer available."
                    return false
                }
                guard try MinderActivityStore.undo(receipt, for: activity, in: modelContext) else {
                    operationError = "That item changed after this Undo was offered. Nothing was changed."
                    return false
                }
            case .trip(let segment, let receipt):
                guard try TripSegmentStore.undo(
                    receipt,
                    for: segment,
                    in: modelContext
                ) else {
                    operationError = "That item changed after this Undo was offered. Nothing was changed."
                    return false
                }
            }
            return true
        } catch {
            operationError = "Minder could not undo that attention change. Your Calendar was not changed."
            return false
        }
    }

    private func applyContextChanges(_ changes: [ActivityContextChange]) {
        guard !changes.isEmpty else { return }
        do {
            let receipt = try ActivityContextStore.applyWithReceipt(changes, in: modelContext)
            offerContextUndo(.init(receipt: receipt))
        } catch {
            operationError = "Minder could not save those local categories. Your Calendar was not changed."
        }
    }

    private func undoContextChanges(_ notice: ActivityContextChangeNotice) -> Bool {
        do {
            try ActivityContextStore.undo(notice.receipt, in: modelContext)
            return true
        } catch ActivityContextStoreError.staleUndo {
            operationError = "Those local categories changed after this Undo was offered. Nothing was changed."
            return false
        } catch {
            operationError = "Minder could not undo those local categories. Your Calendar was not changed."
            return false
        }
    }

    private func attentionSummary(_ attention: ActivityAttention) -> String {
        switch attention {
        case .priority:
            "Can show as Right Now or Up Next."
        case .informational:
            "Stays listed, never Right Now or Up Next."
        case .hiddenToday:
            "Moves to Hidden today until you restore it."
        }
    }

}

private struct ActivityCompletionNotice {
    let becameComplete: Bool
    let targetDescription: String
    let change: ActivityCompletionChange

    var message: String {
        becameComplete
            ? "Marked done."
            : "Marked not done."
    }

}

private enum ActivityCompletionChange {
    case minder(activityID: UUID, receipt: MinderActivityChangeReceipt)
}

struct ActivityEditorPresentationState {
    private(set) var route: MinderActivityEditorRoute?
    private(set) var isPresented = false

    mutating func present(_ route: MinderActivityEditorRoute) {
        self.route = route
        isPresented = true
    }

    mutating func advance(to incomingContext: SharedActivityIncomingContext) {
        precondition(isPresented, "A shared draft can advance only inside an active editor sheet.")
        route = .shared(incomingContext)
    }

    mutating func replaceRouteForPresentedSheet(_ route: MinderActivityEditorRoute?) {
        guard let route else {
            dismiss()
            return
        }
        self.route = route
    }

    mutating func dismiss() {
        route = nil
        isPresented = false
    }
}

private struct ActivityEditorSheetContent: View {
    @Binding var route: MinderActivityEditorRoute?
    let selectedDay: Date
    let onCancel: () -> Void
    let onKeepIncoming: (UUID) -> Void
    let onDiscardIncoming: (UUID) -> Bool
    let onStartManualTravel: () -> Void
    let onSaved: (MinderActivity, UUID?) -> Void

    var body: some View {
        Group {
            if let route {
                switch route {
                case .manualTravel:
                    ManualTravelIntakeFlow(
                        selectedDay: selectedDay,
                        onCancel: onCancel,
                        onContinue: { draft in
                            self.route = .reviewedManualTravel(draft)
                        }
                    )
                    .id(route.id)
                default:
                    MinderActivityEditor(
                        activity: route.activity,
                        selectedDay: selectedDay,
                        initialDraft: route.initialDraft,
                        incomingContext: route.incomingContext,
                        onCancel: onCancel,
                        onKeepIncoming: {
                            guard let id = route.incomingContext?.id else { return }
                            onKeepIncoming(id)
                        },
                        onDiscardIncoming: {
                            guard let id = route.incomingContext?.id else { return false }
                            return onDiscardIncoming(id)
                        },
                        onStartManualTravel: onStartManualTravel,
                        onSaved: onSaved
                    )
                    .id(route.id)
                    .interactiveDismissDisabled(route.incomingContext != nil)
                }
            }
        }
    }
}

/// Uses the system's compact fitted presentation for the short review states,
/// while giving iPad a wider form needed for readable review content. The
/// editor keeps its existing scrollable form behavior.
private struct ActivityEditorSheetPresentation: ViewModifier {
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    @ViewBuilder
    func body(content: Content) -> some View {
        if #available(iOS 18.0, *) {
            if horizontalSizeClass == .regular {
                content
                    .frame(minWidth: 720)
                    .presentationSizing(.form)
            } else {
                content.presentationSizing(.fitted)
            }
        } else {
            content
        }
    }
}

private struct RoutinePresentationModifier: ViewModifier {
    @Binding var isLibraryPresented: Bool
    @Binding var target: TodayCardItem?

    let overlays: [MinderOverlay]
    let onApply: (PreparationRoutine, TodayCardItem) -> Void

    func body(content: Content) -> some View {
        content
            .sheet(isPresented: $isLibraryPresented) {
                RoutineLibraryView { _ in }
            }
            .sheet(item: $target) { selectedTarget in
                RoutineSelectionFlow(
                    target: selectedTarget,
                    overlays: overlays,
                    onApply: { routine in
                        onApply(routine, selectedTarget)
                    }
                )
            }
    }

}

private struct RoutineSelectionFlow: View {
    let target: TodayCardItem
    let overlays: [MinderOverlay]
    let onApply: (PreparationRoutine) -> Void

    @State private var selectedRoutine: PreparationRoutine?

    var body: some View {
        RoutineLibraryView(isSelecting: true) { routine in
            selectedRoutine = routine
        }
        .sheet(item: $selectedRoutine) { routine in
            RoutineApplyReviewView(
                routine: routine,
                target: target,
                overlays: overlays,
                onConfirm: {
                    onApply(routine)
                }
            )
        }
    }
}

enum MinderActivityEditorRoute: Identifiable {
    case add
    case addTask
    case reviewedManualTravel(MinderActivityDraft)
    case manualTravel
    case edit(MinderActivity)
    case shared(SharedActivityIncomingContext)

    var id: String {
        switch self {
        case .add: "add"
        case .addTask: "add-task"
        case .reviewedManualTravel(let draft): "manual-travel-draft:\(draft.title)"
        case .manualTravel: "manual-travel"
        case .edit(let activity): "edit:\(activity.id.uuidString)"
        case .shared(let context): "shared:\(context.id.uuidString)"
        }
    }

    var activity: MinderActivity? {
        switch self {
        case .add, .addTask, .reviewedManualTravel: nil
        case .manualTravel: nil
        case .edit(let activity): activity
        case .shared: nil
        }
    }

    var initialDraft: MinderActivityDraft? {
        switch self {
        case .addTask:
            var draft = MinderActivityDraft.new()
            draft.scheduleKind = .task
            return draft
        case .reviewedManualTravel(let draft): return draft
        case .shared(let context): return context.editorDraft
        case .add, .manualTravel, .edit: return nil
        }
    }

    var incomingContext: SharedActivityIncomingContext? {
        if case .shared(let context) = self { return context }
        return nil
    }
}

private enum PendingDetailRoute {
    case importedDetails(ActivityOccurrence)
    case importedAppearance(ActivityOccurrence)
    case importedRemoval(ActivityOccurrence)
    case minderEditor(MinderActivity)
    case routine(TodayCardItem)
    case assistant(AssistantExactTargetRoute)
}

private struct AssistantExactTargetRoute: Identifiable {
    let id = UUID()
    let record: AssistantExactTargetRecord
    let returnItem: TodayCardItem
}

private struct CrossViewConflictReviewRequest: Identifiable {
    let id = UUID()
    let visibleTarget: ExactTargetIdentity
    let requestedRoute: SourceRecoveryRoute
}

private struct PackingChangeNotice {
    let item: String
    let isPacked: Bool
    let change: PackingChange

    var message: String {
        isPacked
            ? "\(item) marked packed."
            : "\(item) marked not packed."
    }
}

private enum PackingChange {
    case calendar(
        activity: ActivityOccurrence,
        previous: MinderOverlaySnapshot?,
        current: MinderOverlaySnapshot
    )
    case minder(activityID: UUID, receipt: MinderActivityChangeReceipt)
}

private struct SaveNotice {
    let activity: ActivityOccurrence
    let change: MinderChange

    var message: String {
        switch change {
        case .saved:
            "Saved to Minder. Family calendar unchanged."
        case .removed:
            "Minder details removed. Packing and completion remain saved. Family calendar unchanged."
        }
    }

}

private enum MinderChange {
    case saved(receipt: MinderOverlayMutationReceipt)
    case removed(receipt: MinderOverlayMutationReceipt)

    var receipt: MinderOverlayMutationReceipt {
        switch self {
        case .saved(let receipt), .removed(let receipt):
            receipt
        }
    }
}

private struct AppearanceChangeNotice {
    enum Change {
        case importedSaved(activity: ActivityOccurrence, receipt: ActivityAppearanceChangeReceipt)
        case importedReset(activity: ActivityOccurrence, receipt: ActivityAppearanceChangeReceipt)
        case minderReset(receipt: MinderActivityAppearanceChangeReceipt, title: String)
    }

    let change: Change

    var message: String {
        switch change {
        case .importedSaved(let activity, _):
            "Emoji and color saved for every \(activity.title) activity in Minder. Calendar events unchanged."
        case .importedReset(let activity, _):
            "Minder defaults restored for every \(activity.title) activity with this exact Calendar identity. Calendar events and other Minder details stayed unchanged."
        case .minderReset(_, let title):
            "Minder defaults restored for \(title). Only its emoji and color changed."
        }
    }

    var targetDescription: String {
        switch change {
        case .importedSaved(let activity, _), .importedReset(let activity, _):
            activity.title
        case .minderReset(_, let title):
            title
        }
    }
}

private struct UnmatchedChangeNotice {
    let change: UnmatchedChange

    var message: String {
        switch change {
        case .kept:
            "Kept as a Minder note. Family calendar unchanged."
        case .removed:
            "Removed from Minder. Family calendar unchanged."
        case .reattached:
            "Saved details attached in Minder. Family calendar unchanged."
        }
    }
}

private enum UnmatchedChange {
    case kept(receipt: MinderOverlayReviewMutationReceipt)
    case removed(receipt: MinderOverlayReviewMutationReceipt)
    case reattached(receipt: OverlayReattachment)
}

private struct PresentationLocalSuggestionClock: LocalSuggestionClock {
    let now: Date
}

private struct AttentionChangeNotice {
    let item: TodayCardItem
    let current: ActivityAttention
    let undo: AttentionChangeUndo

    var message: String {
        "\(item.displayTitle) is now \(current.title.lowercased())."
    }
}

private enum AttentionChangeUndo {
    case calendar(activity: ActivityOccurrence, receipt: MinderOverlayMutationReceipt)
    case minder(activityID: UUID, receipt: MinderActivityChangeReceipt)
    case trip(segment: TripSegment, receipt: TripSegmentAttentionMutationReceipt)
}

private struct ActivityContextChangeNotice {
    let receipt: ActivityContextMutationReceipt

    private var changes: [ActivityContextChange] { receipt.changes }

    var message: String {
        let count = changes.count
        return "Saved local categories for \(count) \(count == 1 ? "activity" : "activities"). Calendar, source, and attention stayed unchanged."
    }

    var targetDescription: String {
        changes.count == 1 ? changes[0].title : "this batch of \(changes.count) activities"
    }
}

private struct FamilyActionButtonStyle: ButtonStyle {
    let background: Color
    let foreground: Color

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.subheadline.weight(.bold))
            .foregroundStyle(foreground)
            .padding(.horizontal, 12)
            .frame(minHeight: MinderLayout.minimumControlHeight)
            .background(background.opacity(configuration.isPressed ? 0.72 : 1), in: RoundedRectangle(cornerRadius: MinderLayout.controlCornerRadius))
            .overlay {
                RoundedRectangle(cornerRadius: MinderLayout.controlCornerRadius)
                    .stroke(Color.minderDivider.opacity(0.75), lineWidth: 1)
            }
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
    }
}

#Preview {
    ContentView(usesPilotFixtures: true)
}
