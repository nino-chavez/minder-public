import Foundation

/// Transport-neutral output from the narrow on-device extraction task.
/// It is mapped and validated before a view receives proposal fields.
struct OnDeviceAssistantGeneratedValues: Equatable {
    let title: String?
    let location: String?
    let notes: [String]
}
