import Foundation
import UIKit
import TelegramCore

/// The shape of avatars that are circles in the original app.
public extension Fruitgram {
    static func avatarCornerRadius(_ size: CGSize) -> CGFloat {
        return min(size.width, size.height) * 0.5 * CGFloat(max(0, min(100, self.avatarRounding))) / 100.0
    }

    static func avatarPath(_ rect: CGRect) -> CGPath {
        if self.avatarRounding >= 100 {
            return CGPath(ellipseIn: rect, transform: nil)
        }
        let radius = self.avatarCornerRadius(rect.size)
        return CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil)
    }

    /// Rings around avatars can only be a circle or a rounded square.
    static var avatarsLookSquare: Bool {
        return self.avatarRounding < 75
    }
}
