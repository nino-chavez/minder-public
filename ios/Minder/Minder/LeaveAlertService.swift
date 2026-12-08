import CryptoKit
import Foundation
import SwiftData
import UIKit
import UserNotifications

struct LeaveAlertPlan: Equatable, Sendable {
    let occurrenceKey: String
    let notificationIdentifier: String
    let activityTitle: String
    let leaveBy: Date
    let arrivalTarget: Date
    let deliveryDate: Date
    let travelSeconds: TimeInterval
    let estimateCalculatedAt: Date
    let sourceStart: Date
    let destinationFingerprint: String
    let calendarIdentifier: String

    var fingerprint: String {
        "\(notificationIdentifier)|\(Int(deliveryDate.timeIntervalSince1970))|\(Int(travelSeconds))"
    }
}

enum LeaveAlertPlanError: Error, Equatable {
    case activityNotEligible
    case estimateDoesNotMatch
    case estimateDestinationDoesNotMatch
    case estimateArrivalDoesNotMatch
    case readinessEvidenceDoesNotMatch
    case readinessEvidenceStale
    case estimateStale
    case alertTimePassed
}

enum LeaveAlertPlanner {
    static let alertLead: TimeInterval = 5 * 60

    static func plan(
        activity: ActivityOccurrence,
        estimate: TravelEstimate,
        readinessTarget: TravelReadinessTarget? = nil,
        now: Date = .now
    ) throws -> LeaveAlertPlan {
        guard
            activity.sourceStatus == .active,
            !activity.isAllDay,
            activity.end > activity.start,
            activity.start > now,
            let destination = activity.exactDestination
        else {
            throw LeaveAlertPlanError.activityNotEligible
        }
        guard estimate.occurrenceKey == activity.id.occurrenceKey else {
            throw LeaveAlertPlanError.estimateDoesNotMatch
        }
        guard estimate.destinationFingerprint == destination.fingerprintSource else {
            throw LeaveAlertPlanError.estimateDestinationDoesNotMatch
        }
        if let readinessTarget {
            guard readinessTarget.exactTarget.opaqueID == activity.id.occurrenceKey,
                  readinessTarget.destination == destination,
                  estimate.readinessEvidenceSignature == readinessTarget.evidenceSignature else {
                throw LeaveAlertPlanError.readinessEvidenceDoesNotMatch
            }
            guard estimate.expectedArrivalDate == readinessTarget.routeArrivalTarget else {
                throw LeaveAlertPlanError.estimateArrivalDoesNotMatch
            }
            guard readinessTarget.hasCurrentSourceEvidence(at: now) else {
                throw LeaveAlertPlanError.readinessEvidenceStale
            }
        } else {
            guard estimate.readinessEvidenceSignature == nil,
                  estimate.expectedArrivalDate == activity.start.addingTimeInterval(-ActivityTravelModel.defaultArrivalBuffer) else {
                throw LeaveAlertPlanError.estimateArrivalDoesNotMatch
            }
        }
        guard estimate.calculatedAt <= now, !estimate.isStale(at: now) else {
            throw LeaveAlertPlanError.estimateStale
        }

        let leaveBy = estimate.expectedDepartureDate
        let deliveryDate = leaveBy.addingTimeInterval(-alertLead)
        guard deliveryDate > now else { throw LeaveAlertPlanError.alertTimePassed }

        return LeaveAlertPlan(
            occurrenceKey: activity.id.occurrenceKey,
            notificationIdentifier: identifier(for: activity.id.occurrenceKey),
            activityTitle: activity.title,
            leaveBy: leaveBy,
            arrivalTarget: estimate.expectedArrivalDate,
            deliveryDate: deliveryDate,
            travelSeconds: estimate.expectedTravelSeconds,
            estimateCalculatedAt: estimate.calculatedAt,
            sourceStart: activity.start,
            destinationFingerprint: estimate.destinationFingerprint,
            calendarIdentifier: activity.id.calendarIdentifier
        )
    }

