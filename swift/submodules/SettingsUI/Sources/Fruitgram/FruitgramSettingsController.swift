import Foundation
import UIKit
import Display
import SwiftSignalKit
import TelegramCore
import TelegramPresentationData
import ItemListUI
import PresentationDataUtils
import AccountContext
import UndoUI
import AvatarNode
import LocalizedPeerData
import ChatListUI

/// Settings → Fruitgram. The root page has a logo and categories, every category
/// is a page of the same controller.
public enum FruitgramSettingsPage {
    case root
    case ghost
    case filters
    case shadowBan
    case general
    case appearance
    case chats
    case other

    var title: String {
        switch self {
        case .root:
            return "Fruitgram"
        case .ghost:
            return Fruitgram.text("Режим призрака", "Ghost mode")
        case .filters:
            return Fruitgram.text("Фильтры", "Filters")
        case .shadowBan:
            return Fruitgram.text("Теневой бан", "Shadow ban")
        case .general:
            return Fruitgram.text("Общее", "General")
        case .appearance:
            return Fruitgram.text("Вид", "Appearance")
        case .chats:
            return Fruitgram.text("Чаты", "Chats")
        case .other:
            return Fruitgram.text("Другое", "Other")
        }
    }
}

private final class FruitgramSettingsArguments {
    let context: AccountContext
    let setFlag: (FruitgramFlag, Bool) -> Void
    let setGhost: (Bool) -> Void
    let selectIcon: (PresentationAppIcon) -> Void
    let tap: (FruitgramSettingsAction) -> Void

    init(context: AccountContext, setFlag: @escaping (FruitgramFlag, Bool) -> Void, setGhost: @escaping (Bool) -> Void, selectIcon: @escaping (PresentationAppIcon) -> Void, tap: @escaping (FruitgramSettingsAction) -> Void) {
        self.context = context
        self.setFlag = setFlag
        self.setGhost = setGhost
        self.selectIcon = selectIcon
        self.tap = tap
    }
}

private enum FruitgramSettingsAction: Equatable {
    case page(FruitgramSettingsPage)
    case source
    case removeShadowBan(EnginePeer.Id)
    case clearDeleted
    case idFormat
    case avatarRounding
    case choosePicture(FruitgramPicture)
    case removePicture(FruitgramPicture)
    case dimming
    case chooseFruit
    case removeFruit
}

private enum FruitgramSettingsRow: Equatable {
    /// `isAttached`: right above the next block.
    case logo(image: UIImage?, title: String, text: String, isAttached: Bool)
    case header(String)
    case text(String)
    case toggle(FruitgramFlag, title: String, value: Bool)
    case ghost(title: String, value: Bool)
    case link(FruitgramSettingsAction, icon: UIImage?, title: String, label: String)
    case button(FruitgramSettingsAction, title: String, isDestructive: Bool)
    case icons(current: String?)
    case chatPreview(revision: Int)
}

private struct FruitgramSettingsEntry: ItemListNodeEntry {
    let id: String
    let index: Int
    let section: ItemListSectionId
    let row: FruitgramSettingsRow

    var stableId: String {
        return self.id
    }

    static func <(lhs: FruitgramSettingsEntry, rhs: FruitgramSettingsEntry) -> Bool {
        return lhs.index < rhs.index
    }

