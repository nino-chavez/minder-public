import Foundation

/// An in-memory, single-request local input. Its selected text is never
/// persisted, logged, or sent to a service. `pilot` remains a synthetic-only
/// compatibility fixture for the existing spike.
struct OnDeviceAssistantLocalInput {
    let preview: AssistantLocalRequestPreview
    let selectedText: String

    static let pilot = OnDeviceAssistantLocalInput(
        preview: .init(
            requestID: UUID(uuidString: "8B9E6F5E-BB68-4B43-8BB4-18E44797F12A")!,
            target: .uncommittedDraft(UUID(uuidString: "A0BE06D0-1E1F-40D5-977C-BD220C7E882A")!),
            task: .organizeNotes,
            includedFieldNames: [.title, .location, .notes],
            contentFingerprint: .init(value: "synthetic-on-device-model-fixture-v1"),
            includedContentLength: 79
        ),
        selectedText: "School pickup moved to 4:30. Meet at the north entrance. Bring the blue folder."
    )
}
