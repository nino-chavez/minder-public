import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers
import Vision

/// A bounded image selected by the person from another app. The adapter keeps
/// this data only for the duration of `intake`; callers choose whether to
/// persist the resulting text-only draft.
struct ImageTextIntakeInput {
    let data: Data
    let declaredTypeIdentifier: String?

    init(data: Data, declaredTypeIdentifier: String? = nil) {
        self.data = data
        self.declaredTypeIdentifier = declaredTypeIdentifier
    }
}

enum ImageTextIntakeSourceType: String, Equatable, Sendable {
    case image
}

enum ImageTextIntakeAdapterKind: String, Equatable, Sendable {
    case visionTextRecognition
}

enum ImageTextRecognitionStatus: String, Equatable, Sendable {
    case recognized
    case recognizedWithLowConfidence
    case emptyText
    case recognitionFailed
    case unsupportedInput
    case corruptImage
    case oversizedImage
    case recognizedTextTooLarge
}

enum ImageTextIntakeUncertainty: String, Equatable, CaseIterable, Sendable {
    /// OCR text is always a proposal and can differ from what the image says.
    case recognitionMayContainErrors
    case lowRecognitionConfidence
    case noRecognizedText
}

struct ImageTextIntakeProvenance: Equatable, Sendable {
    let adapter: ImageTextIntakeAdapterKind
    let isOnDevice: Bool
    let declaredTypeIdentifier: String?
    let normalizedOrientationAndScale: Bool
}

/// The text-only outcome of inspecting one selected image. `draft` is nil for
/// rejected or unresolved input, so this result can never create an activity
/// on its own.
struct ImageTextIntakeResult: Equatable, Sendable {
    let sourceType: ImageTextIntakeSourceType
    let provenance: ImageTextIntakeProvenance
    let recognitionStatus: ImageTextRecognitionStatus
    let recognizedText: String?
    let lowestRecognitionConfidence: Float?
    let uncertainties: [ImageTextIntakeUncertainty]
    let draft: SharePendingDraft?
}

struct ImageTextRecognition: Equatable, Sendable {
    struct Observation: Equatable, Sendable {
        let text: String
        let confidence: Float
    }

    let observations: [Observation]
}

/// Injectable so adapter contract tests do not rely on Vision's language,
/// font, or simulator behavior.
protocol ImageTextRecognizing {
    func recognizeText(in image: CGImage) throws -> ImageTextRecognition
}

struct VisionImageTextRecognizer: ImageTextRecognizing {
    func recognizeText(in image: CGImage) throws -> ImageTextRecognition {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = true

        let handler = VNImageRequestHandler(cgImage: image, options: [:])
        try handler.perform([request])

        let observations = (request.results ?? []).compactMap { observation -> ImageTextRecognition.Observation? in
            guard let candidate = observation.topCandidates(1).first else { return nil }
            return .init(text: candidate.string, confidence: candidate.confidence)
        }
        return .init(observations: observations)
    }
}

enum ImageTextIntakeLimits {
    /// Bound compressed input before ImageIO has a chance to decode it.
    static let maximumInputBytes = 10_000_000
    /// Bound source dimensions and total decoded pixels to avoid image bombs.
    static let maximumSourceDimension = 8_192
    static let maximumSourcePixels = 20_000_000
    /// Vision receives an oriented image no larger than this longest edge.
    static let maximumNormalizedDimension = 2_048
    static let maximumRecognizedTextBytes = ShareIntakeLimits.maximumSelectionBytes
    static let lowConfidenceThreshold: Float = 0.75
}

/// Local-only OCR adapter for a user-selected screenshot, flyer, or other
/// raster image. It deliberately has no persistence, networking, UI, or host
/// launch behavior.
struct ImageTextIntakeAdapter {
    private let recognizer: any ImageTextRecognizing
    private let normalizer: ImageTextInputNormalizing

    init(
        recognizer: any ImageTextRecognizing = VisionImageTextRecognizer(),
        normalizer: ImageTextInputNormalizing = .init()
    ) {
        self.recognizer = recognizer
        self.normalizer = normalizer
    }

