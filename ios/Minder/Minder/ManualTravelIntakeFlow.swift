import SwiftUI

/// A manual alternative when a source app does not offer a useful Share action.
/// It has no clipboard, inbox, network, or Calendar access.
struct ManualTravelIntakeFlow: View {
    let selectedDay: Date
    let onCancel: () -> Void
    let onContinue: (MinderActivityDraft) -> Void

    @State private var selectedText = ""
    @State private var sourceURLText = ""
    @State private var review: ManualTravelIntakeReview?
    @State private var editableTitle = ""
    @State private var editableNotes = ""
    @State private var errorMessage: String?
    @State private var tripReviewRequest: TripReviewRequest?
    @State private var dismissAfterTripReview = false
    @State private var pendingExit: ManualTravelIntakeExit?
    @FocusState private var selectedTextFocused: Bool
    @AccessibilityFocusState private var errorFocused: Bool

    var body: some View {
        NavigationStack {
            Group {
                if let review {
                    reviewEditor(review)
                } else {
                    intakeEditor
                }
            }
            .navigationTitle(review == nil ? "Paste travel confirmation" : "Review travel details")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(review == nil ? "Cancel" : "Back") {
                        if review == nil {
                            requestAbandon()
                        } else {
                            requestBack()
                        }
                    }
                    .accessibilityIdentifier(review == nil ? "cancel-manual-travel" : "back-manual-travel")
                }
            }
            .sheet(item: $tripReviewRequest, onDismiss: finishTripReviewDismissal) { request in
                TripReviewFlow(
                    review: request.review,
                    onCancel: { tripReviewRequest = nil },
                    onCompletedReview: {
                        dismissAfterTripReview = true
                        tripReviewRequest = nil
                    }
                )
            }
        }
        .interactiveDismissDisabled(hasUncommittedInput)
        .confirmationDialog(
            pendingExit?.title ?? "Discard travel confirmation?",
            isPresented: Binding(
                get: { pendingExit != nil },
                set: { if !$0 { pendingExit = nil } }
            ),
            titleVisibility: .visible
        ) {
            if let pendingExit {
                Button(pendingExit.confirmationActionTitle, role: .destructive) {
                    confirmExit(pendingExit)
                }
            }
            Button("Keep editing", role: .cancel) {}
        } message: {
            Text(pendingExit?.message ?? "Your travel details have not been saved.")
        }
    }

    private var intakeEditor: some View {
        Form {
            if let errorMessage {
                Section {
                    Label(errorMessage, systemImage: "exclamationmark.circle.fill")
                        .foregroundStyle(.red)
                        .accessibilityFocused($errorFocused)
                        .accessibilityIdentifier("manual-travel-error")
                }
            }

            Section {
                TextField("Paste or type selected flight or lodging details", text: $selectedText, axis: .vertical)
                    .focused($selectedTextFocused)
                    .lineLimit(6...12)
                    .accessibilityIdentifier("manual-travel-confirmation")
            } header: {
                Text("Selected confirmation text")
            } footer: {
                Text("Minder only uses the text you place here. It does not read your clipboard, inbox, or travel apps.")
            }

            Section {
                TextField("Exact https:// source URL", text: $sourceURLText)
                    .textInputAutocapitalization(.never)
                    .keyboardType(.URL)
                    .accessibilityIdentifier("manual-travel-source-url")
            } header: {
                Text("Original source (optional)")
            } footer: {
                Text("Add a URL only if you have the exact page. Minder will not guess a Gmail, Navan, hotel, or reservation link.")
            }
        }
        .scrollContentBackground(.hidden)
        .background(Color.minderCanvas)
        .safeAreaInset(edge: .bottom) {
            actionButton("Review travel details", identifier: "review-manual-travel", action: prepareReview)
        }
    }

    private func reviewEditor(_ review: ManualTravelIntakeReview) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: MinderLayout.sectionSpacing) {
                VStack(alignment: .leading, spacing: MinderLayout.standardSpacing) {
                    MinderSectionHeader("Recognized details", detail: "Review these values against the confirmation before saving.")
                    TravelReviewFactsView(proposal: review.proposal)
                }
                .minderCard(.raised)

                VStack(alignment: .leading, spacing: MinderLayout.standardSpacing) {
                    MinderSectionHeader("Activity details")
                TextField("Title", text: $editableTitle)
                    .accessibilityIdentifier("manual-travel-title")
                TextField("Notes, one per line", text: $editableNotes, axis: .vertical)
                    .lineLimit(3...8)
                    .accessibilityIdentifier("manual-travel-notes")
                    Text("Correct these fields before continuing. The original confirmation text will not be saved.")
                        .font(.subheadline)
                        .foregroundStyle(.minderSecondaryInk)
                }
                .minderCard()

                VStack(alignment: .leading, spacing: MinderLayout.compactSpacing) {
                Button("Abandon travel confirmation", role: .destructive, action: requestAbandon)
                    .frame(minHeight: 44)
                    .accessibilityIdentifier("discard-manual-travel")
                    Text("No activity is created. Your source app stays unchanged.")
                        .font(.subheadline)
                        .foregroundStyle(.minderSecondaryInk)
                }
                .minderCard(.rose)
            }
        }
        .padding(MinderLayout.contentInset)
        .background(Color.minderCanvas)
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: 8) {
                actionButton("Save as a Trip", identifier: "review-manual-trip", action: beginTripReview)
                actionButton("Continue to activity review", identifier: "continue-manual-travel", action: continueToActivityReview)
            }
        }
    }

    private func actionButton(_ title: String, identifier: String, action: @escaping () -> Void) -> some View {
        Button(title, action: action)
            .buttonStyle(MinderPrimaryButtonStyle())
            .padding(.horizontal)
            .padding(.vertical, 8)
            .background(Color.minderCanvas)
            .accessibilityIdentifier(identifier)
    }

    private func prepareReview() {
        switch ManualTravelIntakeReview.prepare(
            selectedText: selectedText,
            sourceURLText: sourceURLText,
            selectedDay: selectedDay
        ) {
        case .ready(let review):
            self.review = review
            editableTitle = review.draft.title
            editableNotes = review.draft.notes.joined(separator: "\n")
            errorMessage = nil
        case .invalidSourceURL:
            errorMessage = "Use an exact HTTPS source URL, or leave it blank."
            errorFocused = true
        case .unsupported:
            errorMessage = "Minder could not recognize one supported flight or lodging segment. Check the selected details or abandon this draft."
            selectedTextFocused = true
            errorFocused = true
        }
    }

    private func continueToActivityReview() {
        guard var draft = review?.draft else { return }
        let title = editableTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else {
            errorMessage = "Add a title before continuing."
            errorFocused = true
            return
        }
        draft.title = title
        draft.notes = editableNotes.split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }

        // Clear transient source content before the existing editor receives its
        // structured draft. Only the reviewed fields above can be persisted.
        selectedText = ""
        sourceURLText = ""
        review = nil
        onContinue(draft)
    }

    private func beginTripReview() {
        guard let review else { return }
        tripReviewRequest = .init(review: review)
    }

    private func finishTripReviewDismissal() {
        guard dismissAfterTripReview else { return }
        dismissAfterTripReview = false
        abandon()
    }

    private func abandon() {
        selectedText = ""
        sourceURLText = ""
        review = nil
        onCancel()
    }

    private var hasIntakeInput: Bool {
        !selectedText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            || !sourceURLText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private var hasReviewEdits: Bool {
        guard let review else { return false }
        return editableTitle.trimmingCharacters(in: .whitespacesAndNewlines) != review.draft.title
            || editedNotes != review.draft.notes
    }

    private var editedNotes: [String] {
        editableNotes.split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }

    private var hasUncommittedInput: Bool {
        hasIntakeInput || hasReviewEdits
    }

    private func requestAbandon() {
        guard hasUncommittedInput else {
            abandon()
            return
        }
        pendingExit = .abandon
    }

    private func requestBack() {
        guard hasReviewEdits else {
            review = nil
            return
        }
        pendingExit = .back
    }

    private func confirmExit(_ exit: ManualTravelIntakeExit) {
        pendingExit = nil
        switch exit {
        case .abandon:
            abandon()
        case .back:
            review = nil
        }
    }
}

private struct TripReviewRequest: Identifiable {
    let id = UUID()
    let review: ManualTravelIntakeReview
}

private enum ManualTravelIntakeExit {
    case abandon
    case back

    var title: String {
        switch self {
        case .abandon: "Discard travel confirmation?"
        case .back: "Discard reviewed changes?"
        }
    }

    var confirmationActionTitle: String {
        switch self {
        case .abandon: "Discard travel confirmation"
        case .back: "Discard reviewed changes"
        }
    }

    var message: String {
        switch self {
        case .abandon: "No activity or Trip will be created. Your source app stays unchanged."
        case .back: "Your reviewed title and notes will be restored from the original travel details."
        }
    }
}
