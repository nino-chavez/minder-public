import Foundation
import PDFKit
import Testing
import UIKit
import UniformTypeIdentifiers
@testable import Minder

struct ReadableDocumentIntakeAdapterTests {
    private let context = ShareIntakeContext(
        localeIdentifier: "en_US_POSIX",
        timeZoneIdentifier: "America/Chicago",
        referenceDate: Date(timeIntervalSince1970: 1_787_479_200)
    )

    @Test func richTextDocumentExtractsIntoAnEditableProposal() throws {
        let source = NSAttributedString(
            string: "Appointment Reminder: Dental visit on August 25, 2026 at 2:30 PM at North Field"
        )
        let data = try source.data(
            from: NSRange(location: 0, length: source.length),
            documentAttributes: [.documentType: NSAttributedString.DocumentType.rtf]
        )

        let result = ReadableDocumentIntakeAdapter().intake(
            .init(data: data, declaredTypeIdentifier: UTType.rtf.identifier),
            context: context
        )

        #expect(result.extractionStatus == .extracted)
        #expect(result.provenance.sourceType == .richText)
        #expect(result.draft?.rawSelection.contains("Dental visit") == true)
        #expect(result.draft?.proposedTime?.precision == .exact)
        #expect(result.draft?.location == "North Field")
        #expect(result.uncertainties == [.formattingRemoved])
    }

    @Test func htmlDocumentRemovesMarkupBeforeParsing() {
        let data = Data("""
        <html><body>
        <script>fetch('https://example.invalid/private')</script>
        <h1>Swim &amp; lesson</h1>
        <p>August 26, 2026 at 4:00 PM at North Pool</p>
        <img src="https://example.invalid/image.png">
        </body></html>
        """.utf8)

        let result = ReadableDocumentIntakeAdapter().intake(
            .init(data: data, declaredTypeIdentifier: UTType.html.identifier),
            context: context
        )

        #expect(result.extractionStatus == .extracted)
        #expect(result.provenance.sourceType == .html)
        #expect(result.extractedText?.contains("<h1>") == false)
        #expect(result.draft?.rawSelection.contains("Swim & lesson") == true)
        #expect(result.draft?.rawSelection.contains("fetch") == false)
        #expect(result.draft?.rawSelection.contains("example.invalid") == false)
        #expect(result.uncertainties == [.formattingRemoved])
    }

    @Test func textBearingPDFExtractsLocallyWithReadingOrderWarning() {
        let renderer = UIGraphicsPDFRenderer(bounds: CGRect(x: 0, y: 0, width: 612, height: 792))
        let data = renderer.pdfData { context in
            context.beginPage()
            ("Music practice\nAugust 27, 2026 at 5:15 PM at North Studio" as NSString).draw(
                at: CGPoint(x: 48, y: 48),
                withAttributes: [.font: UIFont.systemFont(ofSize: 18)]
            )
        }

        let result = ReadableDocumentIntakeAdapter().intake(
            .init(data: data, declaredTypeIdentifier: UTType.pdf.identifier),
            context: context
        )

        #expect(result.extractionStatus == .extracted)
        #expect(result.provenance.sourceType == .pdf)
        #expect(result.provenance.pageCount == 1)
        #expect(result.extractedText?.contains("Music practice") == true)
        #expect(result.uncertainties.contains(.pdfReadingOrderMayDiffer))
    }

    @Test func plainTextFileUsesTheSameParserWithoutFormattingWarnings() {
        let text = "School conference\nAugust 28, 2026 at 9:00 AM\nLocation: North School"
        let result = ReadableDocumentIntakeAdapter().intake(
            .init(data: Data(text.utf8), declaredTypeIdentifier: UTType.plainText.identifier),
            context: context
        )

        #expect(result.extractionStatus == .extracted)
        #expect(result.draft?.location == "North School")
        #expect(result.uncertainties.isEmpty)
    }

