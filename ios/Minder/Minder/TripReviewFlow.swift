import SwiftData
import SwiftUI

/// The second, explicit review required before a parsed travel item becomes a
/// local Trip segment. It never infers a source timezone from parsed prose.
struct TripReviewFlow: View {
    let review: ManualTravelIntakeReview
    let onCancel: () -> Void
    let onCompletedReview: () -> Void

    @Environment(\.modelContext) private var modelContext
    @Query(sort: \Trip.createdAt) private var trips: [Trip]
    @State private var title: String
    @State private var destination: TripDestinationSelection = .newTrip
    @State private var startWallTime: Date?
    @State private var endWallTime: Date?
    @State private var startTimeZoneIdentifier = ""
    @State private var endTimeZoneIdentifier = ""
    @State private var saveError: String?
    @State private var updateRequest: TripUpdateReviewRequest?
    @State private var completion = TripReviewCompletionCoordinator()
    @State private var showsDiscardConfirmation = false
    @AccessibilityFocusState private var errorFocused: Bool

    init(
        review: ManualTravelIntakeReview,
        onCancel: @escaping () -> Void,
        onCompletedReview: @escaping () -> Void
    ) {
        self.review = review
        self.onCancel = onCancel
        self.onCompletedReview = onCompletedReview
        _title = State(initialValue: TravelIntakePresentation.proposedTitle(for: review.proposal) ?? "Travel")
    }

