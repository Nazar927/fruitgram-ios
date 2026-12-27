import Foundation
import UIKit
import Display
import AppBundle
import TelegramCore
import TelegramPresentationData

/// Pictures for Fruitgram pages and for its rows on the main settings page.
public struct FruitgramIcons {
    public static let logo = UIImage(bundleImageName: "FruitgramLogo")
    public static let fruitgram = renderAttachAppIcon(iconImage: FruitgramIcons.logo)
    public static let ghost = ghostIcon()
    public static let streamer = renderSettingsIcon(name: "Item List/Icons/Video", backgroundColors: [UIColor(rgb: 0xff453a)])

    static let filters = renderSettingsIcon(name: "Item List/Icons/AntiSpam", backgroundColors: [UIColor(rgb: 0xff9f0a)])
    static let general = renderSettingsIcon(name: "Item List/Icons/Settings", backgroundColors: [UIColor(rgb: 0x8e8e93)])
    static let appearance = renderSettingsIcon(name: "Item List/Icons/Appearance", backgroundColors: [UIColor(rgb: 0x32ade6)])
    static let chats = renderSettingsIcon(name: "Item List/Icons/Chat", backgroundColors: [UIColor(rgb: 0x34c759)])
    static let other = renderSettingsIcon(name: "Item List/Icons/Tips", backgroundColors: [UIColor(rgb: 0xffcc00)])
}

private func ghostIcon() -> UIImage? {
    return generateImage(CGSize(width: 30.0, height: 30.0), rotatedContext: { size, context in
        context.clear(CGRect(origin: CGPoint(), size: size))
        let color = UIColor(rgb: 0x5e5ce6)
        context.addPath(UIBezierPath(roundedRect: CGRect(origin: CGPoint(), size: size), cornerRadius: 8.0).cgPath)
        context.setFillColor(color.cgColor)
        context.fillPath()

        // A round head and a wavy hem.
        let body = UIBezierPath()
        body.move(to: CGPoint(x: 8.0, y: 22.0))
        body.addLine(to: CGPoint(x: 8.0, y: 13.5))
        body.addArc(withCenter: CGPoint(x: 15.0, y: 13.5), radius: 7.0, startAngle: .pi, endAngle: 0.0, clockwise: true)
        body.addLine(to: CGPoint(x: 22.0, y: 22.0))
        body.addQuadCurve(to: CGPoint(x: 17.33, y: 22.0), controlPoint: CGPoint(x: 19.67, y: 25.0))
        body.addQuadCurve(to: CGPoint(x: 12.67, y: 22.0), controlPoint: CGPoint(x: 15.0, y: 19.0))
        body.addQuadCurve(to: CGPoint(x: 8.0, y: 22.0), controlPoint: CGPoint(x: 10.33, y: 25.0))
        body.close()
        context.addPath(body.cgPath)
        context.setFillColor(UIColor.white.cgColor)
        context.fillPath()

        context.setFillColor(color.cgColor)
        for x in [12.3, 17.7] {
            context.fillEllipse(in: CGRect(x: x - 1.4, y: 12.0, width: 2.8, height: 3.6))
        }
    })
}

/// Names of the app icons, they are drawn by tools/make_icons.py.
func fruitgramAppIconTitle(_ name: String) -> String? {
    switch name {
    case "FruitgramIcon":
        return Fruitgram.text("Апельсин", "Orange")
    case "FruitLime":
        return Fruitgram.text("Лайм", "Lime")
    case "FruitCherry":
        return Fruitgram.text("Вишня", "Cherry")
    case "FruitBlueberry":
        return Fruitgram.text("Черника", "Blueberry")
    case "FruitLemon":
        return Fruitgram.text("Лимон", "Lemon")
    case "FruitNight":
        return Fruitgram.text("Ночь", "Night")
    default:
        return nil
    }
}
