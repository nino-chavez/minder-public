import CoreGraphics
import Foundation
import ImageIO
import Testing
import UIKit
@testable import Minder

struct ImageTextIntakeAdapterTests {
    private let context = ShareIntakeContext(localeIdentifier: "en_US", timeZoneIdentifier: "America/Chicago")

    @Test func fakeRecognizerProducesTextOnlyDraftThroughTheExistingParser() throws {
        let adapter = ImageTextIntakeAdapter(recognizer: FakeRecognizer(
            observations: [
                .init(text: "Dentist", confidence: 0.98),
                .init(text: "2026-08-25 14:30", confidence: 0.96),
                .init(text: "Location: North Field", confidence: 0.97),
                .init(text: "People: Jordan, Casey", confidence: 0.99)
            ]
        ))

        let result = adapter.intake(try fixtureInput(), context: context)

        #expect(result.sourceType == .image)
        #expect(result.provenance.adapter == .visionTextRecognition)
        #expect(result.provenance.isOnDevice)
        #expect(result.provenance.normalizedOrientationAndScale)
        #expect(result.recognitionStatus == .recognized)
        #expect(result.recognizedText == "Dentist\n2026-08-25 14:30\nLocation: North Field\nPeople: Jordan, Casey")
        #expect(result.uncertainties == [.recognitionMayContainErrors])
        #expect(result.draft?.rawSelection == result.recognizedText)
        #expect(result.draft?.proposedTime?.precision == .exact)
        #expect(result.draft?.location == "North Field")
        #expect(result.draft?.people == ["Jordan", "Casey"])
    }

    @Test func lowConfidenceAndAmbiguousNaturalLanguageStayExplicitForReview() throws {
        let adapter = ImageTextIntakeAdapter(recognizer: FakeRecognizer(
            observations: [.init(text: "Tomorrow after school", confidence: 0.42)]
        ))

        let result = adapter.intake(try fixtureInput(), context: context)

        #expect(result.recognitionStatus == .recognizedWithLowConfidence)
        #expect(result.lowestRecognitionConfidence == 0.42)
        #expect(result.uncertainties.contains(.recognitionMayContainErrors))
        #expect(result.uncertainties.contains(.lowRecognitionConfidence))
        #expect(result.draft?.proposedTime?.precision == .ambiguous)
        #expect(result.draft?.uncertainties.contains(.ambiguousTimePhrase) == true)
    }

