import Foundation

/// Text-only presentation details for one document explicitly selected in the
/// Share sheet. The original bytes and any temporary provider URL are gone.
struct ReadableDocumentIntakePresentation: Equatable, Sendable {
    let sourceDescription: String
    let uncertaintyDescription: String?

    init(result: ReadableDocumentIntakeResult) {
        self.result = result
        sourceDescription = Self.sourceDescription(for: result)
        let uncertaintyText = Self.uncertaintyMessages(for: result).joined(separator: "; ")
        uncertaintyDescription = uncertaintyText.isEmpty ? nil : uncertaintyText
    }

    var metadata: ShareIntakeAdapterMetadata {
        .init(
            adapterKind: "Local document text extraction",
            isOnDevice: result.provenance.isOnDevice,
            originalContentRetained: false,
            declaredTypeIdentifier: result.provenance.declaredTypeIdentifier,
            recognitionStatus: result.extractionStatus.rawValue,
            lowestRecognitionConfidence: nil,
            sourceDescription: sourceDescription,
            uncertaintyDescriptions: Self.uncertaintyMessages(for: result)
        )
    }

    private let result: ReadableDocumentIntakeResult

    static func sourceDescription(for result: ReadableDocumentIntakeResult) -> String {
        switch result.extractionStatus {
        case .extracted:
            "Document text was extracted on this device. The original document was not retained."
        case .unsupportedInput:
            "Minder supports one PDF, rich-text, HTML, or plain-text document at a time. Nothing was uploaded or added."
        case .oversizedDocument:
            "This document is too large for local review in Minder. Nothing was uploaded or added."
        case .tooManyPages:
            "This document has too many pages for local review in Minder. Nothing was uploaded or added."
        case .encryptedDocument:
            "Minder cannot read an encrypted document. Nothing was uploaded or added."
        case .copyingRestricted:
            "This document does not permit text extraction. Nothing was uploaded or added."
        case .unreadableDocument:
            "The selected document could not be read. Nothing was uploaded or added."
        case .emptyText:
            "No readable text was found. Try sharing one page as a screenshot. Nothing was uploaded or added."
        case .extractedTextTooLarge:
            "The readable text is too large for one Minder draft. Share a shorter document. Nothing was uploaded or added."
        }
    }

    private static func uncertaintyMessages(
        for result: ReadableDocumentIntakeResult
    ) -> [String] {
        result.uncertainties.map { uncertainty in
            switch uncertainty {
            case .formattingRemoved:
                "Document formatting was removed; check headings and lists"
            case .pdfReadingOrderMayDiffer:
                "PDF text order may differ from the page layout"
            }
        }
    }
}

/// Adds locally extracted document text to the existing provider selections
/// without replacing explicit text or producing duplicate raw content.
enum ReadableDocumentShareIntakeSelectionMerge {
    static func includingExtractedText(
        _ result: ReadableDocumentIntakeResult,
        in selections: [ShareIntakeSelection]
    ) -> [ShareIntakeSelection] {
        guard let extractedText = result.extractedText?.trimmingCharacters(in: .whitespacesAndNewlines),
              !extractedText.isEmpty else {
            return ImageShareIntakeSelectionMerge.deduplicatingPlainText(in: selections)
        }
        return ImageShareIntakeSelectionMerge.deduplicatingPlainText(
            in: selections + [.plainText(extractedText)]
        )
    }
}
