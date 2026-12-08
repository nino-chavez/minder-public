import Foundation
import PDFKit
import UniformTypeIdentifiers
import UIKit

/// One document the person explicitly selected in another app. The byte buffer
/// exists only for the duration of `intake`; only extracted text can leave it.
struct ReadableDocumentIntakeInput {
    let data: Data
    let declaredTypeIdentifier: String
}

enum ReadableDocumentSourceType: String, Equatable, Sendable {
    case pdf
    case richText
    case html
    case plainText
}

enum ReadableDocumentIntakeAdapterKind: String, Equatable, Sendable {
    case localTextExtraction
}

enum ReadableDocumentIntakeStatus: String, Equatable, Sendable {
    case extracted
    case unsupportedInput
    case oversizedDocument
    case tooManyPages
    case encryptedDocument
    case copyingRestricted
    case unreadableDocument
    case emptyText
    case extractedTextTooLarge
}

enum ReadableDocumentIntakeUncertainty: String, Equatable, CaseIterable, Sendable {
    case formattingRemoved
    case pdfReadingOrderMayDiffer
}

struct ReadableDocumentIntakeProvenance: Equatable, Sendable {
    let adapter: ReadableDocumentIntakeAdapterKind
    let isOnDevice: Bool
    let declaredTypeIdentifier: String
    let sourceType: ReadableDocumentSourceType?
    let pageCount: Int?
}

/// A local text proposal. It contains no file URL or original document bytes
/// and cannot create an activity without the Share-sheet review.
struct ReadableDocumentIntakeResult: Equatable, Sendable {
    let provenance: ReadableDocumentIntakeProvenance
    let extractionStatus: ReadableDocumentIntakeStatus
    let extractedText: String?
    let uncertainties: [ReadableDocumentIntakeUncertainty]
    let draft: SharePendingDraft?
}

enum ReadableDocumentIntakeLimits {
    static let maximumInputBytes = 10_000_000
    static let maximumPageCount = 100
    static let maximumExtractedTextBytes = ShareIntakeLimits.maximumSelectionBytes
}

struct ReadableDocumentTextExtraction: Equatable, Sendable {
    let text: String
    let sourceType: ReadableDocumentSourceType
    let pageCount: Int?
    let uncertainties: [ReadableDocumentIntakeUncertainty]
}

enum ReadableDocumentTextExtractionError: Error, Equatable {
    case unsupportedInput
    case tooManyPages
    case encryptedDocument
    case copyingRestricted
    case unreadableDocument
    case extractedTextTooLarge
}

protocol ReadableDocumentTextExtracting {
    func extractText(
        from data: Data,
        declaredTypeIdentifier: String
    ) throws -> ReadableDocumentTextExtraction
}

struct LocalReadableDocumentTextExtractor: ReadableDocumentTextExtracting {
    func extractText(
        from data: Data,
        declaredTypeIdentifier: String
    ) throws -> ReadableDocumentTextExtraction {
        guard let sourceType = ReadableDocumentIntakeAdapter.sourceType(for: declaredTypeIdentifier) else {
            throw ReadableDocumentTextExtractionError.unsupportedInput
        }

        switch sourceType {
        case .pdf:
            guard let document = PDFDocument(data: data) else {
                throw ReadableDocumentTextExtractionError.unreadableDocument
            }
            guard !document.isEncrypted else {
                throw ReadableDocumentTextExtractionError.encryptedDocument
            }
            guard document.allowsCopying else {
                throw ReadableDocumentTextExtractionError.copyingRestricted
            }
            guard document.pageCount <= ReadableDocumentIntakeLimits.maximumPageCount else {
                throw ReadableDocumentTextExtractionError.tooManyPages
            }
            var pageTexts: [String] = []
            var extractedByteCount = 0
            for pageIndex in 0..<document.pageCount {
                let pageText = document.page(at: pageIndex)?.string ?? ""
                extractedByteCount += pageText.lengthOfBytes(using: .utf8)
                if !pageTexts.isEmpty { extractedByteCount += 1 }
                guard extractedByteCount <= ReadableDocumentIntakeLimits.maximumExtractedTextBytes else {
                    throw ReadableDocumentTextExtractionError.extractedTextTooLarge
                }
                pageTexts.append(pageText)
            }
            return .init(
                text: pageTexts.joined(separator: "\n"),
                sourceType: .pdf,
                pageCount: document.pageCount,
                uncertainties: [.formattingRemoved, .pdfReadingOrderMayDiffer]
            )

        case .richText:
            return .init(
                text: try attributedString(from: data, documentType: .rtf),
                sourceType: .richText,
                pageCount: nil,
                uncertainties: [.formattingRemoved]
            )

        case .html:
            return .init(
                text: try htmlString(from: data),
                sourceType: .html,
                pageCount: nil,
                uncertainties: [.formattingRemoved]
            )

        case .plainText:
            let text = String(data: data, encoding: .utf8)
                ?? String(data: data, encoding: .utf16)
            guard let text else {
                throw ReadableDocumentTextExtractionError.unreadableDocument
            }
            return .init(
                text: text,
                sourceType: .plainText,
                pageCount: nil,
                uncertainties: []
            )
        }
    }