    static func identifier(for occurrenceKey: String) -> String {
        let digest = SHA256.hash(data: Data(occurrenceKey.utf8))
        return "minder.leave.v1." + digest.map { String(format: "%02x", $0) }.joined()
    }
}

/// Composes the notification's own copy from data the person can check
/// against reality: the activity, the leave time, the target it works
/// backward from, and when the estimate behind it was taken. A distracted
/// reader on a lock screen gets what they need to judge whether the alert is
/// still true; nothing here explains how Minder computed it.
enum LeaveAlertContent {
    static func make(plan: LeaveAlertPlan) -> (title: String, body: String) {
        let leaveTime = plan.leaveBy.formatted(date: .omitted, time: .shortened)
        let arrivalTime = plan.arrivalTarget.formatted(date: .omitted, time: .shortened)
        let calculatedAt = plan.estimateCalculatedAt.formatted(date: .omitted, time: .shortened)
        return (
            title: "Leave by \(leaveTime) — \(plan.activityTitle)",
            body: "To arrive by \(arrivalTime). Based on Calendar and travel as of \(calculatedAt). If the time moved, open Minder to reset the alert."
        )
    }
}

enum LeaveAlertAuthorization: Equatable {
    case notDetermined
    case allowed
    case denied
}

@MainActor
protocol LeaveAlertScheduling: AnyObject {
    func authorization() async -> LeaveAlertAuthorization
    func requestAuthorization() async throws -> LeaveAlertAuthorization
    func replace(with plan: LeaveAlertPlan) async throws
    func cancel(identifier: String) async
}

@MainActor
final class UserNotificationLeaveAlertScheduler: LeaveAlertScheduling {
    private let center: UNUserNotificationCenter

    init(center: UNUserNotificationCenter = .current()) {
        self.center = center
    }

    func authorization() async -> LeaveAlertAuthorization {
        map(await center.notificationSettings())
    }

    func requestAuthorization() async throws -> LeaveAlertAuthorization {
        _ = try await center.requestAuthorization(options: [.alert, .sound])
        return await authorization()
    }

    func replace(with plan: LeaveAlertPlan) async throws {
        center.removePendingNotificationRequests(withIdentifiers: [plan.notificationIdentifier])
        center.removeDeliveredNotifications(withIdentifiers: [plan.notificationIdentifier])

        let content = UNMutableNotificationContent()
        let composed = LeaveAlertContent.make(plan: plan)
        content.title = composed.title
        content.body = composed.body
        content.sound = .default
        // The tap route (MinderNotificationDelegate.didReceive) reads this
        // back to open the exact activity without a live receipt lookup, so
        // a cold launch from the notification itself still routes correctly.
        content.userInfo = ["occurrenceKey": plan.occurrenceKey]

        let components = Calendar.current.dateComponents(
            [.year, .month, .day, .hour, .minute, .second],
            from: plan.deliveryDate
        )
        let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
        try await center.add(UNNotificationRequest(
            identifier: plan.notificationIdentifier,
            content: content,
            trigger: trigger
        ))
    }

    func cancel(identifier: String) async {
        center.removePendingNotificationRequests(withIdentifiers: [identifier])
        center.removeDeliveredNotifications(withIdentifiers: [identifier])
    }

    private func map(_ settings: UNNotificationSettings) -> LeaveAlertAuthorization {
        switch settings.authorizationStatus {
        case .notDetermined: .notDetermined
        case .authorized where settings.alertSetting == .enabled: .allowed
        case .authorized, .provisional, .ephemeral: .denied
        case .denied: .denied
        @unknown default: .denied
        }
    }
}

@Model
final class LeaveAlertReceipt {
    @Attribute(.unique) var occurrenceKey: String
    var notificationIdentifier: String
    var leaveBy: Date
    var deliveryDate: Date
    var travelSeconds: Double
    var estimateCalculatedAt: Date
    var sourceStart: Date = Date.distantPast
    var destinationFingerprint: String = ""
    var calendarIdentifier: String = ""
    var title: String = ""
    var arrivalTarget: Date = Date.distantPast
    var fingerprint: String
    var updatedAt: Date

