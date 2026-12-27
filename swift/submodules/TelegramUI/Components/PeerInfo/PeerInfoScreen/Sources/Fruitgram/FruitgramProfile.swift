import Foundation
import UIKit
import Display
import AccountContext
import TelegramCore
import TelegramPresentationData
import SettingsUI
import ChatListUI
import UndoUI

/// The ID of a person, a group or a channel. A tap copies it.
func fruitgramIdItem(peerId: EnginePeer.Id, context: AccountContext, interaction: PeerInfoInteraction) -> PeerInfoScreenItem {
    let text = Fruitgram.formattedId(peerId)
    let copy: () -> Void = {
        UIPasteboard.general.string = text
        let presentationData = context.sharedContext.currentPresentationData.with { $0 }
        interaction.getController()?.present(UndoOverlayController(presentationData: presentationData, content: .copy(text: Fruitgram.text("ID скопирован", "ID copied")), elevatedLayout: false, action: { _ in
            return false
        }), in: .current)
    }
    return PeerInfoScreenLabeledValueItem(id: AnyHashable("fruitgramId"), label: "ID", text: text, textColor: .primary, action: { _, _ in
        copy()
    }, contextAction: { _, _, _ in
        copy()
    }, requestLayout: { animated in
        interaction.requestLayout(animated)
    })
}

/// Fruitgram on the main settings page, with the quick switches below it.
func fruitgramSettingsItems(interaction: PeerInfoInteraction) -> [PeerInfoScreenItem] {
    var items: [PeerInfoScreenItem] = [
        PeerInfoScreenDisclosureItem(id: 0, text: "Fruitgram", icon: FruitgramIcons.fruitgram, action: {
            interaction.openSettings(.fruitgram)
        })
    ]
    if Fruitgram.isOn(.quickGhost) {
        items.append(PeerInfoScreenSwitchItem(id: 1, text: Fruitgram.text("Режим призрака", "Ghost mode"), value: Fruitgram.isGhost, icon: FruitgramIcons.ghost, toggled: { value in
            Fruitgram.setGhost(value)
        }))
    }
    if Fruitgram.isOn(.quickStreamer) {
        items.append(PeerInfoScreenSwitchItem(id: 2, text: Fruitgram.text("Режим стримера", "Streamer mode"), value: Fruitgram.isOn(.streamerMode), icon: FruitgramIcons.streamer, toggled: { value in
            Fruitgram.set(.streamerMode, value)
        }))
    }
    return items
}

/// The user's picture behind their name and avatar. Slightly darkened: the text
/// above it is white.
final class FruitgramProfileCoverView: UIView {
    static var isAvailable: Bool {
        return FruitgramPicture.profile.isSet
    }

    private let imageView = UIImageView()
    private let shadeLayer = CAGradientLayer()

    init() {
        super.init(frame: CGRect())

        self.isUserInteractionEnabled = false
        self.clipsToBounds = true
        self.imageView.contentMode = .scaleAspectFill
        self.imageView.clipsToBounds = true
        self.addSubview(self.imageView)
        self.shadeLayer.colors = [UIColor(white: 0.0, alpha: 0.2).cgColor, UIColor(white: 0.0, alpha: 0.5).cgColor]
        self.layer.addSublayer(self.shadeLayer)
    }

    required init?(coder: NSCoder) {
        preconditionFailure()
    }

    func update(size: CGSize, transition: ContainedViewLayoutTransition) {
        let image = FruitgramPicture.profile.image
        self.isHidden = image == nil
        if self.imageView.image !== image {
            self.imageView.image = image
        }
        transition.updateFrame(view: self.imageView, frame: CGRect(origin: CGPoint(), size: size))
        transition.updateFrame(layer: self.shadeLayer, frame: CGRect(origin: CGPoint(), size: size))
    }
}
