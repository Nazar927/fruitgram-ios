import Foundation
import UIKit
import Display
import SwiftSignalKit
import TelegramCore
import TelegramPresentationData
import AccountContext
import AppBundle
import ContextUI
import LocalizedPeerData
import PresentationDataUtils
import ChatControllerInteraction
import SettingsUI
import UndoUI

/// Items of Fruitgram in the menu of a message.
func fruitgramMessageActions(context: AccountContext, message: EngineRawMessage, controllerInteraction: ChatControllerInteraction) -> [ContextMenuItem] {
    var actions: [ContextMenuItem] = []

    func add(_ text: String, icon: String, action: @escaping () -> Void) {
        actions.append(.action(ContextMenuActionItem(text: text, icon: { theme in
            return generateTintedImage(image: UIImage(bundleImageName: icon), color: theme.actionSheet.primaryTextColor)
        }, action: { controller, _ in
            controller?.dismiss(completion: action)
        })))
    }

    if !message.fruitgramEdits.isEmpty {
        add(Fruitgram.text("История правок", "Edit history"), icon: "Chat/Context Menu/Edit", action: {
            controllerInteraction.navigationController()?.pushViewController(fruitgramEditHistoryController(context: context, message: message))
        })
    }
    if Fruitgram.isOn(.messageDetails) {
        add(Fruitgram.text("Детали", "Details"), icon: "Chat/Context Menu/Info", action: {
            controllerInteraction.navigationController()?.pushViewController(fruitgramMessageDetailsController(context: context, message: message))
        })
    }
    if message.flags.contains(.Incoming), let author = message.author, author.id != context.account.peerId, message.id.peerId.namespace != Namespaces.Peer.CloudUser, message.id.peerId != author.id {
        add(Fruitgram.text("Теневой бан", "Shadow ban"), icon: "Chat/Context Menu/Restrict", action: {
            Fruitgram.setShadowBanned(author.id, true)
            let name = EnginePeer(author).compactDisplayTitle
            controllerInteraction.displayUndo(.info(title: nil, text: Fruitgram.text(
                "\(name): сообщения скрыты у вас. Вернуть можно в настройках Fruitgram → Фильтры.",
                "\(name): messages are hidden for you. Undo it in Fruitgram settings → Filters."), timeout: 5.0, customUndoText: nil))
        })
    }
    return actions
}

/// The same look as a new object after a switch that matters for messages: the
/// chat then draws them again.
func fruitgramRefreshed(_ signal: Signal<ChatPresentationData, NoError>) -> Signal<ChatPresentationData, NoError> {
    let changes = Signal<Void, NoError>.single(Void())
    |> then(Fruitgram.changed
    |> filter { key in
        return !key.hasPrefix("ghost")
    }
    |> map { _ -> Void in
        return Void()
    })
    return combineLatest(signal, changes)
    |> map { data, _ -> ChatPresentationData in
        return data.withTheme(data.theme)
    }
}

extension ChatControllerImpl {
    /// Asks before sending when it is chosen in the settings.
    func fruitgramConfirm(_ flag: FruitgramFlag, send: @escaping () -> Void) {
        guard Fruitgram.isOn(flag) else {
            send()
            return
        }
        let question: String
        switch flag {
        case .confirmStickers:
            question = Fruitgram.text("Отправить стикер?", "Send the sticker?")
        case .confirmGifs:
            question = Fruitgram.text("Отправить GIF?", "Send the GIF?")
        case .confirmVoice:
            question = Fruitgram.text("Отправить голосовое сообщение?", "Send the voice message?")
        default:
            question = Fruitgram.text("Отправить кружок?", "Send the video message?")
        }
        self.present(textAlertController(context: self.context, updatedPresentationData: self.updatedPresentationData, title: nil, text: question, actions: [
            TextAlertAction(type: .genericAction, title: self.presentationData.strings.Common_Cancel, action: {}),
            TextAlertAction(type: .defaultAction, title: Fruitgram.text("Отправить", "Send"), action: send)
        ]), in: .window(.root))
    }

    /// The question about paid messages, after the question of Fruitgram.
    func presentPaidMessageAlertIfNeeded(confirm flag: FruitgramFlag, completion: @escaping (Bool) -> Void) {
        self.fruitgramConfirm(flag, send: { [weak self] in
            self?.presentPaidMessageAlertIfNeeded(completion: completion)
        })
    }

    /// Which question belongs to the recording in the panel.
    var fruitgramRecordingFlag: FruitgramFlag {
        if self.videoRecorderValue != nil {
            return .confirmRound
        }
        return .confirmVoice
    }
}