    init(plan: LeaveAlertPlan, updatedAt: Date = .now) {
        occurrenceKey = plan.occurrenceKey
        notificationIdentifier = plan.notificationIdentifier
        leaveBy = plan.leaveBy
        deliveryDate = plan.deliveryDate
        travelSeconds = plan.travelSeconds
        estimateCalculatedAt = plan.estimateCalculatedAt
        sourceStart = plan.sourceStart
        destinationFingerprint = plan.destinationFingerprint
        calendarIdentifier = plan.calendarIdentifier
        title = plan.activityTitle
        arrivalTarget = plan.arrivalTarget
        fingerprint = plan.fingerprint
        self.updatedAt = updatedAt
    }

    func replace(with plan: LeaveAlertPlan, updatedAt: Date = .now) {
        notificationIdentifier = plan.notificationIdentifier
        leaveBy = plan.leaveBy
        deliveryDate = plan.deliveryDate
        travelSeconds = plan.travelSeconds
        estimateCalculatedAt = plan.estimateCalculatedAt
        sourceStart = plan.sourceStart
        destinationFingerprint = plan.destinationFingerprint
        calendarIdentifier = plan.calendarIdentifier
        title = plan.activityTitle
        arrivalTarget = plan.arrivalTarget
        fingerprint = plan.fingerprint
        self.updatedAt = updatedAt
    }

    var plan: LeaveAlertPlan {
        LeaveAlertPlan(
            occurrenceKey: occurrenceKey,
            notificationIdentifier: notificationIdentifier,
            activityTitle: title,
            leaveBy: leaveBy,
            arrivalTarget: arrivalTarget,
            deliveryDate: deliveryDate,
            travelSeconds: travelSeconds,
            estimateCalculatedAt: estimateCalculatedAt,
            sourceStart: sourceStart,
            destinationFingerprint: destinationFingerprint,
            calendarIdentifier: calendarIdentifier
        )
    }
}

struct LeaveAlertReceiptSnapshot: Equatable, Sendable {
    let occurrenceKey: String
    let notificationIdentifier: String
    let deliveryDate: Date
    let sourceStart: Date
    let destinationFingerprint: String
    let calendarIdentifier: String

    init(receipt: LeaveAlertReceipt) {
        occurrenceKey = receipt.occurrenceKey
        notificationIdentifier = receipt.notificationIdentifier
        deliveryDate = receipt.deliveryDate
        sourceStart = receipt.sourceStart
        destinationFingerprint = receipt.destinationFingerprint
        calendarIdentifier = receipt.calendarIdentifier
    }

    init(plan: LeaveAlertPlan) {
        occurrenceKey = plan.occurrenceKey
        notificationIdentifier = plan.notificationIdentifier
        deliveryDate = plan.deliveryDate
        sourceStart = plan.sourceStart
        destinationFingerprint = plan.destinationFingerprint
        calendarIdentifier = plan.calendarIdentifier
    }
}

enum LeaveAlertReconciliationHoldReason: Equatable, Sendable {
    case current
    case calendarUnavailable
    case outsideRefreshInterval
}

enum LeaveAlertReconciliationCancellationReason: Equatable, Sendable {
    case expired
    case calendarNoLongerSelected
    case sourceRemoved
    case sourceCanceled
    case sourceStartChanged
    case destinationChanged
    case sourceNoLongerEligible
}

enum LeaveAlertReconciliationDecision: Equatable, Sendable {
    case keep(LeaveAlertReconciliationHoldReason)
    case cancel(LeaveAlertReconciliationCancellationReason)
}

