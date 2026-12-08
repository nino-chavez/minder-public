import Foundation

/// A local explanation for whether the system's on-device model can accept a request.
enum OnDeviceAssistantAvailability: Equatable {
    case available
    case unavailable(message: String)
}
