import UIKit
import UniformTypeIdentifiers

/// A bounded Share-sheet editor. It writes only App Group queue files: the
/// host app later owns SwiftData ingestion, and neither path writes EventKit.
final class ShareViewController: UIViewController {
    private static let appGroupIdentifier = "group.com.ninochavez.Minder"

    private let statusLabel = UILabel()
    private let formStack = UIStackView()
    private let titleField = UITextField()
    private let scheduleControl = UISegmentedControl(items: ["No time", "All day", "Date & time"])
    private let startPicker = UIDatePicker()
    private let endPicker = UIDatePicker()
    private let locationField = UITextField()
    private let peopleField = UITextField()
    private let notesView = UITextView()
    private let travelDetailsHeader = UILabel()
    private let travelDetailsLabel = UILabel()
    private let provenanceLabel = UILabel()
    private let uncertaintyLabel = UILabel()
    private let addButton = UIButton(type: .system)
    private let reviewLaterButton = UIButton(type: .system)
    private let cancelButton = UIButton(type: .system)
    private let completionButton = UIButton(type: .system)
    private var parsedDraft: SharePendingDraft?
    private var completionError: Error?
    private var pendingMinderURL: URL?

    override func viewDidLoad() {
        super.viewDidLoad()
        configureView()
        ingestSelection()
    }