enum LeaveAlertReconciler {
    /// A deselected calendar is an explicit user choice, so its alert is removed.
    /// An unavailable selected calendar is different: its absence cannot confirm a source
    /// change, so the receipt and alert are kept until a bounded refresh can inspect it.
    static func decision(
        receipt: LeaveAlertReceiptSnapshot,
        selectedCalendarIDs: Set<String>,
        unavailableCalendarIDs: Set<String>,
        refreshedInterval: DateInterval?,
        activities: [ActivityOccurrence],
        now: Date = .now
    ) -> LeaveAlertReconciliationDecision {
        guard receipt.deliveryDate > now else { return .cancel(.expired) }
        guard selectedCalendarIDs.contains(receipt.calendarIdentifier) else {
            return .cancel(.calendarNoLongerSelected)
        }
        guard !unavailableCalendarIDs.contains(receipt.calendarIdentifier) else {
            return .keep(.calendarUnavailable)
        }
        guard refreshedInterval?.contains(receipt.sourceStart) == true else {
            return .keep(.outsideRefreshInterval)
        }
        guard let activity = activities.first(where: { $0.id.occurrenceKey == receipt.occurrenceKey }) else {
            return .cancel(.sourceRemoved)
        }
        guard activity.sourceStatus == .active else { return .cancel(.sourceCanceled) }
        guard !activity.isAllDay, activity.end > activity.start, activity.exactDestination != nil else {
            return .cancel(.sourceNoLongerEligible)
        }
        guard activity.start == receipt.sourceStart else { return .cancel(.sourceStartChanged) }
        guard activity.exactDestination?.fingerprintSource == receipt.destinationFingerprint else {
            return .cancel(.destinationChanged)
        }
        return .keep(.current)
    }
}

/// Composes what a canceled leave alert tells the person, in place of the
/// prior single generic sentence. The reconciler already knows the reason;
/// this turns it into the specific fact — the activity, and what changed.
/// `.expired` stays silent: a receipt whose delivery time already passed
/// without ever firing is routine cleanup, not news.
enum LeaveAlertReconciliationCopy {
    static func message(
        for reason: LeaveAlertReconciliationCancellationReason,
        activityTitle: String,
        previousStart: Date,
        currentStart: Date?,
        leaveBy: Date
    ) -> String? {
        func time(_ date: Date) -> String { date.formatted(date: .omitted, time: .shortened) }
        switch reason {
        case .expired:
            return nil
        case .sourceStartChanged:
            let newTime = time(currentStart ?? previousStart)
            return "\(activityTitle) moved from \(time(previousStart)) to \(newTime), so the \(time(leaveBy)) leave alert was canceled. Recalculate to set a new one."
        case .sourceCanceled, .sourceRemoved:
            return "\(activityTitle) was canceled in Calendar, so its leave alert was canceled."
        case .destinationChanged:
            return "\(activityTitle)’s destination changed, so its leave alert was canceled. Recalculate to set a new one."
        case .sourceNoLongerEligible:
            return "\(activityTitle) is no longer eligible for a leave alert, so it was canceled."
        case .calendarNoLongerSelected:
            return "\(activityTitle)’s calendar is no longer selected, so its leave alert was canceled."
        }
    }

    /// One message per canceled activity, each on its own line, rather than a
    /// stack of separate alerts.
    static func summarize(_ messages: [String]) -> String? {
        messages.isEmpty ? nil : messages.joined(separator: "\n")
    }
}

enum LeaveAlertForegroundPresentationDecision: Equatable, Sendable {
    case present
    case suppress(LeaveAlertReconciliationCancellationReason)
}