    func item(presentationData: ItemListPresentationData, arguments: Any) -> ListViewItem {
        let arguments = arguments as! FruitgramSettingsArguments
        switch self.row {
        case let .logo(image, title, text, isAttached):
            return FruitgramLogoItem(theme: presentationData.theme, image: image, title: title, text: text, isAttached: isAttached, sectionId: self.section)
        case let .header(text):
            return ItemListSectionHeaderItem(presentationData: presentationData, text: text.uppercased(), sectionId: self.section)
        case let .text(text):
            return ItemListTextItem(presentationData: presentationData, text: .plain(text), sectionId: self.section)
        case let .toggle(flag, title, value):
            return ItemListSwitchItem(presentationData: presentationData, systemStyle: .glass, title: title, value: value, maximumNumberOfLines: 3, sectionId: self.section, style: .blocks, updated: { value in
                arguments.setFlag(flag, value)
            })
        case let .ghost(title, value):
            return ItemListSwitchItem(presentationData: presentationData, systemStyle: .glass, title: title, value: value, maximumNumberOfLines: 3, sectionId: self.section, style: .blocks, updated: { value in
                arguments.setGhost(value)
            })
        case let .link(action, icon, title, label):
            var disclosureStyle: ItemListDisclosureStyle = .arrow
            if case .removeShadowBan = action {
                disclosureStyle = .none
            }
            return ItemListDisclosureItem(presentationData: presentationData, systemStyle: .glass, icon: icon, title: title, label: label, sectionId: self.section, style: .blocks, disclosureStyle: disclosureStyle, action: {
                arguments.tap(action)
            })
        case let .button(action, title, isDestructive):
            return ItemListActionItem(presentationData: presentationData, systemStyle: .glass, title: title, kind: isDestructive ? .destructive : .generic, alignment: .natural, sectionId: self.section, style: .blocks, action: {
                arguments.tap(action)
            })
        case let .icons(current):
            return ThemeSettingsAppIconItem(theme: presentationData.theme, strings: presentationData.strings, systemStyle: .glass, sectionId: self.section, icons: arguments.context.sharedContext.applicationBindings.getAvailableAlternateIcons(), isPremium: true, currentIconName: current, updated: { icon in
                arguments.selectIcon(icon)
            })
        case .chatPreview:
            let data = arguments.context.sharedContext.currentPresentationData.with { $0 }
            return ThemeSettingsChatPreviewItem(context: arguments.context, systemStyle: .glass, theme: data.theme, componentTheme: data.theme, strings: data.strings, sectionId: self.section, fontSize: data.chatFontSize, chatBubbleCorners: data.chatBubbleCorners, wallpaper: data.chatWallpaper, dateTimeFormat: data.dateTimeFormat, nameDisplayOrder: data.nameDisplayOrder, messageItems: [
                ChatPreviewMessageItem(outgoing: false, reply: (Fruitgram.text("Апельсин", "Orange"), Fruitgram.text("Привет! Как дела?", "Hi! How are you?")), text: Fruitgram.text("Это сообщение удалили, но оно осталось", "This message was deleted, but it stayed"), nameColor: .preset(.red), backgroundEmojiId: nil, isFruitgramDeleted: true),
                ChatPreviewMessageItem(outgoing: true, reply: nil, text: Fruitgram.text("А это сообщение изменили", "And this one was edited"), nameColor: .preset(.blue), backgroundEmojiId: nil, isFruitgramEdited: true)
            ])
        }
    }
}

/// Collects the rows of one page. A header or an empty call starts a new block.
private struct FruitgramSettingsPageBuilder {
    private(set) var entries: [FruitgramSettingsEntry] = []
    private var section: ItemListSectionId = 0

    mutating func add(_ id: String, _ row: FruitgramSettingsRow) {
        self.entries.append(FruitgramSettingsEntry(id: id, index: self.entries.count, section: self.section, row: row))
    }

    mutating func startBlock(_ header: String? = nil) {
        self.section += 1
        if let header {
            self.add("header\(self.section)", .header(header))
        }
    }

    mutating func toggle(_ flag: FruitgramFlag, _ title: String) {
        self.add(flag.key, .toggle(flag, title: title, value: Fruitgram.isOn(flag)))
    }

    mutating func text(_ text: String) {
        self.add("text\(self.section)", .text(text))
    }
}

/// What the pages show besides the switches themselves.
private struct FruitgramSettingsState {
    var revision: Int
    var accountPeer: EnginePeer?
    var avatar: UIImage?
    var deletedCount: Int
    var shadowBanned: [EnginePeer.Id: EnginePeer]
    var iconName: String?
}

