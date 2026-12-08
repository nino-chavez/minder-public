#if canImport(FoundationModels)
import FoundationModels

@available(iOS 26.0, *)
@Generable
struct OnDeviceAssistantFoundationOutput {
    @Guide(description: "A short event title. Leave empty when no title is stated.")
    var title: String?

    @Guide(description: "One location. Leave empty when no location is stated.")
    var location: String?

    @Guide(description: "A concise list of concrete notes. Return an empty list when there are none.")
    var notes: [String]

    var values: OnDeviceAssistantGeneratedValues {
        .init(title: title, location: location, notes: notes)
    }
}
#endif
