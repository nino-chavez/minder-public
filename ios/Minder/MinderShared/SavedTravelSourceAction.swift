import Foundation

/// A validated action that can reopen an explicit shared URL or a tested,
/// generic provider entry point. It never represents a guessed reservation URL.
struct SavedTravelSourceAction: Equatable, Sendable {
    let url: URL
    let label: String
    let persistenceLine: String
}