private func fruitgramSettingsEntries(page: FruitgramSettingsPage, state: FruitgramSettingsState) -> [FruitgramSettingsEntry] {
    var rows = FruitgramSettingsPageBuilder()
    let t = Fruitgram.text

    switch page {
    case .root:
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? ""
        rows.add("logo", .logo(image: FruitgramIcons.logo, title: "Fruitgram \(version)", text: t(
            "Мессенджер, в котором всё настраивается под себя: режим призрака, сохранение удалённых сообщений, история правок и многое другое.",
            "A messenger you can make your own: ghost mode, kept deleted messages, edit history and more."), isAttached: false))

        rows.startBlock(t("Категории", "Categories"))
        rows.add("ghost", .link(.page(.ghost), icon: FruitgramIcons.ghost, title: FruitgramSettingsPage.ghost.title, label: Fruitgram.isGhost ? "👻" : ""))
        rows.add("filters", .link(.page(.filters), icon: FruitgramIcons.filters, title: FruitgramSettingsPage.filters.title, label: ""))
        rows.add("general", .link(.page(.general), icon: FruitgramIcons.general, title: FruitgramSettingsPage.general.title, label: ""))
        rows.add("appearance", .link(.page(.appearance), icon: FruitgramIcons.appearance, title: FruitgramSettingsPage.appearance.title, label: ""))
        rows.add("chats", .link(.page(.chats), icon: FruitgramIcons.chats, title: FruitgramSettingsPage.chats.title, label: ""))
        rows.add("other", .link(.page(.other), icon: FruitgramIcons.other, title: FruitgramSettingsPage.other.title, label: ""))

        rows.startBlock()
        rows.add("source", .link(.source, icon: nil, title: t("Исходный код", "Source code"), label: "GitHub"))
        rows.text(t(
            "Fruitgram — неофициальный клиент на основе открытого кода (GPL v2).",
            "Fruitgram is an unofficial client based on open source code (GPL v2)."))

    case .ghost:
        rows.startBlock()
        rows.add("ghostAll", .ghost(title: t("Включить всё", "Enable everything"), value: Fruitgram.isGhost))
        rows.startBlock()
        rows.toggle(.ghostRead, t("Не отправлять «прочитано»", "Don't send read receipts"))
        rows.toggle(.ghostTyping, t("Скрывать «печатает…»", "Hide \"typing…\""))
        rows.toggle(.ghostOnline, t("Не показывать «в сети»", "Don't go online"))
        rows.toggle(.ghostStories, t("Смотреть истории незаметно", "View stories anonymously"))
        rows.text(t(
            "Собеседники не увидят, что вы прочитали их сообщения, печатаете или находитесь в сети. Когда вы сами отправляете сообщение, сервер всё равно может на короткое время показать вас «в сети».",
            "Others won't see that you read their messages, are typing or are online. When you send a message yourself, the server may still show you as online for a moment."))

    case .filters:
        rows.startBlock(t("Фильтры сообщений", "Message filters"))
        rows.toggle(.filters, t("Включить фильтры", "Enable filters"))
        rows.toggle(.hideFromBlocked, t("Скрыть сообщения заблокированных", "Hide messages from blocked users"))
        rows.add("shadowBan", .link(.page(.shadowBan), icon: nil, title: FruitgramSettingsPage.shadowBan.title, label: "\(Fruitgram.shadowBanned.count)"))
        rows.text(t(
            "Теневой бан: зажмите сообщение человека в группе → «Теневой бан». Его сообщения пропадут только у вас, он об этом не узнает.",
            "Shadow ban: long-press someone's message in a group → \"Shadow ban\". Their messages disappear only for you, and they won't know."))

        rows.startBlock(t("Реклама", "Ads"))
        rows.toggle(.hideAds, t("Отключить рекламу", "Disable ads"))
        rows.text(t(
            "Рекламные сообщения в каналах не загружаются и не показываются.",
            "Sponsored messages in channels are neither loaded nor shown."))

    case .shadowBan:
        rows.startBlock()
        let peerIds = Fruitgram.shadowBanned
        if peerIds.isEmpty {
            rows.text(t(
                "Список пуст. Зажмите сообщение в группе → «Теневой бан».",
                "The list is empty. Long-press a message in a group → \"Shadow ban\"."))
        } else {
            let people = peerIds.map { peerId -> (id: EnginePeer.Id, title: String) in
                return (peerId, state.shadowBanned[peerId]?.compactDisplayTitle ?? "ID \(Fruitgram.formattedId(peerId))")
            }
            for person in people.sorted(by: { $0.title.lowercased() < $1.title.lowercased() }) {
                rows.add("peer\(person.id.toInt64())", .link(.removeShadowBan(person.id), icon: nil, title: person.title, label: "✖️"))
            }
            rows.text(t("Нажмите, чтобы снять бан.", "Tap to remove from the list."))
        }

    case .general:
        rows.startBlock(t("Удалённые сообщения", "Deleted messages"))
        rows.toggle(.keepDeleted, t("Сохранять удалённые", "Keep deleted messages"))
        if state.deletedCount > 0 {
            rows.add("clearDeleted", .button(.clearDeleted, title: t("Очистить сохранённые (\(state.deletedCount))", "Clear kept messages (\(state.deletedCount))"), isDestructive: true))
        }
        rows.text(t(
            "Если собеседник удалит сообщение, у вас оно останется с пометкой 🗑 возле времени. Работает для сообщений, которые уже есть на телефоне. В секретных чатах удаление работает как обычно.",
            "If someone deletes a message, you keep it with a 🗑 mark next to the time. Works for messages that are already on your phone. Secret chats delete as usual."))

        rows.startBlock(t("История правок", "Edit history"))
        rows.toggle(.keepEdits, t("Сохранять историю правок", "Save edit history"))
        rows.text(t(
            "Старые версии отредактированных сообщений хранятся на телефоне. Зажмите сообщение → «История правок».",
            "Old versions of edited messages are kept on your phone. Long-press a message → \"Edit history\"."))

        rows.startBlock(t("Общее", "General"))
        rows.toggle(.hideStories, t("Отключить истории", "Disable stories"))
        rows.toggle(.noLinkWarning, t("Не предупреждать при открытии ссылок", "Don't warn when opening links"))
        rows.toggle(.noSimilarChannels, t("Отключить похожие каналы", "Disable similar channels"))
        rows.toggle(.showSeconds, t("Показывать секунды сообщений", "Show message seconds"))
        rows.text(t(
            "Об опасных ссылках, которые меняют прокси или входят в ваш аккаунт, приложение всё равно спросит.",
            "The app still asks about dangerous links that change the proxy or sign in to your account."))

        rows.startBlock()
        rows.toggle(.zalgoFilter, t("Фильтр Zalgo", "Zalgo filter"))
        rows.text(t(
            "Убирает «проклятый» текст с кучей символов сверху и снизу букв.",
            "Removes \"cursed\" text with piles of marks above and below letters."))

        rows.startBlock(t("Подтверждение отправки", "Send confirmation"))
        rows.toggle(.confirmStickers, t("Стикеры", "Stickers"))
        rows.toggle(.confirmGifs, "GIF")
        rows.toggle(.confirmVoice, t("Голосовые сообщения", "Voice messages"))
        rows.toggle(.confirmRound, t("Кружки", "Video messages"))
        rows.text(t(
            "Перед отправкой появится вопрос «Отправить?», чтобы не отправить случайно.",
            "You'll be asked \"Send?\" first, so nothing goes out by accident."))

    case .appearance:
        if getenv("LC_HOME_PATH") == nil {
            rows.startBlock(t("Иконка приложения", "App icon"))
            rows.add("icons", .icons(current: state.iconName ?? "FruitgramIcon"))
        }

        rows.startBlock(t("Закругление аватарок", "Avatar rounding"))
        rows.add("avatarPreview", .logo(image: state.avatar, title: state.accountPeer?.compactDisplayTitle ?? "", text: "", isAttached: true))
        rows.startBlock()
        rows.add("avatarRounding", .link(.avatarRounding, icon: nil, title: t("Форма", "Shape"), label: fruitgramRoundingTitle(Fruitgram.avatarRounding)))
        rows.text(t(
            "Форма аватарок в списке чатов и в чатах. Уже открытые экраны обновятся после перезапуска приложения.",
            "Avatar shape in the chat list and in chats. Screens that are already open change after the app restarts."))

        rows.startBlock(t("Вид", "Look"))
        rows.toggle(.hidePremiumStatuses, t("Скрыть премиум-статусы", "Hide premium statuses"))
        rows.toggle(.noChatWallpapers, t("Скрыть фоны собеседников", "Hide backgrounds set by others"))
        rows.text(t(
            "Фоны и темы, которые собеседник поставил на чат, не будут показываться.",
            "Wallpapers and themes set for a chat by the other person won't be shown."))

        rows.startBlock(t("Папки", "Folders"))
        rows.toggle(.hideFolderCounters, t("Скрыть счётчик сообщений", "Hide message counter"))
        rows.toggle(.hideAllChats, t("Скрыть папку «Все чаты»", "Hide the \"All chats\" folder"))
        rows.text(t(
            "Папка «Все чаты» скрывается, только если у вас есть другие папки.",
            "\"All chats\" is hidden only if you have other folders."))

        rows.startBlock(t("Быстрые переключатели", "Quick switches"))
        rows.toggle(.quickGhost, t("Режим призрака", "Ghost mode"))
        rows.toggle(.quickStreamer, t("Режим стримера", "Streamer mode"))
        rows.text(t(
            "Появятся на главной странице настроек под пунктом Fruitgram.",
            "Shown on the main settings page below Fruitgram."))

        rows.startBlock(t("Фон списка чатов", "Chat list background"))
        rows.add("chatListPicture", .link(.choosePicture(.chatList), icon: nil, title: t("Выбрать картинку", "Choose a picture"), label: FruitgramPicture.chatList.isSet ? t("Есть", "Set") : t("Нет", "None")))
        if FruitgramPicture.chatList.isSet {
            rows.add("dimming", .link(.dimming, icon: nil, title: t("Затемнение", "Dimming"), label: "\(Fruitgram.chatListDimming)%"))
            rows.add("chatListRemove", .button(.removePicture(.chatList), title: t("Убрать фон", "Remove background"), isDestructive: true))
        }
        rows.text(t(
            "Картинка показывается за списком чатов. Затемнение делает текст читаемым.",
            "The picture is shown behind the chat list. Dimming keeps the text readable."))

        rows.startBlock(t("Фон профиля", "Profile background"))
        rows.add("profilePicture", .link(.choosePicture(.profile), icon: nil, title: t("Выбрать картинку", "Choose a picture"), label: FruitgramPicture.profile.isSet ? t("Есть", "Set") : t("Нет", "None")))
        if FruitgramPicture.profile.isSet {
            rows.add("profileRemove", .button(.removePicture(.profile), title: t("Убрать фон профиля", "Remove profile background"), isDestructive: true))
        }
        rows.text(t(
            "Картинка за вашим именем и аватаркой в вашем профиле. Её видите только вы, на сервер она не отправляется.",
            "A picture behind your name and avatar in your profile. Only you see it, it is not uploaded anywhere."))

        rows.startBlock(t("Украшение профиля", "Profile decoration"))
        let fruit = fruitgramCurrentFruit(state.accountPeer)
        rows.add("fruit", .link(.chooseFruit, icon: nil, title: t("Фруктовый значок", "Fruit badge"), label: fruit ?? t("Нет", "None")))
        if fruit != nil {
            rows.add("fruitRemove", .button(.removeFruit, title: t("Убрать значок", "Remove badge"), isDestructive: true))
        }
        rows.text(t(
            "Фрукт добавляется после вашего имени, его видят все ваши собеседники.",
            "The fruit is added after your name, everyone you chat with will see it."))

    case .chats:
        rows.startBlock(t("Предпросмотр", "Preview"))
        rows.add("preview", .chatPreview(revision: state.revision))

        rows.startBlock(t("Сообщения", "Messages"))
        rows.toggle(.iconsInsteadOfText, t("Заменить на иконки", "Replace with icons"))
        rows.toggle(.noBubbleTail, t("Убрать хвостик сообщений", "Remove message tail"))
        rows.toggle(.hideShareButton, t("Скрыть боковую кнопку «Поделиться»", "Hide the side \"Share\" button"))
        rows.toggle(.noColoredReplies, t("Отключить цветные ответы", "Disable colored replies"))
        rows.toggle(.fadeDeleted, t("Полупрозрачные удалённые сообщения", "Semi-transparent deleted messages"))
        rows.toggle(.messageDetails, t("«Детали» в меню сообщения", "\"Details\" in the message menu"))
        rows.text(t(
            "«Заменить на иконки» показывает ✏️ вместо «изменено» и 🗑 вместо «удалено» рядом со временем.",
            "\"Replace with icons\" shows ✏️ instead of \"edited\" and 🗑 instead of \"deleted\" next to the time."))

    case .other:
        rows.startBlock(t("Профиль", "Profile"))
        rows.toggle(.showProfileId, t("Показывать ID в профиле", "Show ID in profile"))
        rows.add("idFormat", .link(.idFormat, icon: nil, title: t("Формат ID", "ID format"), label: Fruitgram.isOn(.botApiIds) ? "Bot API" : t("Обычный", "Plain")))
        rows.text(t(
            "Нажмите на ID в профиле, чтобы скопировать его. Bot API: у каналов и супергрупп ID начинается с -100.",
            "Tap the ID in a profile to copy it. Bot API: channel and supergroup IDs start with -100."))

        rows.startBlock(t("Конфиденциальность", "Privacy"))
        rows.toggle(.streamerMode, t("Режим стримера", "Streamer mode"))
        rows.text(t(
            "На скриншотах, записи экрана и трансляции вместо Fruitgram будет пустой экран.",
            "Screenshots, screen recordings and streams show an empty screen instead of Fruitgram."))
    }

    return rows.entries
}

