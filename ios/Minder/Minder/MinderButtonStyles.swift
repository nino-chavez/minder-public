import SwiftUI

struct MinderPrimaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .foregroundStyle(.minderCanvas)
            .frame(maxWidth: .infinity, minHeight: MinderLayout.minimumControlHeight)
            .padding(.horizontal, MinderLayout.standardSpacing)
            .background(.minderViolet, in: RoundedRectangle(cornerRadius: MinderLayout.controlCornerRadius))
            .opacity(configuration.isPressed ? 0.82 : 1)
    }
}

struct MinderSecondaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .foregroundStyle(.minderViolet)
            .frame(maxWidth: .infinity, minHeight: MinderLayout.minimumControlHeight)
            .padding(.horizontal, MinderLayout.standardSpacing)
            .background(.minderSurface, in: RoundedRectangle(cornerRadius: MinderLayout.controlCornerRadius))
            .overlay {
                RoundedRectangle(cornerRadius: MinderLayout.controlCornerRadius)
                    .stroke(.minderViolet.opacity(configuration.isPressed ? 0.72 : 0.42), lineWidth: 1)
            }
    }
}

struct MinderCompactIconButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.title3)
            .foregroundStyle(.minderViolet)
            .frame(
                width: MinderLayout.minimumControlHeight,
                height: MinderLayout.minimumControlHeight
            )
            .background(.minderSurface, in: RoundedRectangle(cornerRadius: MinderLayout.controlCornerRadius))
            .overlay {
                RoundedRectangle(cornerRadius: MinderLayout.controlCornerRadius)
                    .stroke(.minderViolet.opacity(configuration.isPressed ? 0.72 : 0.42), lineWidth: 1)
            }
    }
}