    func intake(
        _ input: ImageTextIntakeInput,
        context: ShareIntakeContext = .init()
    ) -> ImageTextIntakeResult {
        let inputProvenance = provenance(
            declaredTypeIdentifier: input.declaredTypeIdentifier,
            normalizedOrientationAndScale: false
        )

        guard declaresAnImage(input.declaredTypeIdentifier) else {
            return result(status: .unsupportedInput, provenance: inputProvenance)
        }
        guard input.data.count <= ImageTextIntakeLimits.maximumInputBytes else {
            return result(status: .oversizedImage, provenance: inputProvenance)
        }

        let image: CGImage
        do {
            image = try normalizer.normalizedImage(from: input.data)
        } catch ImageTextInputNormalizing.Error.oversizedImage {
            return result(status: .oversizedImage, provenance: inputProvenance)
        } catch {
            return result(status: .corruptImage, provenance: inputProvenance)
        }
        let normalizedProvenance = provenance(
            declaredTypeIdentifier: input.declaredTypeIdentifier,
            normalizedOrientationAndScale: true
        )

        let recognition: ImageTextRecognition
        do {
            recognition = try recognizer.recognizeText(in: image)
        } catch {
            return result(status: .recognitionFailed, provenance: normalizedProvenance)
        }

        let observations = recognition.observations.filter { !$0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        guard !observations.isEmpty else {
            return result(
                status: .emptyText,
                provenance: normalizedProvenance,
                uncertainties: [.noRecognizedText]
            )
        }

        let text = observations.map(\.text).joined(separator: "\n")
        guard text.lengthOfBytes(using: .utf8) <= ImageTextIntakeLimits.maximumRecognizedTextBytes else {
            return result(status: .recognizedTextTooLarge, provenance: normalizedProvenance)
        }

        let lowestConfidence = observations.map(\.confidence).min()
        var uncertainties: [ImageTextIntakeUncertainty] = [.recognitionMayContainErrors]
        let status: ImageTextRecognitionStatus
        if let lowestConfidence, lowestConfidence < ImageTextIntakeLimits.lowConfidenceThreshold {
            status = .recognizedWithLowConfidence
            uncertainties.append(.lowRecognitionConfidence)
        } else {
            status = .recognized
        }

        do {
            let draft = try ShareIntakeParser.parse(.plainText(text), context: context)
            return .init(
                sourceType: .image,
                provenance: normalizedProvenance,
                recognitionStatus: status,
                recognizedText: text,
                lowestRecognitionConfidence: lowestConfidence,
                uncertainties: uncertainties,
                draft: draft
            )
        } catch {
            // The adapter already bounds OCR output. Keep this honest if the
            // downstream parser gains a stricter limit later.
            return result(status: .recognizedTextTooLarge, provenance: normalizedProvenance)
        }
    }

    private func declaresAnImage(_ identifier: String?) -> Bool {
        guard let identifier else { return true }
        return UTType(identifier)?.conforms(to: .image) == true
    }

    private func provenance(
        declaredTypeIdentifier: String?,
        normalizedOrientationAndScale: Bool
    ) -> ImageTextIntakeProvenance {
        .init(
            adapter: .visionTextRecognition,
            isOnDevice: true,
            declaredTypeIdentifier: declaredTypeIdentifier,
            normalizedOrientationAndScale: normalizedOrientationAndScale
        )
    }

    private func result(
        status: ImageTextRecognitionStatus,
        provenance: ImageTextIntakeProvenance,
        uncertainties: [ImageTextIntakeUncertainty] = []
    ) -> ImageTextIntakeResult {
        .init(
            sourceType: .image,
            provenance: provenance,
            recognitionStatus: status,
            recognizedText: nil,
            lowestRecognitionConfidence: nil,
            uncertainties: uncertainties,
            draft: nil
        )
    }
}

/// Decodes only a bounded raster image and produces an upright, size-limited
/// CGImage for Vision. The original byte buffer is never retained.
struct ImageTextInputNormalizing {
    enum Error: Swift.Error {
        case corruptImage
        case oversizedImage
    }

    func normalizedImage(from data: Data) throws -> CGImage {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              CGImageSourceGetCount(source) >= 1,
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = properties[kCGImagePropertyPixelWidth] as? NSNumber,
              let height = properties[kCGImagePropertyPixelHeight] as? NSNumber else {
            throw Error.corruptImage
        }

        let sourceWidth = width.intValue
        let sourceHeight = height.intValue
        let pixels = Int64(sourceWidth) * Int64(sourceHeight)
        guard sourceWidth > 0, sourceHeight > 0 else {
            throw Error.corruptImage
        }
        guard
              sourceWidth <= ImageTextIntakeLimits.maximumSourceDimension,
              sourceHeight <= ImageTextIntakeLimits.maximumSourceDimension,
              pixels <= ImageTextIntakeLimits.maximumSourcePixels else {
            throw Error.oversizedImage
        }
        let thumbnailOptions: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: ImageTextIntakeLimits.maximumNormalizedDimension
        ]
        guard let output = CGImageSourceCreateThumbnailAtIndex(source, 0, thumbnailOptions as CFDictionary) else {
            throw Error.corruptImage
        }
        return output
    }
}
