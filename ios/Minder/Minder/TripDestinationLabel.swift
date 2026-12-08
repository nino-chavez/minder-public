import SwiftUI

struct TripDestinationLabel: View {
    let title: String
    let isSelected: Bool

    var body: some View {
        Label(title, systemImage: isSelected ? "checkmark.circle.fill" : "circle")
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}