    var body: some View {
        NavigationStack {
            Form {
                if let saveError {
                    Section {
                        Label(saveError, systemImage: "exclamationmark.triangle.fill")
                            .foregroundStyle(.red)
                            .accessibilityFocused($errorFocused)
                            .accessibilityIdentifier("trip-review-error")
                    }
                }

                if let receipt = completion.receipt {
                    Section("Saved") {
                        Label("Saved to this Trip", systemImage: "checkmark.circle.fill")
                            .foregroundStyle(.green)
                            .accessibilityIdentifier("trip-review-saved-receipt")
                        Text("Trip \(receipt.tripID.uuidString.lowercased()) · segment \(receipt.segmentID.uuidString.lowercased())")
                            .font(.footnote)
                            .textSelection(.enabled)
                            .accessibilityIdentifier("trip-review-saved-identities")
                        Text("This reviewed segment is saved once. Close this receipt to return to Today.")
                            .font(.footnote)
                    }
                }

                Section("Recognized details") {
                    TravelReviewFactsView(proposal: review.proposal)
                }

                Section {
                    Button(action: selectNewTrip) {
                        TripDestinationLabel(title: "Create a new Trip", isSelected: destination == .newTrip)
                    }
                    .frame(minHeight: 44)
                    .accessibilityLabel("Create a new Trip")
                    .accessibilityHint("Selects a new Trip as the destination for this reviewed segment")
                    .accessibilityValue(destination == .newTrip ? "Selected" : "Not selected")
                    .accessibilityIdentifier("trip-destination-new")

                    ForEach(trips) { trip in
                        Button {
                            destination = .existingTrip(trip.id)
                        } label: {
                            TripDestinationLabel(title: trip.title, isSelected: destination == .existingTrip(trip.id))
                        }
                        .frame(minHeight: 44)
                        .accessibilityLabel("Add to existing Trip, \(trip.title)")
                        .accessibilityValue(destination == .existingTrip(trip.id) ? "Selected" : "Not selected")
                        .accessibilityIdentifier("trip-destination-existing-\(trip.id.uuidString)")
                    }
                } header: {
                    Text("Add a destination")
                } footer: {
                    Text("Choose one exact Trip by its saved identity, or explicitly create a new one. Minder never matches Trips by title.")
                }

                Section {
                    TextField("Trip title", text: $title)
                        .accessibilityIdentifier("trip-review-title")
                } header: {
                    Text("Segment")
                } footer: {
                    Text("This saves a reviewed local segment. Minder does not write Calendar or change the source app.")
                }

                Section {
                    optionalDatePicker(
                        "Start date and time",
                        value: $startWallTime,
                        defaultValue: .now,
                        setIdentifier: "set-trip-start",
                        pickerIdentifier: "trip-start"
                    )
                    timezoneField("Start timezone (IANA ID)", text: $startTimeZoneIdentifier, identifier: "trip-start-timezone")
                    optionalDatePicker(
                        "End date and time",
                        value: $endWallTime,
                        defaultValue: .now.addingTimeInterval(3_600),
                        setIdentifier: "set-trip-end",
                        pickerIdentifier: "trip-end"
                    )
                    timezoneField("End timezone (IANA ID)", text: $endTimeZoneIdentifier, identifier: "trip-end-timezone")
                } header: {
                    Text("Reviewed schedule")
                } footer: {
                    Text("Enter the timezone printed by the travel source, for example America/Chicago. Minder stops instead of guessing dates, timezones, or a matching Trip.")
                }

                Section {
                    Button("Discard Trip review", role: .destructive, action: requestCancel)
                        .accessibilityIdentifier("discard-trip-review")
                }
            }
            .scrollContentBackground(.hidden)
            .background(Color.minderCanvas)
            .navigationTitle("Review Trip")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    if completion.canClose {
                        Button("Done", action: onCompletedReview)
                            .accessibilityIdentifier("close-trip-review-receipt")
                    } else {
                        Button("Cancel", action: requestCancel)
                            .accessibilityIdentifier("cancel-trip-review")
                    }
                }
            }
            .sheet(item: $updateRequest) { request in
                TravelUpdateReviewFlow(
                    proposal: request.proposal,
                    draft: request.draft,
                    onCancel: { updateRequest = nil },
                    onAccepted: { receipt in
                        updateRequest = nil
                        recordSavedReceipt(receipt)
                    }
                )
            }
            .confirmationDialog(
                "Discard your Trip changes?",
                isPresented: $showsDiscardConfirmation,
                titleVisibility: .visible
            ) {
                Button("Discard changes", role: .destructive, action: onCancel)
                Button("Keep editing", role: .cancel) {}
            } message: {
                Text("Your Trip changes have not been saved.")
            }
            .safeAreaInset(edge: .bottom) {
                Button(completion.canSubmit ? "Save reviewed Trip" : "Trip saved", action: save)
                    .buttonStyle(MinderPrimaryButtonStyle())
                    .padding(.horizontal)
                    .padding(.vertical, 8)
                    .background(Color.minderCanvas)
                    .accessibilityIdentifier("save-reviewed-trip")
                    .disabled(!completion.canSubmit)
            }
        }
        .interactiveDismissDisabled(!completion.canClose && hasUnsavedChanges)
    }

    @ViewBuilder
    private func optionalDatePicker(
        _ label: String,
        value: Binding<Date?>,
        defaultValue: Date,
        setIdentifier: String,
        pickerIdentifier: String
    ) -> some View {
        if let date = value.wrappedValue {
            DatePicker(label, selection: Binding(
                get: { date },
                set: { value.wrappedValue = $0 }
            ), displayedComponents: [.date, .hourAndMinute])
            .accessibilityIdentifier(pickerIdentifier)
            Button("Clear \(label)", role: .destructive) { value.wrappedValue = nil }
                .frame(minHeight: 44)
        } else {
            Button("Set \(label)") { value.wrappedValue = defaultValue }
                .frame(minHeight: 44)
                .accessibilityIdentifier(setIdentifier)
        }
    }

    private func timezoneField(_ label: String, text: Binding<String>, identifier: String) -> some View {
        TextField(label, text: text)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .accessibilityIdentifier(identifier)
    }

    private func save() {
        guard completion.canSubmit, updateRequest == nil else { return }
        guard let startWallTime, let endWallTime else {
            fail("Set both date and time values before saving.")
            return
        }
        do {
            let start = try ReviewedWallTimeResolver.resolve(
                startWallTime,
                timeZoneIdentifier: startTimeZoneIdentifier
            )
            let end = try ReviewedWallTimeResolver.resolve(
                endWallTime,
                timeZoneIdentifier: endTimeZoneIdentifier
            )
            // Reviewed start and end can each be valid wall times yet describe no time at
            // all once their timezones apply; say so instead of blaming the format.
            guard end.instant > start.instant else {
                fail("End time must be after start time.")
                return
            }
            let draft = try TripSegmentDraft(
                review: review,
                title: title,
                startInstant: start.instant,
                endInstant: end.instant,
                startTimeZoneIdentifier: startTimeZoneIdentifier,
                endTimeZoneIdentifier: endTimeZoneIdentifier,
                reviewedStartWallTime: start.canonicalValue,
                reviewedEndWallTime: end.canonicalValue
            )
            switch try TripReviewSubmission.submit(draft, destination: destination, in: modelContext) {
            case .saved(let tripID, let segmentID):
                recordSavedReceipt(.init(tripID: tripID, segmentID: segmentID, kind: .createdOrAppended))
            case .duplicate:
                fail("This reviewed segment is already saved. Minder did not create another one.")
            case .update(let proposal):
                updateRequest = .init(proposal: proposal, draft: draft)
            case .rejectedUpdate:
                fail("You already rejected this exact update. Minder kept that decision and did not change the Trip.")
            case .ambiguous:
                fail("This segment conflicts with another saved Trip. Minder did not guess or create a duplicate.")
            }
        } catch TripPersistenceError.unresolvedSchedule {
            fail("Use valid, unambiguous date, time, and timezone values.")
        } catch {
            fail("Minder could not save this Trip. No Trip was changed.")
        }
    }

    private func selectNewTrip() {
        guard completion.canSubmit else { return }
        destination = .newTrip
    }

    private func requestCancel() {
        if hasUnsavedChanges {
            showsDiscardConfirmation = true
        } else {
            onCancel()
        }
    }

    private var hasUnsavedChanges: Bool {
        guard completion.canSubmit else { return false }
        return currentDraftState.hasUnsavedChanges(comparedTo: initialDraftState)
    }

    private var currentDraftState: TripReviewDraftState {
        TripReviewDraftState(
            title: title,
            destination: destination,
            startWallTime: startWallTime,
            endWallTime: endWallTime,
            startTimeZoneIdentifier: startTimeZoneIdentifier,
            endTimeZoneIdentifier: endTimeZoneIdentifier
        )
    }

    private var initialDraftState: TripReviewDraftState {
        TripReviewDraftState(
            title: TravelIntakePresentation.proposedTitle(for: review.proposal) ?? "Travel",
            destination: .newTrip,
            startWallTime: nil,
            endWallTime: nil,
            startTimeZoneIdentifier: "",
            endTimeZoneIdentifier: ""
        )
    }

    private func recordSavedReceipt(_ receipt: TripReviewSaveReceipt) {
        guard completion.record(receipt) else { return }
        saveError = nil
    }

    private func fail(_ message: String) {
        saveError = message
        errorFocused = true
    }
}

