import SwiftUI
import UIKit

enum AppColors {
    static let primary = Color(hex: 0x4CAF50)
    static let darkGreen = Color(hex: 0x2E7D32)
    static let lightGreen = Color(hex: 0x81C784)
    static let accent = Color(hex: 0x66BB6A)

    static let income = Color(hex: 0x4CAF50)
    static let expense = Color(hex: 0xF44336)
    static let savings = Color(hex: 0x2196F3)
    static let budget = Color(hex: 0xFF9800)

    static let background = Color(light: 0xFFFFFF, dark: 0x1A1A1A)
    static let card = Color(light: 0xFFFFFF, dark: 0x2A2A2A)
    static let fieldFill = Color(light: 0xF5F5F5, dark: 0x2A2A2A)
    static let padPanel = Color(light: 0xF0F0F2, dark: 0x121212)
    static let padKey = Color(light: 0xFFFFFF, dark: 0x2C2C2E)
}

extension Color {
    init(hex: UInt32) {
        self.init(uiColor: UIColor(hex: hex))
    }

    init(light: UInt32, dark: UInt32) {
        self.init(
            uiColor: UIColor { traits in
                UIColor(hex: traits.userInterfaceStyle == .dark ? dark : light)
            })
    }
}

extension UIColor {
    fileprivate convenience init(hex: UInt32) {
        self.init(
            red: CGFloat((hex >> 16) & 0xFF) / 255,
            green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255,
            alpha: 1
        )
    }
}
