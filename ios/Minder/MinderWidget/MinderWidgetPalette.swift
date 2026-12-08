import SwiftUI
import UIKit

enum MinderWidgetPalette {
    static let canvas = adaptive(light: (0.973, 0.961, 0.937), dark: (0.102, 0.094, 0.129))
    static let surface = adaptive(light: (1, 0.992, 0.973), dark: (0.145, 0.137, 0.180))
    static let ink = adaptive(light: (0.129, 0.118, 0.176), dark: (0.957, 0.937, 0.910))
    static let secondaryInk = adaptive(light: (0.349, 0.325, 0.420), dark: (0.761, 0.733, 0.816))
    static let violet = adaptive(light: (0.302, 0.275, 0.373), dark: (0.702, 0.675, 0.745))
    static let rose = adaptive(light: (0.678, 0.310, 0.471), dark: (0.945, 0.549, 0.686))
    static let gold = adaptive(light: (0.647, 0.435, 0.094), dark: (0.949, 0.706, 0.345))

    private static func adaptive(
        light: (CGFloat, CGFloat, CGFloat),
        dark: (CGFloat, CGFloat, CGFloat)
    ) -> Color {
        Color(uiColor: UIColor { traits in
            let components = traits.userInterfaceStyle == .dark ? dark : light
            return UIColor(red: components.0, green: components.1, blue: components.2, alpha: 1)
        })
    }
}
