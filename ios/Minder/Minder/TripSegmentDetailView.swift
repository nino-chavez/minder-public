import SwiftUI
import SwiftData

/// Details for a persisted reviewed Trip segment. Lodging handoffs remain
/// local until the person confirms the exact address or number a second time.
struct TripSegmentDetailView: View {
    let segment: TripSegment
    private let injectedActionExecutor: ((URL) -> Void)?
    private let injectedCopyExecutor: ((String) -> Void)?
    private let askMinder: (() -> Void)?

    @Environment(\.openURL) private var openURL
    @Query private var sourceReferences: [TripTravelSourceReference]
    @State private var handoffFlow: TripSafeActionReviewFlow
    @State private var confirmationPresentation: TripSafeActionConfirmationPresentation?

    init(
        segment: TripSegment,
        actionExecutor: ((URL) -> Void)? = nil,
        copyExecutor: ((String) -> Void)? = nil,
        askMinder: (() -> Void)? = nil,
        handoffFlow: TripSafeActionReviewFlow = .init()
    ) {
        self.segment = segment
        injectedActionExecutor = actionExecutor
        injectedCopyExecutor = copyExecutor
        self.askMinder = askMinder
        _handoffFlow = State(initialValue: handoffFlow)
    }

    var body: some View {
        List {
            Section("Reviewed Trip") {
                LabeledContent("Segment", value: segment.kind == .lodging ? "Lodging" : "Flight")
                LabeledContent("Title", value: segment.title)
                // The card no longer carries the source line (faf1f08b), so the reviewed
                // provider has to stay visible here.
                if let provider = segment.provider {
                    LabeledContent("Provider", value: provider.rawValue.capitalized)
                        .accessibilityIdentifier("trip-detail-provider")
                }
                if let propertyName = nonEmpty(segment.propertyName) {
                    LabeledContent("Property", value: propertyName)
                }
                LabeledContent("Source timezone", value: segment.startTimeZoneIdentifier)
            }

            if segment.kind == .lodging {
                Section {
                    lodgingActionRows
                } header: {
                    Text("Reviewed lodging handoffs")
                } footer: {
                    Text("Minder uses only the reviewed address or number shown here. It does not look up a place, provider, or reservation.")
                }
            }

            if let sourceURL = exactSharedSourceURL {
                Section("Original source") {
                    Link(destination: sourceURL) {
                        Label(sourceLinkTitle(for: sourceURL), systemImage: "arrow.up.right")
                    }
                    .frame(minHeight: 44)
                    .accessibilityLabel(sourceLinkTitle(for: sourceURL))
                    .accessibilityHint("Opens the exact HTTPS link that was explicitly shared")
                    .accessibilityIdentifier("trip-open-source")
                }
            }

            if let askMinder {
                Section("Local help") {
                    Button("Ask Minder", action: askMinder)
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                        .accessibilityHint("Reviews a local-only fixture proposal for this exact trip segment. Nothing is sent or saved.")
                        .accessibilityIdentifier("trip-ask-minder")
                }
            }

            Section("Privacy") {
                Text("Reviewed Trip details stay in Minder. These controls do not save a change or write Calendar.")
            }
        }
        .scrollContentBackground(.hidden)
        .background(Color.minderCanvas)
        .navigationTitle("Trip details")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $confirmationPresentation) { presentation in
            TripSafeActionConfirmationView(
                confirmation: presentation.confirmation,
                onConfirm: confirm,
                onCancel: cancelConfirmation,
                onCopy: copy
            )
        }
        .onChange(of: segment.lodgingAddress) { _, _ in
            handoffFlow.refreshReviewIdentity()
        }
        .onChange(of: segment.lodgingPhone) { _, _ in
            handoffFlow.refreshReviewIdentity()
        }
    }

    @ViewBuilder
    private var lodgingActionRows: some View {
        if let address = nonEmpty(segment.lodgingAddress) {
            Button("Directions") {
                prepare(.directions, reviewedValue: address)
            }
            .frame(minHeight: 44)
            .accessibilityLabel("Directions for reviewed address \(address)")
            .accessibilityHint("Shows the exact address and asks for a second confirmation before opening Maps")
            .accessibilityIdentifier("trip-directions")
        } else {
            unavailableRow("Directions unavailable", message: "No reviewed lodging address was saved.")
        }

        if let phone = nonEmpty(segment.lodgingPhone) {
            Button("Call") {
                prepare(.call, reviewedValue: phone)
            }
            .frame(minHeight: 44)
            .accessibilityLabel("Call reviewed number \(phone)")
            .accessibilityHint("Shows the exact number and asks for a second confirmation before starting a call")
            .accessibilityIdentifier("trip-call")
        } else {
            unavailableRow("Call unavailable", message: "No reviewed lodging phone number was saved.")
        }
    }

    private func unavailableRow(_ title: String, message: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Label(title, systemImage: "exclamationmark.triangle")
            Text(message)
                .font(.subheadline)
                .foregroundStyle(.minderSecondaryInk)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(title == "Directions unavailable" ? "trip-directions-unavailable" : "trip-call-unavailable")
    }

    private var exactSharedSourceURL: URL? {
        TripTravelSourceReference.latestExact(
            in: sourceReferences,
            allowedIDs: Set(segment.sourceReferenceIDs)
        )?.exactSharedHTTPSURL
    }

    private func nonEmpty(_ value: String?) -> String? {
        guard let value else { return nil }
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    private func sourceLinkTitle(for url: URL) -> String {
        guard let host = url.host?.trimmingCharacters(in: .whitespacesAndNewlines), !host.isEmpty else {
            return "Open original source"
        }
        return "Open \(host.hasPrefix("www.") ? String(host.dropFirst(4)) : host)"
    }

    private func prepare(_ action: ReviewedTravelHandoffAction, reviewedValue: String) {
        guard case .prepared(let confirmation) = handoffFlow.prepare(action: action, reviewedValue: reviewedValue) else { return }
        confirmationPresentation = .init(confirmation: confirmation)
    }

    private func confirm() -> TripSafeActionFlowResult {
        handoffFlow.confirm(currentReviewedValue: reviewedValue(for: handoffFlow.confirmation?.action)) { url in
            if let injectedActionExecutor {
                injectedActionExecutor(url)
            } else {
                openURL(url)
            }
        }
    }

    private func cancelConfirmation() {
        _ = handoffFlow.cancel()
        confirmationPresentation = nil
    }

    private func copy(_ target: String) {
        if let injectedCopyExecutor {
            injectedCopyExecutor(target)
        } else {
            UIPasteboard.general.string = target
        }
    }

    private func reviewedValue(for action: ReviewedTravelHandoffAction?) -> String {
        switch action {
        case .directions:
            segment.lodgingAddress ?? ""
        case .call:
            segment.lodgingPhone ?? ""
        case nil:
            ""
        }
    }
}

private struct TripSafeActionConfirmationPresentation: Identifiable {
    let confirmation: ReviewedTravelHandoffConfirmation
    let id = UUID()
}