    private func configureView() {
        view.backgroundColor = MinderSharePalette.canvas
        statusLabel.numberOfLines = 0
        statusLabel.font = .preferredFont(forTextStyle: .subheadline)
        statusLabel.adjustsFontForContentSizeCategory = true
        statusLabel.textColor = MinderSharePalette.secondaryInk
        statusLabel.text = "Preparing your selection for Minder…"
        statusLabel.accessibilityIdentifier = "share-intake-status"

        formStack.axis = .vertical
        formStack.alignment = .fill
        formStack.spacing = 12
        formStack.isLayoutMarginsRelativeArrangement = true
        formStack.directionalLayoutMargins = .init(top: 16, leading: 16, bottom: 16, trailing: 16)
        formStack.backgroundColor = MinderSharePalette.surface
        formStack.layer.cornerRadius = 18
        formStack.layer.borderWidth = 1
        formStack.layer.borderColor = MinderSharePalette.divider.cgColor
        formStack.layer.masksToBounds = true
        formStack.isHidden = true

        configureField(titleField, placeholder: "Title")
        titleField.accessibilityIdentifier = "share-intake-title"
        configureField(locationField, placeholder: "Location")
        locationField.accessibilityIdentifier = "share-intake-location"
        configureField(peopleField, placeholder: "People, separated by commas")
        peopleField.accessibilityIdentifier = "share-intake-people"

        scheduleControl.selectedSegmentIndex = 0
        scheduleControl.selectedSegmentTintColor = MinderSharePalette.violet
        scheduleControl.setTitleTextAttributes([.foregroundColor: MinderSharePalette.canvas], for: .selected)
        scheduleControl.addTarget(self, action: #selector(scheduleChanged), for: .valueChanged)
        scheduleControl.accessibilityIdentifier = "share-intake-schedule-kind"

        for picker in [startPicker, endPicker] {
            picker.datePickerMode = .dateAndTime
            picker.preferredDatePickerStyle = .compact
            picker.tintColor = MinderSharePalette.violet
            picker.addTarget(self, action: #selector(dateChanged), for: .valueChanged)
        }
        startPicker.accessibilityIdentifier = "share-intake-start"
        endPicker.accessibilityIdentifier = "share-intake-end"

        notesView.font = .preferredFont(forTextStyle: .body)
        notesView.adjustsFontForContentSizeCategory = true
        notesView.backgroundColor = MinderSharePalette.surface
        notesView.textColor = MinderSharePalette.ink
        notesView.layer.borderColor = MinderSharePalette.divider.cgColor
        notesView.layer.borderWidth = 1
        notesView.layer.cornerRadius = 14
        notesView.textContainerInset = UIEdgeInsets(top: 12, left: 12, bottom: 12, right: 12)
        notesView.heightAnchor.constraint(greaterThanOrEqualToConstant: 88).isActive = true
        notesView.accessibilityLabel = "Notes, one per line"
        notesView.accessibilityIdentifier = "share-intake-notes"

        travelDetailsLabel.numberOfLines = 0
        travelDetailsLabel.font = .preferredFont(forTextStyle: .body)
        travelDetailsLabel.adjustsFontForContentSizeCategory = true
        travelDetailsLabel.textColor = MinderSharePalette.ink
        travelDetailsLabel.isHidden = true
        travelDetailsLabel.accessibilityLabel = "Travel details"
        travelDetailsLabel.accessibilityIdentifier = "share-intake-travel-details"
        travelDetailsHeader.text = "Travel details"
        travelDetailsHeader.font = .preferredFont(forTextStyle: .headline)
        travelDetailsHeader.adjustsFontForContentSizeCategory = true
        travelDetailsHeader.textColor = MinderSharePalette.ink
        travelDetailsHeader.isHidden = true

        provenanceLabel.numberOfLines = 0
        provenanceLabel.font = .preferredFont(forTextStyle: .footnote)
        provenanceLabel.adjustsFontForContentSizeCategory = true
        provenanceLabel.textColor = MinderSharePalette.secondaryInk
        provenanceLabel.accessibilityIdentifier = "share-intake-provenance"

        uncertaintyLabel.numberOfLines = 0
        uncertaintyLabel.font = .preferredFont(forTextStyle: .footnote)
        uncertaintyLabel.adjustsFontForContentSizeCategory = true
        uncertaintyLabel.textColor = MinderSharePalette.secondaryInk
        uncertaintyLabel.accessibilityIdentifier = "share-intake-uncertainty"

        configureButton(addButton, title: "Add to Minder", action: #selector(addToMinder))
        applyPrimaryStyle(to: addButton)
        addButton.accessibilityIdentifier = "share-intake-add"
        configureButton(reviewLaterButton, title: "Review later in Minder", action: #selector(reviewLater))
        applySecondaryStyle(to: reviewLaterButton)
        reviewLaterButton.accessibilityIdentifier = "share-intake-review-later"
        configureButton(cancelButton, title: "Cancel", action: #selector(cancel))
        applyPlainStyle(to: cancelButton)
        cancelButton.accessibilityIdentifier = "share-intake-cancel"
        configureButton(completionButton, title: "Done", action: #selector(finish))
        applyPrimaryStyle(to: completionButton)
        completionButton.isHidden = true
        completionButton.accessibilityIdentifier = "share-intake-done"

        formStack.addArrangedSubview(sectionLabel("Review before adding"))
        formStack.addArrangedSubview(titleField)
        formStack.addArrangedSubview(sectionLabel("When"))
        formStack.addArrangedSubview(scheduleControl)
        formStack.addArrangedSubview(labeled("Starts", view: startPicker))
        formStack.addArrangedSubview(labeled("Ends", view: endPicker))
        formStack.addArrangedSubview(travelDetailsHeader)
        formStack.addArrangedSubview(travelDetailsLabel)
        formStack.addArrangedSubview(sectionLabel("Details"))
        formStack.addArrangedSubview(locationField)
        formStack.addArrangedSubview(peopleField)
        formStack.addArrangedSubview(sectionLabel("Notes"))
        formStack.addArrangedSubview(notesView)
        formStack.addArrangedSubview(sectionLabel("Shared source"))
        formStack.addArrangedSubview(provenanceLabel)
        formStack.addArrangedSubview(uncertaintyLabel)
        formStack.addArrangedSubview(addButton)
        formStack.addArrangedSubview(reviewLaterButton)
        formStack.addArrangedSubview(cancelButton)

        let content = UIStackView(arrangedSubviews: [statusLabel, formStack, completionButton])
        content.axis = .vertical
        content.spacing = 18
        content.translatesAutoresizingMaskIntoConstraints = false

        let scroll = UIScrollView()
        scroll.keyboardDismissMode = .interactive
        scroll.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(scroll)
        scroll.addSubview(content)
        NSLayoutConstraint.activate([
            scroll.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scroll.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            scroll.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            content.leadingAnchor.constraint(equalTo: scroll.contentLayoutGuide.leadingAnchor, constant: 20),
            content.trailingAnchor.constraint(equalTo: scroll.contentLayoutGuide.trailingAnchor, constant: -20),
            content.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor, constant: 20),
            content.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor, constant: -24),
            content.widthAnchor.constraint(equalTo: scroll.frameLayoutGuide.widthAnchor, constant: -40),
        ])
    }

    private func configureField(_ field: UITextField, placeholder: String) {
        field.placeholder = placeholder
        field.font = .preferredFont(forTextStyle: .body)
        field.adjustsFontForContentSizeCategory = true
        field.textColor = MinderSharePalette.ink
        field.backgroundColor = MinderSharePalette.surface
        field.borderStyle = .none
        field.layer.borderColor = MinderSharePalette.divider.cgColor
        field.layer.borderWidth = 1
        field.layer.cornerRadius = 14
        field.leftView = UIView(frame: .init(x: 0, y: 0, width: 12, height: 1))
        field.leftViewMode = .always
        field.heightAnchor.constraint(greaterThanOrEqualToConstant: 44).isActive = true
    }

    private func configureButton(_ button: UIButton, title: String, action: Selector) {
        button.configuration = .filled()
        button.configuration?.title = title
        button.titleLabel?.font = .preferredFont(forTextStyle: .headline)
        button.titleLabel?.adjustsFontForContentSizeCategory = true
        button.addTarget(self, action: action, for: .touchUpInside)
        button.heightAnchor.constraint(greaterThanOrEqualToConstant: 44).isActive = true
    }

    private func applyPrimaryStyle(to button: UIButton) {
        var configuration = UIButton.Configuration.filled()
        configuration.title = button.configuration?.title
        configuration.baseBackgroundColor = MinderSharePalette.violet
        configuration.baseForegroundColor = MinderSharePalette.canvas
        configuration.cornerStyle = .medium
        button.configuration = configuration
    }

    private func applySecondaryStyle(to button: UIButton) {
        var configuration = UIButton.Configuration.tinted()
        configuration.title = button.configuration?.title
        configuration.baseForegroundColor = MinderSharePalette.violet
        configuration.baseBackgroundColor = MinderSharePalette.violet
        configuration.cornerStyle = .medium
        button.configuration = configuration
    }

    private func applyPlainStyle(to button: UIButton) {
        var configuration = UIButton.Configuration.plain()
        configuration.title = button.configuration?.title
        configuration.baseForegroundColor = MinderSharePalette.violet
        button.configuration = configuration
    }

    private func sectionLabel(_ text: String) -> UILabel {
        let label = UILabel()
        label.text = text
        label.font = .preferredFont(forTextStyle: .headline)
        label.adjustsFontForContentSizeCategory = true
        label.textColor = MinderSharePalette.ink
        return label
    }

    private func labeled(_ text: String, view: UIView) -> UIStackView {
        let label = UILabel()
        label.text = text
        label.font = .preferredFont(forTextStyle: .subheadline)
        label.adjustsFontForContentSizeCategory = true
        label.textColor = MinderSharePalette.secondaryInk
        let stack = UIStackView(arrangedSubviews: [label, view])
        stack.axis = .horizontal
        stack.alignment = .center
        stack.spacing = 12
        label.setContentHuggingPriority(.required, for: .horizontal)
        return stack
    }

    private func ingestSelection() {
        guard let items = extensionContext?.inputItems as? [NSExtensionItem] else {
            showFailure("Minder could not read this share request.")
            return
        }
        let attributedText = items.compactMap { item -> String? in
            let attributed = item.attributedContentText ?? item.userInfo?[NSExtensionItemAttributedContentTextKey] as? NSAttributedString
            let text = attributed?.string.trimmingCharacters(in: .whitespacesAndNewlines)
            return text?.isEmpty == false ? text : nil
        }.joined(separator: "\n")
        let attributedFallback = ShareIntakeSelectionMerge.includingAttributedText(attributedText, in: []).first
        let providers = items.flatMap { $0.attachments ?? [] }
        guard !providers.isEmpty else {
            if let attributedFallback { parseAndPresent([attributedFallback]) }
            else { showFailure("This selection is not supported. Share plain text, one web link, one image, or one readable document to Minder.") }
            return
        }
        loadSupportedValues(from: providers) { [weak self] result in
            guard let self else { return }
            switch result {
            case .failure(let error):
                if error.permitsAttributedTextFallback, let attributedFallback {
                    self.parseAndPresent(
                        [attributedFallback],
                        imageResult: error.imageResult,
                        documentResult: error.documentResult
                    )
                } else {
                    self.showFailure(error.userMessage, error: error)
                }
            case .success(let loaded):
                let providerValues = ShareIntakeSelectionMerge.includingAttributedText(attributedText, in: loaded.selections)
                let imageValues = loaded.imageResult.map {
                    ImageShareIntakeSelectionMerge.includingRecognizedText($0, in: providerValues)
                } ?? ImageShareIntakeSelectionMerge.deduplicatingPlainText(in: providerValues)
                let values = loaded.documentResult.map {
                    ReadableDocumentShareIntakeSelectionMerge.includingExtractedText($0, in: imageValues)
                } ?? imageValues
                self.parseAndPresent(
                    values,
                    imageResult: loaded.imageResult,
                    documentResult: loaded.documentResult
                )
            }
        }
    }

    private func loadSupportedValues(
        from providers: [NSItemProvider],
        completion: @escaping (Result<ShareLoadedSelection, ShareAttachmentLoadError>) -> Void
    ) {
        let imageProviders = providers.filter { provider in
            provider.registeredTypeIdentifiers.contains { UTType($0)?.conforms(to: .image) == true }
        }
        let documentProviders = providers.filter { provider in
            readableDocumentTypeIdentifier(for: provider) != nil
        }
        guard imageProviders.count <= 1 else {
            completion(.failure(.multipleImages))
            return
        }
        guard documentProviders.count <= 1 else {
            completion(.failure(.multipleDocuments))
            return
        }
        guard imageProviders.count + documentProviders.count <= 1 else {
            completion(.failure(.multipleBinaryAttachments))
            return
        }

        let group = DispatchGroup()
        let lock = NSLock()
        var values = Array<ShareLoadedValue?>(repeating: nil, count: providers.count)
        var loadError: ShareAttachmentLoadError?
        var foundSupportedValue = false
        for (index, provider) in providers.enumerated() {
            if let imageTypeIdentifier = provider.registeredTypeIdentifiers.first(where: {
                UTType($0)?.conforms(to: .image) == true
            }) {
                foundSupportedValue = true; group.enter()
                provider.loadDataRepresentation(forTypeIdentifier: imageTypeIdentifier) { data, error in
                    let imageResult: ImageTextIntakeResult?
                    if let data {
                        // `data` remains scoped to this callback. The adapter returns
                        // text only; no source image or temporary file is persisted.
                        imageResult = ImageTextIntakeAdapter().intake(
                            .init(data: data, declaredTypeIdentifier: imageTypeIdentifier)
                        )
                    } else {
                        imageResult = nil
                    }
                    lock.lock(); defer { lock.unlock() }
                    if let imageResult {
                        values[index] = .image(imageResult)
                    } else {
                        loadError = .providerUnavailable(error)
                    }
                    group.leave()
                }
            } else if let documentTypeIdentifier = readableDocumentTypeIdentifier(for: provider) {
                foundSupportedValue = true; group.enter()
                provider.loadFileRepresentation(forTypeIdentifier: documentTypeIdentifier) { url, error in
                    let documentResult: ReadableDocumentIntakeResult?
                    if let url {
                        // The temporary URL stays inside this callback. The
                        // adapter reads a bounded prefix and retains only text.
                        documentResult = ReadableDocumentIntakeAdapter().intake(
                            fileAt: url,
                            declaredTypeIdentifier: documentTypeIdentifier
                        )
                    } else {
                        documentResult = nil
                    }
                    lock.lock(); defer { lock.unlock() }
                    if let documentResult {
                        values[index] = .document(documentResult)
                    } else {
                        loadError = .providerUnavailable(error)
                    }
                    group.leave()
                }
            } else if provider.hasItemConformingToTypeIdentifier(UTType.plainText.identifier) {
                foundSupportedValue = true; group.enter()
                provider.loadItem(forTypeIdentifier: UTType.plainText.identifier, options: nil) { item, error in
                    lock.lock(); defer { lock.unlock() }
                    if let text = item as? String ?? (item as? NSString).map(String.init) { values[index] = .selection(.plainText(text)) }
                    else { loadError = .providerUnavailable(error) }
                    group.leave()
                }
            } else if provider.hasItemConformingToTypeIdentifier(UTType.url.identifier) {
                foundSupportedValue = true; group.enter()
                provider.loadItem(forTypeIdentifier: UTType.url.identifier, options: nil) { item, error in
                    lock.lock(); defer { lock.unlock() }
                    if let url = item as? URL ?? (item as? NSURL).map({ $0 as URL }) { values[index] = .selection(.url(url)) }
                    else { loadError = .providerUnavailable(error) }
                    group.leave()
                }
            }
        }
        guard foundSupportedValue else { completion(.failure(.unsupportedSelection)); return }
        group.notify(queue: .main) {
            let resolvedValues = values.compactMap { $0 }
            let selections = resolvedValues.compactMap(\.selection)
            let imageResult = resolvedValues.compactMap(\.image).first
            let documentResult = resolvedValues.compactMap(\.document).first
            if let loadError {
                // Do not silently omit a text or link the person selected just
                // because another provider loaded successfully.
                completion(.failure(loadError))
            } else if selections.isEmpty, let imageResult, imageResult.draft == nil {
                completion(.failure(.imageNotUsable(imageResult)))
            } else if selections.isEmpty, let documentResult, documentResult.draft == nil {
                completion(.failure(.documentNotUsable(documentResult)))
            } else if !selections.isEmpty || imageResult?.recognizedText != nil || documentResult?.extractedText != nil {
                completion(.success(.init(
                    selections: selections,
                    imageResult: imageResult,
                    documentResult: documentResult
                )))
            } else {
                completion(.failure(.unavailableSelection))
            }
        }
    }

    /// Plain selected text and a plain-text file can advertise the same UTI.
    /// Require a file representation before routing plain text through the
    /// document adapter; PDF, RTF, and HTML are unambiguous on their own.
    private func readableDocumentTypeIdentifier(for provider: NSItemProvider) -> String? {
        ReadableDocumentIntakeAdapter.providerTypeIdentifier(
            in: provider.registeredTypeIdentifiers,
            hasFileRepresentation: provider.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier)
        )
    }

    private func parseAndPresent(
        _ values: [ShareIntakeSelection],
        imageResult: ImageTextIntakeResult? = nil,
        documentResult: ReadableDocumentIntakeResult? = nil
    ) {
        let webURLCount = values.reduce(into: 0) { count, value in if case .url = value { count += 1 } }
        guard webURLCount <= 1 else { showFailure("Minder can use one web link at a time."); return }
        let selection: ShareIntakeSelection
        if values.count == 1, let only = values.first { selection = only }
        else {
            selection = .plainText(values.map { value in
                switch value { case .plainText(let text): text; case .url(let url): url.absoluteString }
            }.joined(separator: "\n"))
        }
        do {
            let parsed = try ShareIntakeParser.parse(selection)
            let metadata = imageResult.map { ImageShareIntakePresentation(result: $0).metadata }
                ?? documentResult.map { ReadableDocumentIntakePresentation(result: $0).metadata }
            let draft = metadata.map { parsed.attaching(adapterMetadata: $0) } ?? parsed
            present(draft)
        }
        catch ShareIntakeError.payloadTooLarge { showFailure("This selection is too large for Minder. Share a shorter text or one web link.") }
        catch ShareIntakeError.unsupportedURL { showFailure("Minder can only use web links that start with http or https.") }
        catch { showFailure("Minder could not read this selection. Nothing was added to your day.", error: error) }
    }

    private func present(_ draft: SharePendingDraft) {
        parsedDraft = draft
        let travelProposal = TravelIntakePresentation.proposal(for: draft)
        titleField.text = TravelIntakePresentation.proposedTitle(for: travelProposal)
            ?? ShareIntakePresentation.proposedTitle(for: draft)
        locationField.text = draft.location
        peopleField.text = draft.people.joined(separator: ", ")
        let preparedNotes = travelProposal.map { TravelIntakePresentation.notes(from: $0, appendingTo: draft.notes) }
            ?? draft.notes
        notesView.text = preparedNotes.joined(separator: "\n")
        let travelLines = travelProposal.map(TravelIntakePresentation.detailLines) ?? []
        travelDetailsLabel.text = travelLines.joined(separator: "\n")
        travelDetailsLabel.isHidden = travelLines.isEmpty
        travelDetailsHeader.isHidden = travelLines.isEmpty
        switch draft.proposedTime?.precision {
        case .exact:
            scheduleControl.selectedSegmentIndex = 2
            startPicker.date = draft.proposedTime?.date ?? .now
            endPicker.date = (draft.proposedTime?.date ?? .now).addingTimeInterval(
                TimeInterval(draft.proposedDurationMinutes ?? 60) * 60
            )
        case .dateOnly:
            scheduleControl.selectedSegmentIndex = 1
            if let components = draft.proposedTime?.dateComponents { startPicker.date = Calendar.current.date(from: components) ?? .now }
            endPicker.date = startPicker.date.addingTimeInterval(24 * 60 * 60)
        case .ambiguous, .none:
            scheduleControl.selectedSegmentIndex = 0
        }
        provenanceLabel.text = sourceText(for: draft)
        var uncertainties = draft.uncertainties.map(ShareIntakePresentation.uncertaintyDescription)
        uncertainties.append(contentsOf: draft.adapterMetadata?.uncertaintyDescriptions ?? [])
        uncertainties.append(contentsOf: travelProposal?.uncertainties.map(TravelIntakePresentation.uncertaintyDescription) ?? [])
        uncertaintyLabel.text = uncertainties.isEmpty ? "No extraction warnings." : "Needs review: \(uncertainties.joined(separator: "; "))."
        formStack.isHidden = false
        statusLabel.text = "Check the details, then add it now or keep it for later."
        updatePickers()
    }

    private func sourceText(for draft: SharePendingDraft) -> String {
        var source = "Raw selection: \(draft.rawSelection)"
        if let url = draft.sourceURL { source += "\nSource link: \(url.absoluteString)" }
        if let metadata = draft.adapterMetadata { source += "\n\(metadata.sourceDescription)" }
        return source
    }

    @objc private func scheduleChanged() { updatePickers() }
    @objc private func dateChanged() {
        guard scheduleControl.selectedSegmentIndex == 2, endPicker.date <= startPicker.date else { return }
        endPicker.date = startPicker.date.addingTimeInterval(TimeInterval(parsedDraft?.proposedDurationMinutes ?? 60) * 60)
    }

    private func updatePickers() {
        let visible = scheduleControl.selectedSegmentIndex != 0
        for view in [startPicker.superview, endPicker.superview] { view?.isHidden = !visible }
        if scheduleControl.selectedSegmentIndex == 1 {
            startPicker.datePickerMode = .date
            endPicker.datePickerMode = .date
            endPicker.date = Calendar.current.date(byAdding: .day, value: 1, to: Calendar.current.startOfDay(for: startPicker.date)) ?? endPicker.date
        } else {
            startPicker.datePickerMode = .dateAndTime
            endPicker.datePickerMode = .dateAndTime
        }
    }

    @objc private func addToMinder() {
        guard let command = finalizedCommand() else { return }
        do {
            guard let containerURL = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: Self.appGroupIdentifier) else {
                throw ShareViewError.unavailableContainer
            }
            try ShareFinalizedActivityCommandStore(containerURL: containerURL).enqueue(command)
            showCompletion("Added to Minder. You can return to where you were.")
        } catch ShareViewError.unavailableContainer {
            showFailure("Minder’s shared container is unavailable. Try again after Minder is installed and configured.")
        } catch {
            showFailure("Minder could not finish this activity. Nothing was added to your day.", error: error)
        }
    }

    @objc private func reviewLater() {
        guard let draft = parsedDraft else { return }
        do {
            guard let containerURL = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: Self.appGroupIdentifier) else {
                throw ShareViewError.unavailableContainer
            }
            // An explicit "Review later" choice is not a transient share
            // preview. It remains until the person saves or discards it.
            let envelope = try SharePendingDraftStore(containerURL: containerURL).enqueue(draft, lifetime: nil)
            let route = URL(string: "minder://selected-share/\(envelope.id.uuidString)")!
            pendingMinderURL = route
            // This is the exact envelope UUID, not a request for the host to
            // inspect its pending-share queue.  If iOS declines the handoff,
            // the visible Open Minder button retains that same exact route.
            extensionContext?.open(route) { [weak self] opened in
                guard let self else { return }
                self.showCompletion(opened
                    ? "Opening this exact selection in Minder for review. Nothing has been added to your day yet."
                    : "Saved for review. Tap Open Minder to review this exact selection; nothing has been added to your day yet.")
            }
        } catch {
            showFailure("Minder could not save this for later. Nothing was added to your day.", error: error)
        }
    }

    private func finalizedCommand() -> ShareFinalizedActivityCommand? {
        guard let source = parsedDraft else { return nil }
        let title = titleField.text?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard !title.isEmpty else { statusLabel.text = "Add a title before adding this to Minder."; titleField.becomeFirstResponder(); return nil }
        let kind: ShareFinalizedActivityCommand.ScheduleKind
        let start: Date?
        let end: Date?
        switch scheduleControl.selectedSegmentIndex {
        case 1:
            kind = .allDay; start = Calendar.current.startOfDay(for: startPicker.date)
            end = Calendar.current.date(byAdding: .day, value: 1, to: start ?? startPicker.date)
        case 2:
            guard endPicker.date > startPicker.date else { statusLabel.text = "The end time must be after the start time."; return nil }
            kind = .timed; start = startPicker.date; end = endPicker.date
        default:
            kind = .unscheduled; start = nil; end = nil
        }
        let people = (peopleField.text ?? "").split(separator: ",").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        let notes = notesView.text.split(whereSeparator: \.isNewline).map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        return ShareFinalizedActivityCommand(title: title, scheduleKind: kind, start: start, end: end, location: locationField.text?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "", people: people, notes: notes, source: source)
    }

    private func showCompletion(_ message: String) {
        formStack.isHidden = true
        statusLabel.text = message
        completionButton.isHidden = false
        completionButton.setTitle(pendingMinderURL == nil ? "Done" : "Open Minder", for: .normal)
    }

    private func showFailure(_ message: String, error: Error? = nil) {
        completionError = error ?? ShareViewError.unavailableSelection
        formStack.isHidden = true
        statusLabel.text = message
        completionButton.isHidden = false
    }

    @objc private func finish() {
        if let pendingMinderURL {
            extensionContext?.open(pendingMinderURL) { [weak self] _ in
                self?.extensionContext?.completeRequest(returningItems: nil)
            }
            return
        }
        if let completionError {
            extensionContext?.cancelRequest(withError: completionError)
        } else {
            extensionContext?.completeRequest(returningItems: nil)
        }
    }
    @objc private func cancel() { extensionContext?.cancelRequest(withError: ShareViewError.cancelled) }
}

private enum ShareViewError: LocalizedError {
    case unsupportedSelection, unavailableSelection, unavailableContainer, cancelled
    var errorDescription: String? {
        switch self {
        case .unsupportedSelection: "Unsupported selection"
        case .unavailableSelection: "Selection unavailable"
        case .unavailableContainer: "Shared container unavailable"
        case .cancelled: "Share cancelled"
        }
    }
}

private enum ShareLoadedValue {
    case selection(ShareIntakeSelection)
    case image(ImageTextIntakeResult)
    case document(ReadableDocumentIntakeResult)