    @Test func fullMessageScreenshotSelectsLatestAppointmentAndFlagsMultipleTimes() throws {
        let adapter = ImageTextIntakeAdapter(recognizer: FakeRecognizer(
            observations: [
                .init(text: "1:10", confidence: 0.99),
                .init(text: "Thu, Jul 30 at 10:31 AM", confidence: 0.98),
                .init(text: "Appointment Reminder: 60 min", confidence: 0.98),
                .init(text: "Thai Deep Tissue Massage on", confidence: 0.98),
                .init(text: "Thursday, July 30 at 12:30 pm at", confidence: 0.98),
                .init(text: "Kae's Thai Massage. Replies will not be received - automated message.", confidence: 0.98),
                .init(text: "Sat, Aug 8 at 3:30 PM", confidence: 0.98),
                .init(text: "Appointment Reminder: 90 min", confidence: 0.98),
                .init(text: "Thai Deep Tissue Massage on", confidence: 0.98),
                .init(text: "Saturday, August 8 at 5:30 pm at", confidence: 0.98),
                .init(text: "Kae's Thai Massage. Replies will not be received - automated message.", confidence: 0.98),
                .init(text: "Yesterday 2:45 PM", confidence: 0.98),
                .init(text: "Appointment Reminder: 60 min", confidence: 0.98),
                .init(text: "Thai Deep Tissue Massage on", confidence: 0.98),
                .init(text: "Friday, August 21 at 4:45 pm at", confidence: 0.98),
                .init(text: "Kae's Thai Massage. Replies will not be received - automated message.", confidence: 0.98)
            ]
        ))

        let result = adapter.intake(try fixtureInput(), context: context)
        let draft = try #require(result.draft)
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: context.timeZoneIdentifier))
        let components = calendar.dateComponents([.month, .day, .hour, .minute], from: try #require(draft.proposedTime?.date))

        #expect(components.month == 8)
        #expect(components.day == 21)
        #expect(components.hour == 16)
        #expect(components.minute == 45)
        #expect(draft.proposedDurationMinutes == 60)
        #expect(draft.location == "Kae's Thai Massage")
        #expect(ShareIntakePresentation.proposedTitle(for: draft) == "Thai Deep Tissue Massage")
        #expect(draft.uncertainties.contains(.multipleTimesDetected))
    }

    @Test func imageOCRMergesDeterministicallyWithoutDuplicatingExplicitText() throws {
        let adapter = ImageTextIntakeAdapter(recognizer: FakeRecognizer(
            observations: [.init(text: "Dentist\n2026-08-25", confidence: 0.98)]
        ))
        let result = adapter.intake(try fixtureInput(), context: context)
        let url = try #require(URL(string: "https://example.com/appointment"))

        #expect(
            ImageShareIntakeSelectionMerge.includingRecognizedText(
                result,
                in: [.plainText("Keep this note"), .url(url)]
            ) == [.plainText("Keep this note"), .url(url), .plainText("Dentist\n2026-08-25")]
        )
        #expect(
            ImageShareIntakeSelectionMerge.includingRecognizedText(
                result,
                in: [.plainText("Dentist\n2026-08-25"), .url(url)]
            ) == [.plainText("Dentist\n2026-08-25"), .url(url)]
        )
    }

    @Test func imagePresentationSaysThatOCRWasLocalAndTheImageWasNotRetained() throws {
        let adapter = ImageTextIntakeAdapter(recognizer: FakeRecognizer(
            observations: [.init(text: "Tomorrow after school", confidence: 0.42)]
        ))
        let result = adapter.intake(try fixtureInput(), context: context)
        let presentation = ImageShareIntakePresentation(result: result)

        #expect(presentation.sourceDescription == "Image text was recognized on this device. The original image was not retained.")
        #expect(presentation.uncertaintyDescription?.contains("Image text may contain recognition errors") == true)
        #expect(presentation.uncertaintyDescription?.contains("low recognition confidence") == true)
        #expect(presentation.metadata.adapterKind == "Vision text recognition")
        #expect(presentation.metadata.isOnDevice)
        #expect(!presentation.metadata.originalContentRetained)
        #expect(presentation.metadata.lowestRecognitionConfidence == 0.42)
    }

    @Test func unreadableImagePresentationDoesNotPretendThatTextWasExtracted() throws {
        let adapter = ImageTextIntakeAdapter(recognizer: FakeRecognizer(observations: []))
        let result = adapter.intake(.init(data: Data("not an image".utf8)), context: context)
        let presentation = ImageShareIntakePresentation(result: result)

        #expect(result.draft == nil)
        #expect(presentation.sourceDescription == "The selected image could not be read. It was not retained.")
        #expect(presentation.uncertaintyDescription == nil)
    }

    @Test func emptyRecognitionDoesNotCreateADraft() throws {
        let adapter = ImageTextIntakeAdapter(recognizer: FakeRecognizer(observations: []))

        let result = adapter.intake(try fixtureInput(), context: context)

        #expect(result.recognitionStatus == .emptyText)
        #expect(result.recognizedText == nil)
        #expect(result.draft == nil)
        #expect(result.uncertainties == [.noRecognizedText])
    }

    @Test func corruptOversizedAndDeclaredNonImageInputsAreRejectedHonestly() throws {
        let adapter = ImageTextIntakeAdapter(recognizer: FakeRecognizer(observations: []))

        let corrupt = adapter.intake(.init(data: Data("not an image".utf8)), context: context)
        #expect(corrupt.recognitionStatus == .corruptImage)
        #expect(!corrupt.provenance.normalizedOrientationAndScale)
        #expect(corrupt.draft == nil)

        let oversized = adapter.intake(.init(data: Data(repeating: 0, count: ImageTextIntakeLimits.maximumInputBytes + 1)), context: context)
        #expect(oversized.recognitionStatus == .oversizedImage)
        #expect(!oversized.provenance.normalizedOrientationAndScale)
        #expect(oversized.draft == nil)

        let unsupported = adapter.intake(
            .init(data: try fixturePNGData(), declaredTypeIdentifier: "public.plain-text"),
            context: context
        )
        #expect(unsupported.recognitionStatus == .unsupportedInput)
        #expect(unsupported.draft == nil)
    }

    @Test func recognizerFailureDoesNotLeakAParsedDraft() throws {
        let adapter = ImageTextIntakeAdapter(recognizer: ThrowingRecognizer())

        let result = adapter.intake(try fixtureInput(), context: context)

        #expect(result.recognitionStatus == .recognitionFailed)
        #expect(result.recognizedText == nil)
        #expect(result.draft == nil)
    }

    @Test func realVisionPixelsProduceAppointmentFields() throws {
        let result = ImageTextIntakeAdapter().intake(
            .init(data: try appointmentFixturePNGData(), declaredTypeIdentifier: "public.png"),
            context: context
        )

        #expect(result.recognitionStatus == .recognized || result.recognitionStatus == .recognizedWithLowConfidence)
        #expect(result.recognizedText?.contains("Appointment Reminder") == true)
        #expect(result.draft?.proposedTime?.precision == .exact)
        #expect(result.draft?.location == "North Clinic")
        #expect(result.draft?.proposedDurationMinutes == 60)
    }

    private func fixtureInput() throws -> ImageTextIntakeInput {
        .init(data: try fixturePNGData(), declaredTypeIdentifier: "public.png")
    }

    private func fixturePNGData() throws -> Data {
        let image = try fixtureCGImage()
        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(data, "public.png" as CFString, 1, nil) else {
            throw FixtureError.encodingFailed
        }
        CGImageDestinationAddImage(destination, image, nil)
        guard CGImageDestinationFinalize(destination) else { throw FixtureError.encodingFailed }
        return data as Data
    }

    private func appointmentFixturePNGData() throws -> Data {
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: 1400, height: 700))
        let image = renderer.image { context in
            UIColor.white.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 1400, height: 700))
            let text = "Appointment Reminder:\n60 min Massage on Friday, August 21 at 4:45 pm at\nNorth Clinic. Replies will not be received."
            text.draw(
                in: CGRect(x: 60, y: 60, width: 1280, height: 580),
                withAttributes: [
                    .font: UIFont.systemFont(ofSize: 54, weight: .regular),
                    .foregroundColor: UIColor.black
                ]
            )
        }
        guard let data = image.pngData() else { throw FixtureError.encodingFailed }
        return data
    }

    private func fixtureCGImage() throws -> CGImage {
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        guard let context = CGContext(
            data: nil,
            width: 48,
            height: 48,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            throw FixtureError.contextFailed
        }
        context.setFillColor(CGColor(gray: 1, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: 48, height: 48))
        guard let image = context.makeImage() else { throw FixtureError.contextFailed }
        return image
    }

    private enum FixtureError: Error {
        case contextFailed
        case encodingFailed
    }
}

private struct FakeRecognizer: ImageTextRecognizing {
    let observations: [ImageTextRecognition.Observation]

    func recognizeText(in image: CGImage) throws -> ImageTextRecognition {
        .init(observations: observations)
    }
}

private struct ThrowingRecognizer: ImageTextRecognizing {
    enum Failure: Error { case failed }

    func recognizeText(in image: CGImage) throws -> ImageTextRecognition {
        throw Failure.failed
    }
}
