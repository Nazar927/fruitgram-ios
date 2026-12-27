import Foundation
import UIKit
import SwiftSignalKit
import TelegramCore
import TelegramPresentationData
import UIKitRuntimeUtils

/// Keeps the app out of screenshots, screen recordings and streams while the
/// streamer mode is on.
final class FruitgramStreamerMode {
    private static var disposable: Disposable?

    static func attach(to view: UIView) {
        if Fruitgram.isOn(.streamerMode) {
            setLayerDisableScreenshots(view.layer, true)
        }
        self.disposable?.dispose()
        self.disposable = (Fruitgram.changed
        |> filter { $0 == FruitgramFlag.streamerMode.key }
        |> deliverOnMainQueue).start(next: { [weak view] _ in
            guard let view else {
                return
            }
            setLayerDisableScreenshots(view.layer, Fruitgram.isOn(.streamerMode))
        })
    }
}

/// The icons are drawn by tools/make_icons.py and put into the app by
/// tools/package_ipa.py. Inside LiveContainer the icon belongs to LiveContainer.
func fruitgramAppIcons() -> [PresentationAppIcon] {
    if getenv("LC_HOME_PATH") != nil {
        return []
    }
    var icons = [PresentationAppIcon(name: "FruitgramIcon", imageName: "FruitgramIcon60x60", isDefault: true)]
    for name in ["FruitLime", "FruitCherry", "FruitBlueberry", "FruitLemon", "FruitNight"] {
        icons.append(PresentationAppIcon(name: name, imageName: name + "60x60"))
    }
    return icons
}