private struct TripUpdateReviewRequest: Identifiable {
    let proposal: TravelUpdateProposal
    let draft: TripSegmentDraft
    var id: UUID { proposal.id }
}

private struct TravelUpdateReviewFlow: View {
    let proposal: TravelUpdateProposal
    let draft: TripSegmentDraft
    let onCancel: () -> Void
    let onAccepted: (TripReviewSaveReceipt) -> Void

    @Environment(\.modelContext) private var modelContext
    @State private var errorMessage: String?
    @State private var isAccepting = false

    var body: some View {
        NavigationStack {
            List {
                if let errorMessage {
                    Label(errorMessage, systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(.red)
                }
                Section("Review this update") {
                    Text("Minder found one existing Trip segment. Nothing changes until you accept these values.")
                }
                Section("Changed values") {
                    ForEach(proposal.changes) { change in
                        VStack(alignment: .leading, spacing: 4) {
                            Text(change.field).font(.headline)
                            Text("Was: \(change.previousValue)")
                            Text("Now: \(change.proposedValue)").bold()
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
                Section {
                    Button("Reject update", role: .destructive) {
                        reject()
                    }
                    .accessibilityIdentifier("reject-trip-update")
                } footer: {
                    Text("Rejecting keeps the saved Trip unchanged and does not retain this new source input.")
                }
            }
            .scrollContentBackground(.hidden)
            .background(Color.minderCanvas)
            .navigationTitle("Review Trip update")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", action: onCancel)
                }
            }
            .safeAreaInset(edge: .bottom) {
                Button(isAccepting ? "Saving update…" : "Accept update", action: accept)
                    .buttonStyle(MinderPrimaryButtonStyle())
                    .padding(.horizontal)
                    .padding(.vertical, 8)
                    .background(Color.minderCanvas)
                    .accessibilityIdentifier("accept-trip-update")
                    .disabled(isAccepting)
            }
        }
    }

    private func accept() {
        guard !isAccepting else { return }
        isAccepting = true
        do {
            let saved = try TripStore.accept(proposal, with: draft, in: modelContext)
            onAccepted(.init(tripID: saved.tripID, segmentID: saved.id, kind: .acceptedUpdate))
        } catch TripPersistenceError.staleProposal {
            isAccepting = false
            errorMessage = "This Trip changed while you were reviewing it. Minder did not apply the update."
        } catch {
            isAccepting = false
            errorMessage = "Minder could not apply this update. The existing Trip stays unchanged."
        }
    }

    private func reject() {
        do {
            _ = try TripStore.reject(proposal, in: modelContext)
            onCancel()
        } catch TripPersistenceError.staleProposal {
            errorMessage = "This Trip changed while you were reviewing it. Minder did not record this decision."
        } catch {
            errorMessage = "Minder could not keep this rejection. The existing Trip stays unchanged."
        }
    }
}
