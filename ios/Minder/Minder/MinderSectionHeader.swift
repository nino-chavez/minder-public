import SwiftUI

struct MinderSectionHeader: View {
    let title: String
    let detail: String?

    init(_ title: String, detail: String? = nil) {
        self.title = title
        self.detail = detail
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.title3.bold())
                .foregroundStyle(.minderInk)
            if let detail {
                Text(detail)
                    .font(.subheadline)
                    .foregroundStyle(.minderSecondaryInk)
            }
        }
        .accessibilityElement(children: .combine)
    }
}
