import Foundation
import UIKit
import Display
import AccountContext
import TelegramCore
import TelegramPresentationData

/// Folder tabs as chosen in the settings: without numbers, without "All chats".
func fruitgramFolders(_ items: [(ChatListFilter, Int, Bool)], location: ChatListControllerLocation) -> [(ChatListFilter, Int, Bool)] {
    guard case .chatList(.root) = location else {
        return items
    }
    var items = items
    if Fruitgram.isOn(.hideAllChats) && items.contains(where: { $0.0 != .allChats }) {
        items.removeAll(where: { $0.0 == .allChats })
    }
    if Fruitgram.isOn(.hideFolderCounters) {
        items = items.map { ($0.0, 0, false) }
    }
    return items
}

/// Settings that change how the chat list looks.
func fruitgramChangesChatList(_ key: String) -> Bool {
    switch key {
    case FruitgramFlag.hideStories.key, FruitgramFlag.hidePremiumStatuses.key, FruitgramFlag.hideFolderCounters.key, FruitgramFlag.hideAllChats.key, "avatarRounding", "chatListDimming", FruitgramPicture.chatList.changeKey:
        return true
    default:
        return false
    }
}

extension ChatListNode {
    /// The same look as a new object: all rows are drawn again.
    func redrawWithFruitgramSettings() {
        self.updateState { state in
            var state = state
            let data = state.presentationData
            state.presentationData = ChatListPresentationData(theme: data.theme, fontSize: data.fontSize, strings: data.strings, dateTimeFormat: data.dateTimeFormat, nameSortOrder: data.nameSortOrder, nameDisplayOrder: data.nameDisplayOrder, disableAnimations: data.disableAnimations)
            return state
        }
    }
}

/// The user's picture behind the chats, covered with the theme colour so that the
/// text stays readable.
final class FruitgramChatListBackgroundView: UIView {
    private let imageView = UIImageView()
    private let dimmingView = UIView()

    init() {
        super.init(frame: CGRect())

        self.isUserInteractionEnabled = false
        self.clipsToBounds = true
        self.imageView.contentMode = .scaleAspectFill
        self.imageView.clipsToBounds = true
        self.addSubview(self.imageView)
        self.addSubview(self.dimmingView)
    }

    required init?(coder: NSCoder) {
        preconditionFailure()
    }

    func update(size: CGSize, theme: PresentationTheme) {
        self.frame = CGRect(origin: CGPoint(), size: size)

        let image = FruitgramPicture.chatList.image
        self.isHidden = image == nil
        if self.imageView.image !== image {
            self.imageView.image = image
        }
        self.dimmingView.backgroundColor = theme.chatList.backgroundColor.withAlphaComponent(CGFloat(Fruitgram.chatListDimming) / 100.0)
        self.imageView.frame = CGRect(origin: CGPoint(), size: size)
        self.dimmingView.frame = CGRect(origin: CGPoint(), size: size)
    }
}