private func fruitgramRoundingTitle(_ value: Int) -> String {
    switch value {
    case ...0:
        return Fruitgram.text("Квадрат", "Square")
    case 100...:
        return Fruitgram.text("Круг", "Circle")
    default:
        return "\(value)%"
    }
}

public func fruitgramSettingsController(context: AccountContext, page: FruitgramSettingsPage = .root) -> ViewController {
    var pushImpl: ((ViewController) -> Void)?
    var presentImpl: ((ViewController) -> Void)?
    var noticeImpl: ((UndoOverlayContent) -> Void)?

    let actionsDisposable = DisposableSet()
    let iconName = ValuePromise<String?>(context.sharedContext.applicationBindings.getAlternateIconName(), ignoreRepeated: true)

    func success(_ text: String) {
        noticeImpl?(.succeed(text: text, timeout: nil, customUndoText: nil))
    }

    /// A list of choices at the bottom of the screen.
    func choose(_ title: String, _ options: [(title: String, action: () -> Void)]) {
        let presentationData = context.sharedContext.currentPresentationData.with { $0 }
        let sheet = ActionSheetController(presentationData: presentationData)
        var items: [ActionSheetItem] = [ActionSheetTextItem(title: title)]
        for option in options {
            items.append(ActionSheetButtonItem(title: option.title, color: .accent, action: { [weak sheet] in
                sheet?.dismissAnimated()
                option.action()
            }))
        }
        sheet.setItemGroups([
            ActionSheetItemGroup(items: items),
            ActionSheetItemGroup(items: [
                ActionSheetButtonItem(title: presentationData.strings.Common_Cancel, color: .accent, font: .bold, action: { [weak sheet] in
                    sheet?.dismissAnimated()
                })
            ])
        ])
        presentImpl?(sheet)
    }

    func applyFruit(_ fruit: String?) {
        actionsDisposable.add((context.engine.data.get(TelegramEngine.EngineData.Item.Peer.Peer(id: context.account.peerId))
        |> deliverOnMainQueue).start(next: { peer in
            guard case let .user(user) = peer, let name = fruitgramName(firstName: user.firstName ?? "", lastName: user.lastName ?? "", fruit: fruit) else {
                return
            }
            actionsDisposable.add((context.engine.accountData.updateAccountPeerName(firstName: name.first, lastName: name.last)
            |> deliverOnMainQueue).start(completed: {
                success(fruit.flatMap({ Fruitgram.text("Значок добавлен: ", "Badge added: ") + $0 }) ?? Fruitgram.text("Значок убран", "Badge removed"))
            }))
        }))
    }

    let arguments = FruitgramSettingsArguments(context: context, setFlag: { flag, value in
        Fruitgram.set(flag, value)
        if flag == .hideFromBlocked && value {
            Fruitgram.set(.filters, true)
        }
        if (flag == .hideFromBlocked || flag == .filters) && value {
            let _ = Fruitgram.refreshBlocked(account: context.account).start()
        }
    }, setGhost: { value in
        Fruitgram.setGhost(value)
    }, selectIcon: { icon in
        context.sharedContext.applicationBindings.requestSetAlternateIconName(icon.isDefault ? nil : icon.name, { isDone in
            Queue.mainQueue().async {
                if isDone {
                    iconName.set(icon.isDefault ? nil : icon.name)
                    success(Fruitgram.text("Иконка изменена", "Icon changed"))
                }
            }
        })
    }, tap: { action in
        switch action {
        case let .page(page):
            pushImpl?(fruitgramSettingsController(context: context, page: page))
        case .source:
            context.sharedContext.applicationBindings.openUrl("https://github.com/Nazar927/fruitgram-ios")
        case let .removeShadowBan(peerId):
            Fruitgram.setShadowBanned(peerId, false)
        case .clearDeleted:
            choose(Fruitgram.text("Сохранённые удалённые сообщения пропадут с этого телефона навсегда.", "Kept deleted messages will be removed from this phone for good."), [
                (Fruitgram.text("Очистить", "Clear"), {
                    actionsDisposable.add((Fruitgram.clearDeletedMessages(account: context.account)
                    |> deliverOnMainQueue).start(completed: {
                        success(Fruitgram.text("Готово", "Done"))
                    }))
                })
            ])
        case .idFormat:
            Fruitgram.set(.botApiIds, !Fruitgram.isOn(.botApiIds))
        case .avatarRounding:
            choose(Fruitgram.text("Закругление аватарок", "Avatar rounding"), [0, 25, 50, 75, 100].map({ value in
                return (fruitgramRoundingTitle(value), {
                    Fruitgram.avatarRounding = value
                })
            }))
        case .dimming:
            choose(Fruitgram.text("Затемнение фона", "Background dimming"), [0, 20, 35, 45, 60, 75].map({ value in
                return ("\(value)%", {
                    Fruitgram.chatListDimming = value
                })
            }))
        case let .choosePicture(picture):
            FruitgramImagePicker.present(context: context, completion: { image in
                if let image, picture.set(image) {
                    success(Fruitgram.text("Фон установлен. Его видите только вы.", "Background set. Only you see it."))
                } else {
                    noticeImpl?(.info(title: nil, text: Fruitgram.text("Не удалось открыть картинку", "Couldn't open the picture"), timeout: nil, customUndoText: nil))
                }
            })
        case let .removePicture(picture):
            picture.remove()
        case .chooseFruit:
            choose(Fruitgram.text("Выберите фрукт", "Choose a fruit"), fruitgramFruits.map({ fruit in
                return ("\(fruit.emoji)  \(Fruitgram.text(fruit.russian, fruit.english))", {
                    applyFruit(fruit.emoji)
                })
            }))
        case .removeFruit:
            applyFruit(nil)
        }
    })

    let counter = Atomic<Int>(value: 0)
    let revision: Signal<Int, NoError> = .single(0)
    |> then(Fruitgram.changed
    |> map { _ -> Int in
        return counter.modify { $0 + 1 }
    })

    let accountPeer: Signal<EnginePeer?, NoError> = context.engine.data.subscribe(TelegramEngine.EngineData.Item.Peer.Peer(id: context.account.peerId))

    let avatar: Signal<UIImage?, NoError>
    if case .appearance = page {
        avatar = combineLatest(queue: .mainQueue(), accountPeer, revision)
        |> mapToSignal { peer, _ -> Signal<UIImage?, NoError> in
            guard let peer else {
                return .single(nil)
            }
            return peerAvatarCompleteImage(account: context.account, peer: peer, size: CGSize(width: 72.0, height: 72.0), font: avatarPlaceholderFont(size: 30.0))
        }
    } else {
        avatar = .single(nil)
    }

    let deletedCount: Signal<Int, NoError>
    if case .general = page {
        deletedCount = Fruitgram.deletedMessageIds(account: context.account)
        |> map { $0.count }
    } else {
        deletedCount = .single(0)
    }

    let shadowBanned: Signal<[EnginePeer.Id: EnginePeer], NoError>
    if case .shadowBan = page {
        shadowBanned = revision
        |> mapToSignal { _ -> Signal<[EnginePeer.Id: EnginePeer], NoError> in
            return context.engine.data.get(EngineDataMap(Fruitgram.shadowBanned.map(TelegramEngine.EngineData.Item.Peer.Peer.init(id:))))
            |> map { peers -> [EnginePeer.Id: EnginePeer] in
                return peers.compactMapValues({ $0 })
            }
        }
    } else {
        shadowBanned = .single([:])
    }

    let state: Signal<FruitgramSettingsState, NoError> = combineLatest(queue: .mainQueue(), revision, accountPeer, avatar, deletedCount, shadowBanned, iconName.get())
    |> map { revision, accountPeer, avatar, deletedCount, shadowBanned, iconName -> FruitgramSettingsState in
        return FruitgramSettingsState(revision: revision, accountPeer: accountPeer, avatar: avatar, deletedCount: deletedCount, shadowBanned: shadowBanned, iconName: iconName)
    }

    let signal = combineLatest(queue: .mainQueue(), context.sharedContext.presentationData, state)
    |> map { presentationData, state -> (ItemListControllerState, (ItemListNodeState, Any)) in
        let controllerState = ItemListControllerState(presentationData: ItemListPresentationData(presentationData), title: .text(page.title), leftNavigationButton: nil, rightNavigationButton: nil, backNavigationButton: ItemListBackButton(title: presentationData.strings.Common_Back))
        let listState = ItemListNodeState(presentationData: ItemListPresentationData(presentationData), entries: fruitgramSettingsEntries(page: page, state: state), style: .blocks, animateChanges: true)
        return (controllerState, (listState, arguments))
    }
    |> afterDisposed {
        actionsDisposable.dispose()
    }

    let controller = ItemListController(context: context, state: signal)
    pushImpl = { [weak controller] c in
        (controller?.navigationController as? NavigationController)?.pushViewController(c)
    }
    presentImpl = { [weak controller] c in
        controller?.present(c, in: .window(.root))
    }
    noticeImpl = { [weak controller] content in
        let presentationData = context.sharedContext.currentPresentationData.with { $0 }
        controller?.present(UndoOverlayController(presentationData: presentationData, content: content, elevatedLayout: false, action: { _ in
            return false
        }), in: .current)
    }
    return controller
}