    private func attributedString(
        from data: Data,
        documentType: NSAttributedString.DocumentType
    ) throws -> String {
        do {
            return try NSAttributedString(
                data: data,
                options: [.documentType: documentType],
                documentAttributes: nil
            ).string
        } catch {
            throw ReadableDocumentTextExtractionError.unreadableDocument
        }
    }

    /// Converts bounded HTML bytes to text without using a web view, fetching
    /// linked resources, executing scripts, or resolving a base URL.
    private func htmlString(from data: Data) throws -> String {
        guard var html = String(data: data, encoding: .utf8)
                ?? String(data: data, encoding: .utf16) else {
            throw ReadableDocumentTextExtractionError.unreadableDocument
        }
        for element in ["script", "style"] {
            html = removingElement(named: element, from: html)
        }
        html = html.replacingOccurrences(
            of: "(?i)<br\\s*/?>|</(?:p|div|li|h[1-6]|tr|section|article)\\s*>",
            with: "\n",
            options: .regularExpression
        )
        html = html.replacingOccurrences(
            of: "(?s)<[^>]+>",
            with: " ",
            options: .regularExpression
        )
        let namedEntities = [
            ("&nbsp;", " "),
            ("&quot;", "\""),
            ("&#39;", "'"),
            ("&apos;", "'"),
            ("&lt;", "<"),
            ("&gt;", ">"),
            ("&amp;", "&"),
        ]
        for (entity, value) in namedEntities {
            html = html.replacingOccurrences(of: entity, with: value, options: .caseInsensitive)
        }
        return decodingNumericHTMLEntities(in: html)
    }

    private func removingElement(named element: String, from input: String) -> String {
        let escapedElement = NSRegularExpression.escapedPattern(for: element)
        guard let expression = try? NSRegularExpression(
            pattern: "<\(escapedElement)\\b[^>]*>.*?</\(escapedElement)\\s*>",
            options: [.caseInsensitive, .dotMatchesLineSeparators]
        ) else {
            return input
        }
        return expression.stringByReplacingMatches(
            in: input,
            range: NSRange(location: 0, length: (input as NSString).length),
            withTemplate: " "
        )
    }

    private func decodingNumericHTMLEntities(in text: String) -> String {
        guard let expression = try? NSRegularExpression(pattern: "&#(?:x([0-9a-fA-F]+)|([0-9]+));") else {
            return text
        }
        let mutable = NSMutableString(string: text)
        let matches = expression.matches(
            in: text,
            range: NSRange(location: 0, length: (text as NSString).length)
        )
        for match in matches.reversed() {
            let hexadecimalRange = match.range(at: 1)
            let decimalRange = match.range(at: 2)
            let digits: String
            let radix: Int
            if hexadecimalRange.location != NSNotFound {
                digits = (text as NSString).substring(with: hexadecimalRange)
                radix = 16
            } else {
                digits = (text as NSString).substring(with: decimalRange)
                radix = 10
            }
            guard let value = UInt32(digits, radix: radix), let scalar = UnicodeScalar(value) else {
                continue
            }
            mutable.replaceCharacters(in: match.range, with: String(scalar))
        }
        return mutable as String
    }
}

/// Local-only adapter for PDF, RTF, HTML, and plain-text files. It has no
/// persistence, networking, AI, host-launch, SwiftData, or EventKit behavior.
struct ReadableDocumentIntakeAdapter {
    private let extractor: any ReadableDocumentTextExtracting

    init(extractor: any ReadableDocumentTextExtracting = LocalReadableDocumentTextExtractor()) {
        self.extractor = extractor
    }

    /// Reads at most the configured document limit plus one byte from the
    /// provider's temporary file. The temporary URL is never retained.
    func intake(
        fileAt url: URL,
        declaredTypeIdentifier: String,
        context: ShareIntakeContext = .init()
    ) -> ReadableDocumentIntakeResult {
        do {
            let handle = try FileHandle(forReadingFrom: url)
            defer { try? handle.close() }
            let data = try handle.read(
                upToCount: ReadableDocumentIntakeLimits.maximumInputBytes + 1
            ) ?? Data()
            return intake(
                .init(data: data, declaredTypeIdentifier: declaredTypeIdentifier),
                context: context
            )
        } catch {
            return result(
                status: .unreadableDocument,
                provenance: provenance(
                    declaredTypeIdentifier: declaredTypeIdentifier,
                    sourceType: Self.sourceType(for: declaredTypeIdentifier),
                    pageCount: nil
                )
            )
        }
    }

