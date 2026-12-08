import SwiftUI

struct ActivitySwipeActionChoice: Identifiable {
    let id: String
    let title: String
    let systemImage: String
    let tint: Color
    let accessibilityIdentifier: String
    let perform: () -> Void
}