    @Test func selectedPlainTextDoesNotMasqueradeAsAFile() {
        let selectedText = ReadableDocumentIntakeAdapter.providerTypeIdentifier(
            in: [UTType.plainText.identifier],
            hasFileRepresentation: false
        )
        let textFile = ReadableDocumentIntakeAdapter.providerTypeIdentifier(
            in: [UTType.plainText.identifier, UTType.fileURL.identifier],
            hasFileRepresentation: true
        )
        let pdf = ReadableDocumentIntakeAdapter.providerTypeIdentifier(
            in: [UTType.pdf.identifier],
            hasFileRepresentation: false
        )

        #expect(selectedText == nil)
        #expect(textFile == UTType.plainText.identifier)
        #expect(pdf == UTType.pdf.identifier)
    }

    @Test func unsupportedDocumentNeverProducesADraft() {
        let result = ReadableDocumentIntakeAdapter().intake(
            .init(data: Data("binary".utf8), declaredTypeIdentifier: UTType.zip.identifier),
            context: context
        )

        #expect(result.extractionStatus == .unsupportedInput)
        #expect(result.extractedText == nil)
        #expect(result.draft == nil)
        #expect(ReadableDocumentIntakePresentation(result: result).sourceDescription.contains("Nothing was uploaded or added"))
    }

    @Test func protectedAndOversizedPageFailuresStayExplicit() {
        let cases: [(ReadableDocumentTextExtractionError, ReadableDocumentIntakeStatus)] = [
            (.encryptedDocument, .encryptedDocument),
            (.copyingRestricted, .copyingRestricted),
            (.tooManyPages, .tooManyPages),
            (.unreadableDocument, .unreadableDocument),
            (.extractedTextTooLarge, .extractedTextTooLarge),
        ]

        for (error, expectedStatus) in cases {
            let adapter = ReadableDocumentIntakeAdapter(extractor: StubDocumentExtractor(.failure(error)))
            let result = adapter.intake(
                .init(data: Data("bounded".utf8), declaredTypeIdentifier: UTType.pdf.identifier),
                context: context
            )
            #expect(result.extractionStatus == expectedStatus)
            #expect(result.draft == nil)
        }
    }

    @Test func oversizedOriginalIsRejectedBeforeExtraction() {
        let data = Data(count: ReadableDocumentIntakeLimits.maximumInputBytes + 1)
        let extraction = ReadableDocumentTextExtraction(
            text: "This must not be used",
            sourceType: .pdf,
            pageCount: 1,
            uncertainties: []
        )
        let result = ReadableDocumentIntakeAdapter(
            extractor: StubDocumentExtractor(.success(extraction))
        ).intake(
            .init(data: data, declaredTypeIdentifier: UTType.pdf.identifier),
            context: context
        )

        #expect(result.extractionStatus == .oversizedDocument)
        #expect(result.draft == nil)
    }

    @Test func fileBackedInputReadsOnlyTheBoundedPrefix() throws {
        let fileURL = URL.temporaryDirectory.appending(path: "ReadableDocumentOversized-(UUID().uuidString).txt")
        defer { try? FileManager.default.removeItem(at: fileURL) }
        _ = FileManager.default.createFile(atPath: fileURL.path, contents: nil)
        let handle = try FileHandle(forWritingTo: fileURL)
        try handle.truncate(atOffset: UInt64(ReadableDocumentIntakeLimits.maximumInputBytes + 1))
        try handle.close()

        let extraction = ReadableDocumentTextExtraction(
            text: "This must not be used",
            sourceType: .plainText,
            pageCount: nil,
            uncertainties: []
        )
        let result = ReadableDocumentIntakeAdapter(
            extractor: StubDocumentExtractor(.success(extraction))
        ).intake(
            fileAt: fileURL,
            declaredTypeIdentifier: UTType.plainText.identifier,
            context: context
        )

        #expect(result.extractionStatus == .oversizedDocument)
        #expect(result.draft == nil)
    }