    var selection: ShareIntakeSelection? {
        guard case .selection(let selection) = self else { return nil }
        return selection
    }

    var image: ImageTextIntakeResult? {
        guard case .image(let result) = self else { return nil }
        return result
    }

    var document: ReadableDocumentIntakeResult? {
        guard case .document(let result) = self else { return nil }
        return result
    }
}

private struct ShareLoadedSelection {
    let selections: [ShareIntakeSelection]
    let imageResult: ImageTextIntakeResult?
    let documentResult: ReadableDocumentIntakeResult?
}

private enum ShareAttachmentLoadError: LocalizedError {
    case unsupportedSelection
    case unavailableSelection
    case multipleImages
    case multipleDocuments
    case multipleBinaryAttachments
    case providerUnavailable(Error?)
    case imageNotUsable(ImageTextIntakeResult)
    case documentNotUsable(ReadableDocumentIntakeResult)

    var imageResult: ImageTextIntakeResult? {
        guard case .imageNotUsable(let result) = self else { return nil }
        return result
    }

    var documentResult: ReadableDocumentIntakeResult? {
        guard case .documentNotUsable(let result) = self else { return nil }
        return result
    }

    var userMessage: String {
        switch self {
        case .unsupportedSelection:
            "This selection is not supported. Share plain text, one web link, one image, or one readable document to Minder."
        case .unavailableSelection:
            "Minder could not read this selection. Nothing was added to your day."
        case .multipleImages:
            "Minder can read one image at a time. Select one image and try again."
        case .multipleDocuments:
            "Minder can read one document at a time. Select one document and try again."
        case .multipleBinaryAttachments:
            "Minder can read one image or one document at a time. Select one and try again."
        case .providerUnavailable:
            "Minder could not read the selected content. Nothing was added to your day."
        case .imageNotUsable(let result):
            ImageShareIntakePresentation(result: result).sourceDescription
        case .documentNotUsable(let result):
            ReadableDocumentIntakePresentation(result: result).sourceDescription
        }
    }

    var errorDescription: String? { userMessage }

    /// Multiple images are outside the extension's contract even when a host
    /// also supplies attributed text. Do not turn that unsupported selection
    /// into a partial share that looks complete.
    var permitsAttributedTextFallback: Bool {
        switch self {
        case .multipleImages, .multipleDocuments, .multipleBinaryAttachments:
            return false
        default:
            break
        }
        return true
    }
}