enum LeaveAlertForegroundPresentation {
    /// Evaluated one second before the receipt's own delivery time. Reusing
    /// `LeaveAlertReconciler.decision` at the real current time would trip its
    /// own expiry guard (`deliveryDate > now`) against every alert that is
    /// legitimately firing right now, since the moment a notification
    /// presents, its delivery time is no longer in the future. This keeps
    /// every other guard identical while sidestepping that one.
    static func decide(
        receipt: LeaveAlertReceiptSnapshot,
        selectedCalendarIDs: Set<String>,
        unavailableCalendarIDs: Set<String>,
        refreshedInterval: DateInterval?,
        activities: [ActivityOccurrence]
    ) -> LeaveAlertForegroundPresentationDecision {
        switch LeaveAlertReconciler.decision(
            receipt: receipt,
            selectedCalendarIDs: selectedCalendarIDs,
            unavailableCalendarIDs: unavailableCalendarIDs,
            refreshedInterval: refreshedInterval,
            activities: activities,
            now: receipt.deliveryDate.addingTimeInterval(-1)
        ) {
        case .keep:
            .present
        case .cancel(let reason):
            .suppress(reason)
        }
    }
}

/// A dedicated callback bridge for the one leave-alert question the platform
/// delegate cannot answer on its own: whether a firing alert still matches
/// its Calendar source. It holds no calendar model and constructs no
/// candidate; it only asks the currently registered handler. Without one —
/// the app launched cold from the notification itself, or ContentView has
/// not registered yet — it presents, and the tap route corrects it instead
/// of guessing.
@MainActor
final class LeaveAlertForegroundVerifier {
    static let shared = LeaveAlertForegroundVerifier()

    private var handler: ((String) async -> Bool)?

    func install(handler: @escaping (String) async -> Bool) {
        self.handler = handler
    }

    func shouldPresent(identifier: String) async -> Bool {
        guard identifier.hasPrefix("minder.leave.v1."), let handler else { return true }
        return await handler(identifier)
    }
}

final class MinderNotificationDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    private let trustedDaySystemDeliveryBridge = TrustedDaySystemDeliveryNotificationBridge()

    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        trustedDaySystemDeliveryBridge.reconcileOnLaunch()
        return true
    }

    func application(
        _ application: UIApplication,
        didReceiveRemoteNotification userInfo: [AnyHashable: Any],
        fetchCompletionHandler completionHandler: @escaping (UIBackgroundFetchResult) -> Void
    ) {
        // CloudKit coalesces pushes. This routes only the opaque notification
        // signal to the app-scoped owner and completes promptly; no content is
        // parsed, stored, or disclosed here.
        completionHandler(PersonalSyncPushRouter.shared.route(userInfo: userInfo) ? .newData : .noData)
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        trustedDaySystemDeliveryBridge.delivered(identifier: notification.request.identifier)
        guard await LeaveAlertForegroundVerifier.shared.shouldPresent(identifier: notification.request.identifier) else {
            return []
        }
        return [.banner, .list, .sound]
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse
    ) async {
        trustedDaySystemDeliveryBridge.responded(
            actionIdentifier: response.actionIdentifier,
            notificationIdentifier: response.notification.request.identifier
        )
        // Route the same way a widget tap does: the notification carries its
        // own occurrence key, so this works even on a cold launch, before
        // ContentView has a live receipt query to consult.
        if let occurrenceKey = response.notification.request.content.userInfo["occurrenceKey"] as? String,
           let url = MinderWidgetDeepLink(source: .calendar, activityID: occurrenceKey).url {
            _ = await UIApplication.shared.open(url)
        }
    }
}

enum LeaveAlertReceiptStore {
    static func receipt(for occurrenceKey: String, in context: ModelContext) throws -> LeaveAlertReceipt? {
        try context.fetch(FetchDescriptor<LeaveAlertReceipt>())
            .first { $0.occurrenceKey == occurrenceKey }
    }

    static func save(_ plan: LeaveAlertPlan, in context: ModelContext) throws {
        if let existing = try receipt(for: plan.occurrenceKey, in: context) {
            existing.replace(with: plan)
        } else {
            context.insert(LeaveAlertReceipt(plan: plan))
        }
        try context.save()
    }

    static func remove(for occurrenceKey: String, in context: ModelContext) throws {
        if let existing = try receipt(for: occurrenceKey, in: context) {
            context.delete(existing)
            try context.save()
        }
    }
}
