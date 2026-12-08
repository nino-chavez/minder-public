//
//  MinderApp.swift
//  Minder
//
//  Created by Nino Chavez on 8/21/26.
//

import SwiftUI
import SwiftData

@main
@MainActor
struct MinderApp: App {
    @UIApplicationDelegateAdaptor(MinderNotificationDelegate.self) private var notificationDelegate
    /// Mounts only device-local authenticated storage. It does not request
    /// location, read a provider, calculate a route, or create review authority.
    private let trustedDayOfflineTransportRuntime = TrustedDayOfflineTransportRuntime.launch()
#if DEBUG
    private let trustedDayDebugSeed = TrustedDayDebugRuntimeSeed.processLaunchSeedIfRequested()

    /// A DEBUG launch takes the Release flag set, so a Calendar fixture renders
    /// Today through the trusted projection production mounts for a connected
    /// calendar (ADR-0020). A scenario seed brings its own flags with its
    /// finished projection. A pilot day stays flags-off: it takes Today from
    /// fixtures and pins the reference clock, so whether its fixture Calendar
    /// receipt mounted a projection would depend on the wall clock.
    private var trustedDayFeatureFlags: TrustedDayFeatureFlags {
        trustedDayDebugSeed?.flags ?? (usesPilotFixtures ? .init() : .calendarTrustMount)
    }
#endif
    private let usesPilotFixtures = {
#if DEBUG
        let arguments = ProcessInfo.processInfo.arguments
        return arguments.contains("-uiTestPilotDay") || arguments.contains("-uiTestAppStoreDay")
#else
        false
#endif
    }()

    private let calendarModel: CalendarSetupModel = {
#if DEBUG
        if let fixtureModel = UITestFixtures.calendarModelIfRequested() {
            return fixtureModel
        }
#endif
        return CalendarSetupModel()
    }()
    private let selectedCommunicationRuntime = SelectedCommunicationRuntime()
    private let businessOperationsRuntime = MinderBusinessOperationsRuntime()
    private let personalSyncOwner = PersonalSyncRuntimeOwner()

    init() {
        // This installs only the local receipt authority. It does not request
        // Calendar/Reminders access, select a source, read a provider, or make
        // task cards visible without exact reviewed adapter evidence.
        _ = TaskSourceLocalAuthorityBootstrap.installIfNeeded()
        PersonalSyncPushRouter.shared.install(owner: personalSyncOwner)
    }

    var sharedModelContainer: ModelContainer = {
        do {
            return try MinderModelContainer.makePersistent()
        } catch {
            fatalError("Could not create ModelContainer: \(error)")
        }
    }()

    var body: some Scene {
        WindowGroup {
            Group {
#if DEBUG
                ContentView(
                    calendarModel: calendarModel,
                    usesPilotFixtures: usesPilotFixtures,
                    trustedDayFeatureFlags: trustedDayFeatureFlags,
                    trustedDayRuntime: trustedDayDebugSeed.map(TrustedDayTodayRuntime.init(debugSeed:)) ?? .init(),
                    selectedCommunicationRuntime: selectedCommunicationRuntime,
                    trustedDayReferenceNow: trustedDayDebugSeed?.now,
                    usesTrustedDayDebugSeed: trustedDayDebugSeed != nil,
                    trustedDayOfflineTransportRuntime: trustedDayOfflineTransportRuntime,
                    businessOperationsRuntime: businessOperationsRuntime,
                    personalSyncOwner: personalSyncOwner
                )
#else
                ContentView(
                    calendarModel: calendarModel,
                    usesPilotFixtures: usesPilotFixtures,
                    trustedDayFeatureFlags: .calendarTrustMount,
                    selectedCommunicationRuntime: selectedCommunicationRuntime,
                    trustedDayOfflineTransportRuntime: trustedDayOfflineTransportRuntime,
                    businessOperationsRuntime: businessOperationsRuntime,
                    personalSyncOwner: personalSyncOwner
                )
#endif
            }
                .preferredColorScheme(.light)
        }
        .modelContainer(sharedModelContainer)
    }
}
