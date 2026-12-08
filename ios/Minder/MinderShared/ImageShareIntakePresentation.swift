import Foundation

/// Text-only presentation details for one image that the person explicitly
/// chose in the Share sheet. This deliberately never retains image bytes or a
/// file URL after `ImageTextIntakeAdapter` has returned its OCR result.
struct ImageShareIntakePresentation: Equatable, Sendable {
    let sourceDescription: String
    let uncertaintyDescription: String?

    init(result: ImageTextIntakeResult) {
        self.result = result
        sourceDescription = Self.sourceDescription(for: result)
        uncertaintyDescription = Self.uncertaintyMessages(for: result).joined(separator: "; ").nilIfEmpty
    }

    var metadata: ShareIntakeAdapterMetadata {
        .init(
            adapterKind: "Vision text recognition",
            isOnDevice: true,
            originalContentRetained: false,
            declaredTypeIdentifier: result.provenance.declaredTypeIdentifier,
            recognitionStatus: result.recognitionStatus.rawValue,
            lowestRecognitionConfidence: result.lowestRecognitionConfidence,
            sourceDescription: sourceDescription,
            uncertaintyDescriptions: Self.uncertaintyMessages(for: result)
        )
    }

    private let result: ImageTextIntakeResult

    static func sourceDescription(for result: ImageTextIntakeResult) -> String {
        switch result.recognitionStatus {
        case .recognized, .recognizedWithLowConfidence:
            return "Image text was recognized on this device. The original image was not retained."
        case .emptyText:
            return "No readable text was found in the selected image. The original image was not retained."
        case .recognitionFailed:
            return "Minder could not recognize text in the selected image. The original image was not retained."
        case .unsupportedInput:
            return "The selected item was not a supported image. It was not retained."
        case .corruptImage:
            return "The selected image could not be read. It was not retained."
        case .oversizedImage:
            return "The selected image was too large to process on this device. It was not retained."
        case .recognizedTextTooLarge:
            return "The text recognized from the selected image was too large for Minder. The image was not retained."
        }
    }

    static func uncertaintyMessages(for result: ImageTextIntakeResult) -> [String] {
        var messages = result.uncertainties.map { uncertainty in
            switch uncertainty {
            case .recognitionMayContainErrors:
                "Image text may contain recognition errors"
            case .lowRecognitionConfidence:
                "some image text had low recognition confidence"
            case .noRecognizedText:
                "no readable image text was found"
            }
        }
        if case .recognizedWithLowConfidence = result.recognitionStatus,
           !messages.contains("some image text had low recognition confidence") {
            messages.append("some image text had low recognition confidence")
        }
        return messages
    }
}

private extension String {
    var nilIfEmpty: String? { isEmpty ? nil : self }
}

/// Merges one local OCR result with text and URL values in host order. Exact
/// duplicate plain text is omitted while the explicitly selected provider text
/// remains the first retained copy.
enum ImageShareIntakeSelectionMerge {
    static func includingRecognizedText(
        _ result: ImageTextIntakeResult,
        in selections: [ShareIntakeSelection]
    ) -> [ShareIntakeSelection] {
        guard let recognizedText = result.recognizedText?.trimmingCharacters(in: .whitespacesAndNewlines),
              !recognizedText.isEmpty else {
            return deduplicatingPlainText(in: selections)
        }
        return deduplicatingPlainText(in: selections + [.plainText(recognizedText)])
    }

    static func deduplicatingPlainText(in selections: [ShareIntakeSelection]) -> [ShareIntakeSelection] {
        var seenText = Set<String>()
        return selections.filter { selection in
            guard case .plainText(let text) = selection else { return true }
            let normalized = text.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !normalized.isEmpty else { return false }
            return seenText.insert(normalized).inserted
        }
    }
}