    func intake(
        _ input: ReadableDocumentIntakeInput,
        context: ShareIntakeContext = .init()
    ) -> ReadableDocumentIntakeResult {
        let sourceType = Self.sourceType(for: input.declaredTypeIdentifier)
        let initialProvenance = provenance(
            declaredTypeIdentifier: input.declaredTypeIdentifier,
            sourceType: sourceType,
            pageCount: nil
        )

        guard sourceType != nil else {
            return result(status: .unsupportedInput, provenance: initialProvenance)
        }
        guard input.data.count <= ReadableDocumentIntakeLimits.maximumInputBytes else {
            return result(status: .oversizedDocument, provenance: initialProvenance)
        }

        let extraction: ReadableDocumentTextExtraction
        do {
            extraction = try extractor.extractText(
                from: input.data,
                declaredTypeIdentifier: input.declaredTypeIdentifier
            )
        } catch let error as ReadableDocumentTextExtractionError {
            return result(status: status(for: error), provenance: initialProvenance)
        } catch {
            return result(status: .unreadableDocument, provenance: initialProvenance)
        }

        let extractedText = normalized(extraction.text)
        let finalProvenance = provenance(
            declaredTypeIdentifier: input.declaredTypeIdentifier,
            sourceType: extraction.sourceType,
            pageCount: extraction.pageCount
        )
        guard !extractedText.isEmpty else {
            return result(status: .emptyText, provenance: finalProvenance)
        }
        guard extractedText.lengthOfBytes(using: .utf8) <= ReadableDocumentIntakeLimits.maximumExtractedTextBytes else {
            return result(status: .extractedTextTooLarge, provenance: finalProvenance)
        }

        do {
            let draft = try ShareIntakeParser.parse(.plainText(extractedText), context: context)
            return .init(
                provenance: finalProvenance,
                extractionStatus: .extracted,
                extractedText: extractedText,
                uncertainties: extraction.uncertainties,
                draft: draft
            )
        } catch {
            return result(status: .extractedTextTooLarge, provenance: finalProvenance)
        }
    }

    /// Selected text and a plain-text file can advertise the same UTI. Plain
    /// text becomes a document only when the item provider also vends a file.
    nonisolated static func providerTypeIdentifier(
        in identifiers: [String],
        hasFileRepresentation: Bool
    ) -> String? {
        if let explicitDocumentType = identifiers.first(where: { identifier in
            guard let sourceType = sourceType(for: identifier) else { return false }
            return sourceType != .plainText
        }) {
            return explicitDocumentType
        }
        guard hasFileRepresentation else { return nil }
        return identifiers.first { sourceType(for: $0) == .plainText }
    }

    nonisolated static func sourceType(for identifier: String) -> ReadableDocumentSourceType? {
        guard let type = UTType(identifier) else { return nil }
        if type.conforms(to: .pdf) { return .pdf }
        if type.conforms(to: .rtf) { return .richText }
        if type.conforms(to: .html) { return .html }
        if type.conforms(to: .plainText) { return .plainText }
        return nil
    }

    private func status(for error: ReadableDocumentTextExtractionError) -> ReadableDocumentIntakeStatus {
        switch error {
        case .unsupportedInput: .unsupportedInput
        case .tooManyPages: .tooManyPages
        case .encryptedDocument: .encryptedDocument
        case .copyingRestricted: .copyingRestricted
        case .unreadableDocument: .unreadableDocument
        case .extractedTextTooLarge: .extractedTextTooLarge
        }
    }

    private func normalized(_ text: String) -> String {
        text
            .replacingOccurrences(of: "\0", with: "")
            .replacingOccurrences(of: "[ \\t]+\\n", with: "\n", options: .regularExpression)
            .replacingOccurrences(of: "\\n{3,}", with: "\n\n", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func provenance(
        declaredTypeIdentifier: String,
        sourceType: ReadableDocumentSourceType?,
        pageCount: Int?
    ) -> ReadableDocumentIntakeProvenance {
        .init(
            adapter: .localTextExtraction,
            isOnDevice: true,
            declaredTypeIdentifier: declaredTypeIdentifier,
            sourceType: sourceType,
            pageCount: pageCount
        )
    }

    private func result(
        status: ReadableDocumentIntakeStatus,
        provenance: ReadableDocumentIntakeProvenance
    ) -> ReadableDocumentIntakeResult {
        .init(
            provenance: provenance,
            extractionStatus: status,
            extractedText: nil,
            uncertainties: [],
            draft: nil
        )
    }
}
