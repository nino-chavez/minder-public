import Foundation
import UIKit
import UserNotifications

/// The settings surface remains unavailable until the canonical Trusted Day
/// projection publishes one sealed, current candidate. Settings never become a
/// second source of candidates or currentness.
enum TrustedDaySystemDeliverySettingsState: Equatable, Sendable {
    case unavailable
    case off(TrustedDaySystemDeliveryPermission)
    case on

    var label: String {
        switch self {
        case .unavailable: "Unavailable"
        case .off: "Off"
        case .on: "On"
        }
    }
}

enum TrustedDaySystemDeliverySettingsCopy {
    static func footer(_ state: TrustedDaySystemDeliverySettingsState, quietHoursEnabled: Bool = true) -> String {
        switch state {
        case .unavailable:
            "Trusted Day notices are not available in this version. Minder will not ask for notification permission or schedule a notice."
        case .off(.authorized):
            "Permission is allowed, but notices are off. Choose Enable to allow current reviewed notices."
        case .off(.denied):
            "Notifications are denied. Open iPhone Settings to recover access; notices stay off until you enable them."
        case .off:
            "Off by default. Choose Request permission before Minder asks. Notices use only fixed copy and open the current reviewed item."
        case .on:
            quietHoursEnabled ? "Minder can schedule only current reviewed notices outside the reviewed 10 PM–7 AM quiet hours. Turning this off cancels Minder’s pending Trusted Day notices." : "Quiet hours are off. Minder can schedule only current reviewed notices. Turning this off cancels Minder’s pending Trusted Day notices."
        }
    }
}

/// This is the only request path. It is invoked by the settings button, never
/// by app launch, state reads, reconciliation, or notification callbacks.
@MainActor
enum TrustedDaySystemDeliveryPermissionController {
    static func currentState() async -> TrustedDaySystemDeliverySettingsState {
        // Reading settings is deliberately side-effect free: no permission
        // request, notification scheduling, or candidate construction.
        await TrustedDaySystemDeliveryProductionController.state()
    }

    static func requestAuthorizationFromExplicitSettingsTap() async -> TrustedDaySystemDeliverySettingsState {
        await TrustedDaySystemDeliveryProductionController.requestAuthorizationFromExplicitSettingsTap()
    }

    static func openSystemSettings() {
        guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
        UIApplication.shared.open(url)
    }
}

/// A dedicated callback bridge owns no candidate construction and accepts only
/// opaque identifiers from the platform. A future projection mount supplies a
/// coordinator; without one, callbacks are deliberately ignored rather than
/// being journaled as if a notification had been scheduled.
@MainActor
final class TrustedDaySystemDeliveryNotificationBridge {
    private let coordinator: TrustedDaySystemDeliveryCoordinator?

    init(coordinator: TrustedDaySystemDeliveryCoordinator? = nil) {
        self.coordinator = coordinator
    }

    func reconcileOnLaunch(now: Date = .now) {
        if let coordinator { Task { await coordinator.reconcileExpiry(now: now) } }
        TrustedDaySystemDeliveryProductionController.reconcileOnLaunch(now: now)
    }

    func delivered(identifier: String, now: Date = .now) {
        _ = coordinator?.recordPlatformEvent(.delivered, identifier: identifier, now: now)
        TrustedDaySystemDeliveryProductionController.recordPlatformEvent(.delivered, identifier: identifier, now: now)
    }

    func responded(actionIdentifier: String, notificationIdentifier: String, now: Date = .now) {
        let event: TrustedDaySystemDeliveryReceiptKind = actionIdentifier == UNNotificationDismissActionIdentifier ? .dismissed : .opened
        _ = coordinator?.recordPlatformEvent(event, identifier: notificationIdentifier, now: now)
        TrustedDaySystemDeliveryProductionController.recordPlatformEvent(event, identifier: notificationIdentifier, now: now)
    }
}
