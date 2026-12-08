import SwiftData
import SwiftUI
import UIKit

struct TravelGuidanceView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.openURL) private var openURL
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Query private var receipts: [LeaveAlertReceipt]
    @Bindable var travelModel: ActivityTravelModel
    let activity: ActivityOccurrence
    let foregroundColor: Color
    let onChooseMapPlace: (() -> Void)?
    let readinessTarget: TravelReadinessTarget?
    let showsDestinationRepair: Bool

    @State private var showsLocationExplanation = false
    @State private var proposedAlert: ProposedLeaveAlert?
    @State private var showsRemoveAlertConfirmation = false
    @State private var statusMessage: String?
    @State private var operationError: String?
    private let scheduler = UserNotificationLeaveAlertScheduler()

    init(
        travelModel: ActivityTravelModel,
        activity: ActivityOccurrence,
        foregroundColor: Color,
        onChooseMapPlace: (() -> Void)?,
        readinessTarget: TravelReadinessTarget? = nil,
        showsDestinationRepair: Bool = true
    ) {
        self.travelModel = travelModel
        self.activity = activity
        self.foregroundColor = foregroundColor
        self.onChooseMapPlace = onChooseMapPlace
        self.readinessTarget = readinessTarget
        self.showsDestinationRepair = showsDestinationRepair
    }

    private var receipt: LeaveAlertReceipt? {
        receipts.first { $0.occurrenceKey == activity.id.occurrenceKey }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if case .current = travelModel.state {
                TimelineView(.periodic(from: .now, by: 30)) { context in
                    stateContent(at: context.date)
                }
            } else {
                stateContent(at: .now)
            }

            if let statusMessage {
                Text(statusMessage)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .accessibilityIdentifier("leave-alert-status")
            }
        }
        .foregroundStyle(foregroundColor)
        .task(id: activityStateKey) {
            travelModel.resetIfNeeded(for: activity, readinessTarget: readinessTarget)
        }
        .alert("Use your location once?", isPresented: $showsLocationExplanation) {
            Button("Calculate travel time") {
                Task { await calculateTravel() }
            }
            Button("Not now", role: .cancel) {}
        } message: {
            Text("Minder uses your current location for this estimate only. It does not track or save your location.")
        }
        .alert(
            "Set leave alert?",
            isPresented: Binding(
                get: { proposedAlert != nil },
                set: { if !$0 { proposedAlert = nil } }
            ),
            presenting: proposedAlert
        ) { proposal in
            Button("Set alert") { Task { await schedule(proposal) } }
            Button("Cancel", role: .cancel) { proposedAlert = nil }
        } message: { proposal in
            Text("Minder will alert you at \(proposal.plan.deliveryDate.formatted(date: .omitted, time: .shortened)) to leave by \(proposal.plan.leaveBy.formatted(date: .omitted, time: .shortened)).")
        }
        .alert("Minder couldn’t set that alert", isPresented: Binding(
            get: { operationError != nil },
            set: { if !$0 { operationError = nil } }
        )) {
            if operationError?.contains("Notifications are off") == true {
                Button("Open Settings") { openNotificationSettings() }
            }
            Button("Done", role: .cancel) {}
        } message: {
            Text(operationError ?? "Try again.")
        }
        .confirmationDialog(
            "Cancel leave alert?",
            isPresented: $showsRemoveAlertConfirmation,
            titleVisibility: .visible
        ) {
            Button("Cancel alert", role: .destructive) {
                Task { await removeAlert() }
            }
            Button("Keep alert", role: .cancel) {}
        } message: {
            if let receipt {
                Text("The alert scheduled for \(receipt.deliveryDate.formatted(date: .omitted, time: .shortened)) will be canceled. Minder can’t reliably restore it after removal.")
            }
        }
        .onDisappear { travelModel.cancel() }
    }

    @ViewBuilder
    private func stateContent(at now: Date) -> some View {
        switch travelModel.state {
        case .calculating:
            HStack(spacing: 10) {
                ProgressView()
                Text("Checking travel time…")
            }
            .frame(minHeight: 44)

        case .current(let estimate) where !estimate.isStale(at: now):
            estimateContent(estimate, now: now)

        case .current:
            Label("Travel estimate is out of date", systemImage: "clock.badge.exclamationmark")
                .font(.subheadline.weight(.semibold))
            actionRow(calculateLabel: "Recalculate")

        case .unavailable(.noExactDestination):
            if showsDestinationRepair {
                VStack(alignment: .leading, spacing: 6) {
                    let hasLocationName = activity.locationName?
                        .trimmingCharacters(in: .whitespacesAndNewlines)
                        .isEmpty == false
                    if !hasLocationName {
                        Label("Destination needed for directions", systemImage: "mappin.slash")
                            .font(.subheadline.weight(.semibold))
                    }
                    if let onChooseMapPlace {
                        Button(action: onChooseMapPlace) {
                            Label("Choose map place", systemImage: "map")
                        }
                        .buttonStyle(.bordered)
                        .frame(minHeight: 44)
                        .accessibilityHint("Finds Apple Maps places for the exact Calendar location, then asks you to choose one")
                        .accessibilityIdentifier("travel-choose-map-place")
                    }
                }
            }

        case .unavailable(.locationDenied):
            VStack(alignment: .leading, spacing: 8) {
                Label("Location permission is denied. Enable it in Settings to calculate travel time.", systemImage: "location.slash")
                    .font(.subheadline)
                Button("Open Settings") { openAppSettings() }
                    .buttonStyle(.borderedProminent)
                    .tint(.minderViolet)
                    .controlSize(.large)
            }

        case .unavailable(.locationRestricted):
            Label("Location access is restricted on this iPhone, so Minder can’t calculate travel time.", systemImage: "location.slash")
                .font(.subheadline)

        case .unavailable(.locationServicesDisabled):
            Label("Location Services are unavailable on this iPhone, so Minder can’t calculate travel time.", systemImage: "location.slash")
                .font(.subheadline)

        case .unavailable(.insufficientLocationAccuracy):
            Label("Minder couldn’t get an accurate enough location for this estimate.", systemImage: "location.viewfinder")
                .font(.subheadline)
            actionRow(calculateLabel: "Try again")

        case .unavailable(.locationUnavailable):
            Label("Minder couldn’t get your current location for this estimate.", systemImage: "location.slash")
                .font(.subheadline)
            actionRow(calculateLabel: "Try again")

        case .unavailable(.routeUnavailable):
            Label("Apple Maps couldn’t estimate a driving route right now.", systemImage: "exclamationmark.triangle")
                .font(.subheadline)
            actionRow(calculateLabel: "Try again")

        case .unavailable(.readinessTargetMismatch):
            Label("The reviewed flight or airport changed. Review the travel plan before calculating again.", systemImage: "exclamationmark.triangle")
                .font(.subheadline)

        case .unavailable(.readinessEvidenceStale):
            Label("The flight details are out of date. Refresh the source before using this leave time.", systemImage: "clock.badge.exclamationmark")
                .font(.subheadline)

        case .unavailable(.locationPermissionNeeded), .notCalculated:
            actionRow(calculateLabel: "Calculate travel time")
        }
    }

    @ViewBuilder
    private func estimateContent(_ estimate: TravelEstimate, now: Date) -> some View {
        if !estimateMatchesCurrentTarget(estimate) {
            VStack(alignment: .leading, spacing: 8) {
                Label("The activity or reviewed travel plan changed. Recalculate before using this leave time.", systemImage: "exclamationmark.triangle")
                    .font(.subheadline.weight(.semibold))
                actionRow(calculateLabel: "Recalculate")
            }
        } else {
            VStack(alignment: .leading, spacing: 8) {
                Label(
                    "\(leaveCountdown(estimate.expectedDepartureDate, now: now)) · \(estimate.expectedDepartureDate.formatted(date: .omitted, time: .shortened))",
                    systemImage: "car.fill"
                )
                .font(.headline)

                Text("Source: Apple Maps · calculated \(estimate.calculatedAt.formatted(.relative(presentation: .named)))")
                    .font(.subheadline)
                if let readinessTarget {
                    TravelReadinessSummaryView(target: readinessTarget, estimate: estimate)
                } else {
                    Text("\(driveMinutes(estimate.expectedTravelSeconds)) min drive · arrival buffer: 5 minutes")
                        .font(.subheadline)
                }

                adaptiveActionLayout {
                    estimateActions(estimate)
                }
                .controlSize(.large)
            }
        }
    }

    @ViewBuilder
    private func estimateActions(_ estimate: TravelEstimate) -> some View {
        if receipt == nil {
            Button {
                prepareAlert(estimate)
            } label: {
                Label("Set alert", systemImage: "bell.badge")
                    .fixedSize(horizontal: true, vertical: false)
            }
            .buttonStyle(.borderedProminent)
            .tint(.minderViolet)

            mapsButton
        } else {
            Button {
                prepareAlert(estimate)
            } label: {
                Label("Update alert", systemImage: "bell.badge")
                    .fixedSize(horizontal: true, vertical: false)
            }
            .buttonStyle(.borderedProminent)
            .tint(.minderViolet)

            mapsButton

            Button(role: .destructive) {
                showsRemoveAlertConfirmation = true
            } label: {
                Label("Cancel alert", systemImage: "bell.slash")
                    .fixedSize(horizontal: true, vertical: false)
            }
            .buttonStyle(.borderless)
            .frame(minHeight: 44)
            .accessibilityLabel("Cancel leave alert scheduled for \(receipt?.deliveryDate.formatted(date: .omitted, time: .shortened) ?? "the scheduled time")")
            .accessibilityHint("Asks before canceling this notification")
            .accessibilityIdentifier("cancel-leave-alert")
        }
    }

    private var mapsButton: some View {
        Button {
            _ = travelModel.openInMaps(for: activity)
        } label: {
            Label("Maps", systemImage: "map")
                .fixedSize(horizontal: true, vertical: false)
        }
        .buttonStyle(.bordered)
        .accessibilityLabel(openMapsAccessibilityLabel)
    }

    private func actionRow(calculateLabel: String) -> some View {
        adaptiveActionLayout {
            calculationActions(calculateLabel: calculateLabel)
        }
        .controlSize(.large)
    }

    private func adaptiveActionLayout<Content: View>(
        @ViewBuilder content: () -> Content
    ) -> some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
            : AnyLayout(HStackLayout(spacing: 10))
        return layout {
            content()
        }
    }

    @ViewBuilder
    private func calculationActions(calculateLabel: String) -> some View {
        Button(calculateLabel) {
            if travelModel.locationAuthorization == .notDetermined {
                showsLocationExplanation = true
            } else {
                Task { await calculateTravel() }
            }
        }
        .buttonStyle(.borderedProminent)
        .tint(.minderViolet)

        if activity.exactDestination != nil {
            Button {
                _ = travelModel.openInMaps(for: activity)
            } label: {
                Label("Maps", systemImage: "map")
                    .fixedSize(horizontal: true, vertical: false)
            }
            .buttonStyle(.bordered)
            .accessibilityLabel(openMapsAccessibilityLabel)
        }
    }

    private func prepareAlert(_ estimate: TravelEstimate) {
        do {
            proposedAlert = ProposedLeaveAlert(
                plan: try LeaveAlertPlanner.plan(
                    activity: activity,
                    estimate: estimate,
                    readinessTarget: readinessTarget
                ),
                estimate: estimate
            )
        } catch LeaveAlertPlanError.alertTimePassed {
            operationError = "The alert time has already passed. Recalculate closer to a later activity."
        } catch {
            operationError = "Recalculate the travel time before setting an alert."
        }
    }

    private func schedule(_ proposal: ProposedLeaveAlert) async {
        proposedAlert = nil
        let plan: LeaveAlertPlan
        do {
            plan = try LeaveAlertPlanner.plan(
                activity: activity,
                estimate: proposal.estimate,
                readinessTarget: readinessTarget,
                now: .now
            )
        } catch {
            operationError = "This activity changed or the travel estimate is no longer current. Recalculate before setting an alert."
            return
        }

        do {
            var authorization = await scheduler.authorization()
            if authorization == .notDetermined {
                authorization = try await scheduler.requestAuthorization()
            }
            guard authorization == .allowed else {
                operationError = "Notifications are off. You can enable them in Settings."
                return
            }
            try await scheduler.replace(with: plan)
            do {
                try LeaveAlertReceiptStore.save(plan, in: modelContext)
            } catch {
                await scheduler.cancel(identifier: plan.notificationIdentifier)
                throw error
            }
            statusMessage = "Alert set for \(plan.deliveryDate.formatted(date: .omitted, time: .shortened))."
        } catch {
            operationError = "The alert wasn’t saved. Try again."
        }
    }

    private func removeAlert() async {
        guard let receipt else { return }
        await scheduler.cancel(identifier: receipt.notificationIdentifier)
        do {
            try LeaveAlertReceiptStore.remove(for: activity.id.occurrenceKey, in: modelContext)
            statusMessage = "Leave alert canceled."
        } catch {
            operationError = "The alert was removed from Notification Center, but Minder couldn’t update its local record."
        }
    }

    private func driveMinutes(_ seconds: TimeInterval) -> Int {
        max(1, Int((seconds / 60).rounded()))
    }

    private var activityStateKey: String {
        [
            activity.id.occurrenceKey,
            String(Int(activity.start.timeIntervalSince1970)),
            activity.exactDestination?.fingerprintSource ?? "none",
            readinessTarget?.evidenceSignature ?? "ordinary"
        ].joined(separator: "|")
    }

    private func calculateTravel() async {
        if let readinessTarget {
            await travelModel.calculate(for: activity, readinessTarget: readinessTarget)
        } else {
            await travelModel.calculate(for: activity)
        }
    }

    private func estimateMatchesCurrentTarget(_ estimate: TravelEstimate) -> Bool {
        guard estimate.occurrenceKey == activity.id.occurrenceKey,
              estimate.destinationFingerprint == activity.exactDestination?.fingerprintSource else {
            return false
        }
        guard let readinessTarget else {
            return estimate.readinessEvidenceSignature == nil
                && estimate.expectedArrivalDate == activity.start.addingTimeInterval(-ActivityTravelModel.defaultArrivalBuffer)
        }
        return readinessTarget.hasCurrentSourceEvidence(at: .now)
            && estimate.readinessEvidenceSignature == readinessTarget.evidenceSignature
            && estimate.readinessMilestone == readinessTarget.milestone
            && estimate.expectedArrivalDate == readinessTarget.routeArrivalTarget
    }

    private var openMapsAccessibilityLabel: String {
        "Open \(activity.exactDestination?.name ?? "destination") in Apple Maps"
    }

    private func leaveCountdown(_ date: Date, now: Date) -> String {
        let minutes = Int((date.timeIntervalSince(now) / 60).rounded(.up))
        if minutes <= 0 { return "Leave now" }
        return "Leave in \(minutes) min"
    }

    private func openAppSettings() {
        guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
        openURL(url)
    }

    private func openNotificationSettings() {
        let value: String
        if #available(iOS 16.0, *) {
            value = UIApplication.openNotificationSettingsURLString
        } else {
            value = UIApplication.openSettingsURLString
        }
        guard let url = URL(string: value) else { return }
        openURL(url)
    }
}

private struct ProposedLeaveAlert {
    let plan: LeaveAlertPlan
    let estimate: TravelEstimate
}