    @Test func emptyAndOversizedExtractedTextDoNotCreateDrafts() {
        let empty = ReadableDocumentTextExtraction(
            text: " \n ",
            sourceType: .pdf,
            pageCount: 1,
            uncertainties: []
        )
        let tooLarge = ReadableDocumentTextExtraction(
            text: String(repeating: "x", count: ReadableDocumentIntakeLimits.maximumExtractedTextBytes + 1),
            sourceType: .pdf,
            pageCount: 1,
            uncertainties: []
        )

        let emptyResult = ReadableDocumentIntakeAdapter(
            extractor: StubDocumentExtractor(.success(empty))
        ).intake(
            .init(data: Data("bounded".utf8), declaredTypeIdentifier: UTType.pdf.identifier),
            context: context
        )
        let tooLargeResult = ReadableDocumentIntakeAdapter(
            extractor: StubDocumentExtractor(.success(tooLarge))
        ).intake(
            .init(data: Data("bounded".utf8), declaredTypeIdentifier: UTType.pdf.identifier),
            context: context
        )

        #expect(emptyResult.extractionStatus == .emptyText)
        #expect(emptyResult.draft == nil)
        #expect(tooLargeResult.extractionStatus == .extractedTextTooLarge)
        #expect(tooLargeResult.draft == nil)
    }

    @Test func documentMetadataAndTextSurviveTheDurableReviewQueue() throws {
        let extraction = ReadableDocumentTextExtraction(
            text: "Therapy visit\nAugust 29, 2026 at 11:00 AM at North Clinic",
            sourceType: .pdf,
            pageCount: 2,
            uncertainties: [.formattingRemoved, .pdfReadingOrderMayDiffer]
        )
        let result = ReadableDocumentIntakeAdapter(
            extractor: StubDocumentExtractor(.success(extraction))
        ).intake(
            .init(data: Data("bounded".utf8), declaredTypeIdentifier: UTType.pdf.identifier),
            context: context
        )
        let presentation = ReadableDocumentIntakePresentation(result: result)
        let draft = try #require(result.draft).attaching(adapterMetadata: presentation.metadata)
        let directory = URL.temporaryDirectory.appending(path: "ReadableDocumentIntake-(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: directory) }

        let store = SharePendingDraftStore(containerURL: directory)
        _ = try store.enqueue(draft, now: context.referenceDate ?? .now, lifetime: nil)
        let queued = try store.load(now: context.referenceDate ?? .now)
        let loaded = try #require(queued)

        #expect(loaded.draft.rawSelection == extraction.text)
        #expect(loaded.draft.adapterMetadata?.adapterKind == "Local document text extraction")
        #expect(loaded.draft.adapterMetadata?.isOnDevice == true)
        #expect(loaded.draft.adapterMetadata?.originalContentRetained == false)
        #expect(loaded.draft.adapterMetadata?.sourceDescription.contains("original document was not retained") == true)
        #expect(loaded.draft.adapterMetadata?.uncertaintyDescriptions.count == 2)

        let incoming = SharedActivityIncomingContext(envelope: loaded)
        #expect(incoming.editorDraft.notes.contains(where: { $0.contains("Document text was extracted on this device") }))
        #expect(incoming.uncertaintyDescriptions.contains(where: { $0.contains("PDF text order") }))
    }

    @Test func extractedDocumentTextIsDeduplicatedAgainstProviderText() {
        let extraction = ReadableDocumentTextExtraction(
            text: "Dance rehearsal",
            sourceType: .pdf,
            pageCount: 1,
            uncertainties: []
        )
        let result = ReadableDocumentIntakeAdapter(
            extractor: StubDocumentExtractor(.success(extraction))
        ).intake(
            .init(data: Data("bounded".utf8), declaredTypeIdentifier: UTType.pdf.identifier),
            context: context
        )

        let selections = ReadableDocumentShareIntakeSelectionMerge.includingExtractedText(
            result,
            in: [.plainText("Dance rehearsal")]
        )

        #expect(selections == [.plainText("Dance rehearsal")])
    }
}

private struct StubDocumentExtractor: ReadableDocumentTextExtracting {
    let result: Result<ReadableDocumentTextExtraction, ReadableDocumentTextExtractionError>

    init(_ result: Result<ReadableDocumentTextExtraction, ReadableDocumentTextExtractionError>) {
        self.result = result
    }

    func extractText(
        from data: Data,
        declaredTypeIdentifier: String
    ) throws -> ReadableDocumentTextExtraction {
        try result.get()
    }
}
