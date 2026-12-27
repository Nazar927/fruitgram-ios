import Foundation
import UIKit
import Display
import AsyncDisplayKit
import SwiftSignalKit
import Postbox
import TelegramCore
import TelegramPresentationData
import AccountContext
import ChatListUI
import ChatMessageItemView
import PeerInfoScreen
import SettingsUI

/// Only in test builds (see tests/demo.sh): a made-up account that lives in the
/// simulator alone. Nobody is registered anywhere, every connection goes to a
/// closed port. The app walks through its screens, the script takes pictures.
enum FruitgramDemo {
    /// The second start: are the switches still there, does the app open with them?
    private static let isAgain = CommandLine.arguments.contains("--fruitgram-demo-again")
    static let isOn = isAgain || CommandLine.arguments.contains("--fruitgram-demo")

    private static let me = userId(700001)
    private static let orange = userId(700002)
    private static let lime = userId(700003)
    private static let cherry = userId(700004)
    private static let group = PeerId(namespace: Namespaces.Peer.CloudGroup, id: PeerId.Id._internalFromInt64Value(800001))
    private static let channel = PeerId(namespace: Namespaces.Peer.CloudChannel, id: PeerId.Id._internalFromInt64Value(900001))

    private static func userId(_ id: Int64) -> PeerId {
        return PeerId(namespace: Namespaces.Peer.CloudUser, id: PeerId.Id._internalFromInt64Value(id))
    }

    private static func messageId(_ peerId: PeerId, _ id: Int32) -> MessageId {
        return MessageId(peerId: peerId, namespace: Namespaces.Message.Cloud, id: id)
    }

    // MARK: Notes for the script

    private static func write(_ name: String, _ text: String, append: Bool = false) {
        guard let folder = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first else {
            return
        }
        let url = folder.appendingPathComponent(name)
        var text = text
        if append, let old = try? String(contentsOf: url, encoding: .utf8) {
            text = old + text
        }
        try? text.write(to: url, atomically: true, encoding: .utf8)
    }

    private static func read(_ name: String) -> String {
        guard let folder = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first else {
            return ""
        }
        return (try? String(contentsOf: folder.appendingPathComponent(name), encoding: .utf8)) ?? ""
    }

    private static func check(_ name: String, _ value: Bool, _ details: String = "") {
        self.write("demo-checks.txt", "CHECK \(value ? "OK  " : "FAIL") \(name) \(details)\n", append: true)
    }

    // MARK: The account

    static func prepare(accountManager: AccountManager<TelegramAccountManagerTypes>) -> Signal<Void, NoError> {
        guard self.isOn else {
            return .single(Void())
        }
        if !self.isAgain {
            self.write("demo-checks.txt", "")
        }
        self.write("demo-now.txt", "start")
        self.write("demo-taken.txt", "")
        return accountManager.transaction { transaction -> Void in
            let nowhere = ProxyServerSettings(host: "127.0.0.1", port: 9, connection: .socks5(username: nil, password: nil))
            transaction.updateSharedData(SharedDataKeys.proxySettings, { _ in
                return PreferencesEntry(ProxySettings(enabled: true, servers: [nowhere], activeServer: nowhere, useForCalls: false))
            })
            if transaction.getRecords().isEmpty {
                let key = Data((0 ..< 256).map({ UInt8(truncatingIfNeeded: $0 * 7 + 3) }))
                let id = transaction.createRecord([
                    .environment(AccountEnvironmentAttribute(environment: .test)),
                    .sortOrder(AccountSortOrderAttribute(order: 0)),
                    .backupData(AccountBackupDataAttribute(data: AccountBackupData(masterDatacenterId: 2, peerId: self.me.toInt64(), masterDatacenterKey: key, masterDatacenterKeyId: 1234567, notificationEncryptionKeyId: nil, notificationEncryptionKey: nil, additionalDatacenterKeys: [:])))
                ])
                transaction.setCurrentId(id)
            }
        }
    }

    private static func user(_ id: PeerId, _ firstName: String, _ lastName: String?, username: String?, phone: String?, color: PeerNameColor) -> TelegramUser {
        return TelegramUser(id: id, accessHash: .personal(1), firstName: firstName, lastName: lastName, username: username, phone: phone, photo: [], botInfo: nil, restrictionInfo: nil, flags: [], emojiStatus: nil, usernames: [], storiesHidden: nil, nameColor: .preset(color), backgroundEmojiId: nil, profileColor: nil, profileBackgroundEmojiId: nil, subscriberCount: nil, verificationIconFileId: nil)
    }

    private static func message(_ peerId: PeerId, _ id: Int32, from author: PeerId, _ text: String, minutesAgo: Int32, reply: Int32? = nil, entities: [MessageTextEntity] = []) -> StoreMessage {
        var attributes: [MessageAttribute] = []
        if let reply {
            attributes.append(ReplyMessageAttribute(messageId: messageId(peerId, reply), threadMessageId: nil, quote: nil, isQuote: false, innerSubject: nil))
        }
        if !entities.isEmpty {
            attributes.append(TextEntitiesMessageAttribute(entities: entities))
        }
        let date = Int32(Date().timeIntervalSince1970) - minutesAgo * 60
        return StoreMessage(id: messageId(peerId, id), customStableId: nil, globallyUniqueId: nil, groupingKey: nil, threadId: nil, timestamp: date, flags: author == self.me ? [] : [.Incoming], tags: [], globalTags: [], localTags: [], forwardInfo: nil, authorId: author, text: text, attributes: attributes, media: [])
    }

    private static func fill(_ transaction: Transaction) {
        let date = Int32(Date().timeIntervalSince1970) - 86400 * 30
        let peers: [Peer] = [
            self.user(self.me, "Ананас", "Тестовый", username: "pineapple_test", phone: "79990000001", color: .blue),
            self.user(self.orange, "Апельсин", nil, username: "orange_test", phone: "79990000002", color: .orange),
            self.user(self.lime, "Лайм", "Зелёный", username: nil, phone: nil, color: .green),
            self.user(self.cherry, "Вишня", nil, username: "cherry_test", phone: nil, color: .red),
            TelegramGroup(id: self.group, title: "Фруктовый чат", photo: [], participantCount: 4, role: .member, membership: .Member, flags: [], defaultBannedRights: nil, migrationReference: nil, creationDate: date, version: 1),
            TelegramChannel(id: self.channel, accessHash: .personal(1), title: "Новости сада", username: "garden_news_test", photo: [], creationDate: date, version: 1, participationStatus: .member, info: .broadcast(TelegramChannelBroadcastInfo(flags: [])), flags: [], restrictionInfo: nil, adminRights: nil, bannedRights: nil, defaultBannedRights: nil, usernames: [], storiesHidden: nil, nameColor: .violet, backgroundEmojiId: nil, profileColor: nil, profileBackgroundEmojiId: nil, emojiStatus: nil, approximateBoostLevel: nil, subscriptionUntilDate: nil, verificationIconFileId: nil, sendPaidMessageStars: nil, linkedMonoforumId: nil)
        ]
        transaction.updatePeersInternal(peers, update: { _, updated in
            return updated
        })

        let chats: [(PeerId, [StoreMessage], Int32)] = [
            (self.orange, [
                self.message(self.orange, 1, from: self.orange, "Привет! Это сообщение сейчас удалят", minutesAgo: 60),
                self.message(self.orange, 2, from: self.me, "Привет, Апельсин!", minutesAgo: 58),
                self.message(self.orange, 3, from: self.orange, "Встречаемся в 5", minutesAgo: 50)
            ], 1),
            (self.lime, [
                self.message(self.lime, 11, from: self.lime, "Кислые новости", minutesAgo: 200)
            ], 3),
            (self.cherry, [
                self.message(self.cherry, 21, from: self.me, "Как дела?", minutesAgo: 400)
            ], 0),
            (self.group, [
                self.message(self.group, 101, from: self.orange, "Всем привет в этом чате", minutesAgo: 30),
                self.message(self.group, 102, from: self.lime, "Это сообщение удалили, но оно осталось", minutesAgo: 28),
                self.message(self.group, 103, from: self.me, "Отвечаю Апельсину", minutesAgo: 25, reply: 101),
                self.message(self.group, 104, from: self.cherry, "Отвечаю Лайму", minutesAgo: 20, reply: 102),
                self.message(self.group, 105, from: self.orange, "Текст до правки", minutesAgo: 15),
                self.message(self.group, 106, from: self.lime, "З\u{0335}\u{0321}\u{0322}\u{0323}а\u{0335}\u{0321}\u{0322}\u{0323}л\u{0335}\u{0321}\u{0322}\u{0323}г\u{0335}\u{0321}\u{0322}\u{0323}о и обычный текст", minutesAgo: 12),
                self.message(self.group, 107, from: self.me, "Последнее моё сообщение", minutesAgo: 5)
            ], 5),
            (self.channel, [
                self.message(self.channel, 1001, from: self.channel, "Первая новость канала. Сбоку должна быть кнопка «Поделиться».", minutesAgo: 90),
                self.message(self.channel, 1002, from: self.channel, "Вторая новость канала", minutesAgo: 80)
            ], 2)
        ]
        for (peerId, messages, unread) in chats {
            transaction.updatePeerChatListInclusion(peerId, inclusion: .ifHasMessagesOrOneOf(groupId: .root, pinningIndex: nil, minTimestamp: nil))
            transaction.removeHole(peerId: peerId, threadId: nil, namespace: Namespaces.Message.Cloud, space: .everywhere, range: 1 ... (Int32.max - 1))
            let _ = transaction.addMessages(messages, location: .Random)
            let last = messages.map({ $0.index?.id.id ?? 0 }).max() ?? 0
            transaction.resetIncomingReadStates([peerId: [Namespaces.Message.Cloud: .idBased(maxIncomingReadId: unread == 0 ? last : last - 1, maxOutgoingReadId: last, maxKnownId: last, count: unread, markedUnread: false)]])
        }
        // What the server usually adds: details about everybody, the list of chats and the archive.
        transaction.updatePeerCachedData(peerIds: Set([self.me, self.orange, self.lime, self.cherry]), update: { _, _ in
            return CachedUserData()
        })
        transaction.updatePeerCachedData(peerIds: Set([self.group]), update: { _, _ in
            return CachedGroupData()
        })
        transaction.updatePeerCachedData(peerIds: Set([self.channel]), update: { _, _ in
            return CachedChannelData()
        })
        let holes = telegramPostboxSeedConfiguration.initializeChatListWithHole
        if let hole = holes.topLevel {
            transaction.replaceChatListHole(groupId: .root, index: hole.index, hole: nil)
        }
        if let hole = holes.groups {
            transaction.replaceChatListHole(groupId: Namespaces.PeerGroup.archive, index: hole.index, hole: nil)
        }
        transaction.setPinnedItemIds(groupId: .root, itemIds: [.peer(self.group)])
    }

    // MARK: The walk

    private struct Step {
        let name: String
        let seconds: Double
        let action: () -> Void
    }

    static func start(context: AccountContextImpl, accountManager: AccountManager<TelegramAccountManagerTypes>, rootController: TelegramRootController) {
        guard self.isOn else {
            return
        }
        if self.isAgain {
            DispatchQueue.main.asyncAfter(deadline: .now() + 4.0) {
                self.check("switches survive a restart", Fruitgram.isOn(.hideAllChats) && Fruitgram.avatarRounding == 25 && FruitgramPicture.chatList.isSet)
                self.play([
                    Step(name: "91-second-start", seconds: 0.5, action: {}),
                    Step(name: "92-second-chat", seconds: 2.5, action: {
                        self.openChat(self.group, context: context, rootController: rootController, completed: { _ in })
                    }),
                    Step(name: "93-second-settings", seconds: 2.0, action: {
                        rootController.popToRoot(animated: false)
                        rootController.openSettings(edit: false)
                    }),
                    Step(name: "94-second-page", seconds: 1.6, action: {
                        rootController.pushViewController(fruitgramSettingsController(context: context, page: .root), animated: false)
                    }),
                    Step(name: "95-second-page-chats", seconds: 1.6, action: {
                        rootController.popToRoot(animated: false)
                        rootController.pushViewController(fruitgramSettingsController(context: context, page: .chats), animated: false)
                    }),
                    Step(name: "96-second-page-appearance", seconds: 1.6, action: {
                        rootController.popToRoot(animated: false)
                        rootController.pushViewController(fruitgramSettingsController(context: context, page: .appearance), animated: false)
                    })
                ])
            }
            return
        }
        let _ = (context.account.postbox.transaction { transaction -> Void in
            self.fill(transaction)
        }
        |> deliverOnMainQueue).start(completed: {
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) {
                self.checkCore(context: context, accountManager: accountManager, completed: {
                    self.play(self.steps(context: context, rootController: rootController))
                })
            }
        })
    }

    private static func play(_ steps: [Step]) {
        guard let step = steps.first else {
            self.write("demo-now.txt", "end")
            return
        }
        // English is the language of the simulator, but the long texts are Russian.
        Fruitgram.setLanguage("ru")
        step.action()
        DispatchQueue.main.asyncAfter(deadline: .now() + step.seconds) {
            self.write("demo-now.txt", step.name)
            self.wait(for: step.name, {
                self.play(Array(steps.dropFirst()))
            })
        }
    }

    private static func wait(for name: String, _ next: @escaping () -> Void) {
        if self.read("demo-taken.txt").contains(name) {
            next()
            return
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
            self.wait(for: name, next)
        }
    }

    // MARK: Deleted messages, edits, ghost mode

    private static func message(_ id: MessageId, context: AccountContext) -> Signal<Message?, NoError> {
        return context.account.postbox.transaction { transaction -> Message? in
            return transaction.getMessage(id)
        }
    }

    private static func checkCore(context: AccountContextImpl, accountManager: AccountManager<TelegramAccountManagerTypes>, completed: @escaping () -> Void) {
        let now = Int32(Date().timeIntervalSince1970)
        let account = context.account
        func news(deleted: [MessageId] = [], byNumber: [Int32] = [], edited: [(id: MessageId, text: String, date: Int32)] = []) -> Signal<Void, NoError> {
            return FruitgramDemoServer.sendNews(account: account, accountManager: accountManager, deleted: deleted, deletedByNumber: byNumber, edited: edited)
        }

        let deletedInChat = self.messageId(self.orange, 1)
        let deletedInGroup = self.messageId(self.group, 102)
        let deletedInChannel = self.messageId(self.channel, 1002)
        let reallyDeleted = self.messageId(self.lime, 11)
        let edited = self.messageId(self.group, 105)

        let signal = news(byNumber: [deletedInChat.id, deletedInGroup.id])
        |> mapToSignal { _ in news(deleted: [deletedInChannel]) }
        |> mapToSignal { _ in news(edited: [(edited, "Текст после первой правки", now - 600)]) }
        |> mapToSignal { _ in news(edited: [(edited, "Текст после второй правки", now - 300)]) }
        |> mapToSignal { _ -> Signal<Void, NoError> in
            Fruitgram.set(.keepDeleted, false)
            return news(byNumber: [reallyDeleted.id])
        }
        |> mapToSignal { _ -> Signal<[Message?], NoError> in
            Fruitgram.set(.keepDeleted, true)
            return combineLatest([deletedInChat, deletedInGroup, deletedInChannel, reallyDeleted, edited].map({ self.message($0, context: context) }))
        }
        |> mapToSignal { messages -> Signal<[(String, String)], NoError> in
            self.check("deleted in a private chat stays", messages[0]?.isFruitgramDeleted == true)
            self.check("deleted in a group stays", messages[1]?.isFruitgramDeleted == true)
            self.check("deleted in a channel stays", messages[2]?.isFruitgramDeleted == true)
            self.check("with the switch off it is deleted", messages[3] == nil)
            self.check("the text is new", messages[4]?.text == "Текст после второй правки", messages[4]?.text ?? "no message")
            let versions = messages[4]?.fruitgramEdits.map(\.text) ?? []
            self.check("both old texts are kept", versions == ["Текст до правки", "Текст после первой правки"], "\(versions)")
            if let message = messages[1] {
                self.check("no filter: visible", !FruitgramDemoServer.hides(message, accountPeerId: self.me))
                Fruitgram.setShadowBanned(self.lime, true)
                self.check("shadow ban: hidden", FruitgramDemoServer.hides(message, accountPeerId: self.me))
                Fruitgram.setShadowBanned(self.lime, false)
                Fruitgram.set(.hideFromBlocked, true)
                FruitgramDemoServer.setBlocked(self.lime, true, accountPeerId: self.me)
                self.check("blocked: hidden in a group", FruitgramDemoServer.hides(message, accountPeerId: self.me))
                FruitgramDemoServer.setBlocked(self.lime, false, accountPeerId: self.me)
                Fruitgram.set(.hideFromBlocked, false)
                Fruitgram.set(.filters, false)
            }
            return FruitgramDemoServer.requests(account: account)
        }
        |> mapToSignal { usual -> Signal<[(String, String)], NoError> in
            self.check("ghost off: requests are sent", usual.allSatisfy({ $0.1 == "sent" }), "\(usual)")
            Fruitgram.setGhost(true)
            return FruitgramDemoServer.requests(account: account)
        }
        |> deliverOnMainQueue

        let _ = signal.start(next: { ghost in
            self.check("ghost on: read, contents, stories are dropped", ghost.map(\.1) == ["dropped", "dropped", "dropped", "sent"], "\(ghost)")
            Fruitgram.setGhost(false)

            let clean = Fruitgram.withoutZalgo(text: "З\u{0335}\u{0321}\u{0322}а é ё 👨‍👩‍👧", entities: [MessageTextEntity(range: 4 ..< 5, type: .Bold)])
            self.check("zalgo is removed, accents stay", clean.text == "За é ё 👨‍👩‍👧", clean.text)
            self.check("bold text moves with the letters", clean.entities.first?.range == 1 ..< 2, "\(String(describing: clean.entities.first?.range))")
            self.check("the name of the app", Fruitgram.renamed("Telegram Premium и Telegram.") == "Fruitgram Premium и Fruitgram.")
            self.check("texts are renamed", !defaultPresentationStrings.Settings_Support.contains("Telegram") && !defaultPresentationStrings.Tour_Title1.contains("Telegram"), defaultPresentationStrings.Tour_Title1)
            self.check("the channel with tips keeps its name", defaultPresentationStrings.Settings_TipsUsername == "TelegramTips", defaultPresentationStrings.Settings_TipsUsername)
            self.check("IDs as in Bot API", Fruitgram.formattedId(self.channel) == "-100900001" && Fruitgram.formattedId(self.group) == "-800001" && Fruitgram.formattedId(self.orange) == "700002", Fruitgram.formattedId(self.channel))
            completed()
        })
    }

    // MARK: Screens

    private static func picture(_ colors: [UIColor]) -> UIImage {
        return UIGraphicsImageRenderer(size: CGSize(width: 800.0, height: 1600.0)).image { context in
            let space = CGColorSpaceCreateDeviceRGB()
            if let gradient = CGGradient(colorsSpace: space, colors: colors.map(\.cgColor) as CFArray, locations: nil) {
                context.cgContext.drawLinearGradient(gradient, start: CGPoint(), end: CGPoint(x: 800.0, y: 1600.0), options: [])
            }
            for index in 0 ..< 12 {
                let point = CGPoint(x: CGFloat(index % 3) * 280.0 + 20.0, y: CGFloat(index / 3) * 400.0 + 60.0)
                ("🍊" as NSString).draw(at: point, withAttributes: [.font: UIFont.systemFont(ofSize: 150.0)])
            }
        }
    }

    private static func lists(in node: ASDisplayNode) -> [ListView] {
        var result: [ListView] = []
        if let list = node as? ListView {
            result.append(list)
        }
        for subnode in node.subnodes ?? [] {
            result.append(contentsOf: self.lists(in: subnode))
        }
        return result
    }

    private static func openChat(_ peerId: PeerId, context: AccountContextImpl, rootController: TelegramRootController, completed: @escaping (ViewController) -> Void) {
        let _ = (context.engine.data.get(TelegramEngine.EngineData.Item.Peer.Peer(id: peerId))
        |> deliverOnMainQueue).start(next: { peer in
            guard let peer else {
                self.check("open a chat", false, "no peer")
                return
            }
            context.sharedContext.navigateToChatController(NavigateToChatControllerParams(navigationController: rootController, context: context, chatLocation: .peer(peer), keepStack: .never, animated: false, completion: { controller in
                self.noteWhatIsReady(controller)
                completed(controller)
            }))
        })
    }

    /// A chat is shown only when all of this is ready.
    private static func noteWhatIsReady(_ controller: ViewController) {
        guard let chat = controller as? ChatControllerImpl else {
            return
        }
        let opened = CFAbsoluteTimeGetCurrent()
        let name = "\(chat.chatLocation.peerId?.id._internalGetInt64Value() ?? 0)"
        let parts: [(String, Signal<Bool, NoError>)] = [
            ("messages", chat.contentDataReady.get()),
            ("wallpaper", chat.wallpaperReady.get()),
            ("theme", chat.presentationReady.get()),
            ("everything", chat.ready.get())
        ]
        for (part, signal) in parts {
            let _ = (signal
            |> filter { $0 }
            |> take(1)
            |> deliverOnMainQueue).start(next: { _ in
                self.write("demo-checks.txt", String(format: "READY %@ %@ %.2f s\n", name, part, CFAbsoluteTimeGetCurrent() - opened), append: true)
            })
        }
    }

    /// The menu of a message and questions stay above everything until they are closed.
    private static func closeOverlays(context: AccountContextImpl, chat: ViewController?) {
        (chat as? ChatControllerImpl)?.currentContextController?.dismiss(completion: nil)
        context.sharedContext.mainWindow?.forEachViewController({ controller in
            if String(describing: type(of: controller)).contains("Alert") {
                (controller as? ViewController)?.dismiss(completion: nil)
            }
            return true
        })
    }

    private static func resetSwitches() {
        for flag in [FruitgramFlag.noBubbleTail, .hideShareButton, .noColoredReplies, .fadeDeleted, .showSeconds, .zalgoFilter, .hideAllChats, .hideFolderCounters, .streamerMode, .filters] {
            Fruitgram.set(flag, false)
        }
        Fruitgram.set(.iconsInsteadOfText, true)
        Fruitgram.setShadowBanned(self.lime, false)
        Fruitgram.set(.filters, false)
    }

    private static func steps(context: AccountContextImpl, rootController: TelegramRootController) -> [Step] {
        var steps: [Step] = []
        func add(_ name: String, _ seconds: Double = 1.6, _ action: @escaping () -> Void) {
            steps.append(Step(name: String(format: "%02d-", steps.count + 1) + name, seconds: seconds, action: action))
        }
        weak var opened: ViewController?
        func push(_ controller: ViewController) {
            opened = controller
            rootController.pushViewController(controller, animated: false)
        }
        func scroll(_ offset: CGFloat) {
            guard let opened else {
                return
            }
            for list in self.lists(in: opened.displayNode) {
                let _ = list.scrollToOffsetFromTop(offset, animated: false)
            }
        }
        func openChat(_ peerId: PeerId) {
            self.openChat(peerId, context: context, rootController: rootController, completed: { controller in
                opened = controller
            })
        }
        func page(_ name: String, _ page: FruitgramSettingsPage, scrolls: Int = 0) {
            add("page-" + name) {
                rootController.popToRoot(animated: false)
                push(fruitgramSettingsController(context: context, page: page))
            }
            for index in 0 ..< scrolls {
                add("page-\(name)-\(index + 2)", 0.8) {
                    scroll(CGFloat(index + 1) * 620.0)
                }
            }
        }

        // The chat list.
        add("chats") {}
        add("folders", 2.0) {
            let _ = context.engine.peers.updateChatListFiltersInteractively({ _ in
                func data(_ categories: ChatListFilterPeerCategories) -> ChatListFilterData {
                    return ChatListFilterData(isShared: false, hasSharedLinks: false, categories: categories, excludeMuted: false, excludeRead: false, excludeArchived: false, includePeers: ChatListFilterIncludePeers(), excludePeers: [], color: nil)
                }
                return [
                    .allChats,
                    .filter(id: 2, title: ChatFolderTitle(text: "Люди", entities: [], enableAnimations: true), emoticon: nil, data: data([.contacts, .nonContacts])),
                    .filter(id: 3, title: ChatFolderTitle(text: "Каналы", entities: [], enableAnimations: true), emoticon: nil, data: data([.channels]))
                ]
            }).start()
        }
        add("folders-without-counters") {
            Fruitgram.set(.hideFolderCounters, true)
        }
        add("folders-without-all", 2.5) {
            Fruitgram.set(.hideFolderCounters, false)
            Fruitgram.set(.hideAllChats, true)
        }
        add("folders-back", 2.5) {
            Fruitgram.set(.hideAllChats, false)
        }
        add("avatars-square") {
            Fruitgram.avatarRounding = 25
        }
        add("chat-list-picture") {
            Fruitgram.avatarRounding = 100
            self.check("the picture is saved", FruitgramPicture.chatList.set(self.picture([.systemPurple, .systemOrange])))
        }
        add("chat-list-picture-dimmed") {
            Fruitgram.chatListDimming = 75
        }

        // A chat.
        add("chat", 2.5) {
            FruitgramPicture.chatList.remove()
            Fruitgram.chatListDimming = 45
            openChat(self.group)
        }
        add("chat-all-switches", 2.0) {
            for flag in [FruitgramFlag.noBubbleTail, .hideShareButton, .noColoredReplies, .fadeDeleted, .showSeconds, .zalgoFilter] {
                Fruitgram.set(flag, true)
            }
            Fruitgram.set(.iconsInsteadOfText, false)
        }
        add("chat-shadow-ban", 2.0) {
            self.resetSwitches()
            Fruitgram.setShadowBanned(self.lime, true)
        }
        add("chat-menu", 2.5) {
            self.resetSwitches()
            guard let chat = opened as? ChatControllerImpl else {
                self.check("the chat is open", false)
                return
            }
            var visible = 0
            chat.chatDisplayNode.historyNode.forEachVisibleMessageItemNode { node in
                visible += 1
                if let message = node.item?.message, message.id == self.messageId(self.group, 105) {
                    chat.openMessageContextMenu(message: EngineMessage(message), selectAll: false, node: node, frame: node.bounds, anyRecognizer: nil, location: nil)
                }
            }
            self.check("messages are on the screen", visible >= 5, "\(visible)")
        }
        add("question-before-sending", 3.2) {
            self.closeOverlays(context: context, chat: opened)
            rootController.popToRoot(animated: false)
            openChat(self.orange)
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.2) {
                Fruitgram.set(.confirmStickers, true)
                (opened as? ChatControllerImpl)?.fruitgramConfirm(.confirmStickers, send: {})
                Fruitgram.set(.confirmStickers, false)
            }
        }
        add("edit-history", 1.6) {
            self.closeOverlays(context: context, chat: opened)
            rootController.popToRoot(animated: false)
            let _ = (self.message(self.messageId(self.group, 105), context: context)
            |> deliverOnMainQueue).start(next: { message in
                if let message {
                    push(fruitgramEditHistoryController(context: context, message: message))
                }
            })
        }
        add("message-details", 1.6) {
            rootController.popToRoot(animated: false)
            let _ = (self.message(self.messageId(self.group, 102), context: context)
            |> deliverOnMainQueue).start(next: { message in
                if let message {
                    push(fruitgramMessageDetailsController(context: context, message: message))
                }
            })
        }
        add("channel", 2.5) {
            rootController.popToRoot(animated: false)
            openChat(self.channel)
        }

        // Profiles.
        for (name, peerId) in [("person", self.orange), ("group", self.group), ("channel", self.channel)] {
            add("profile-" + name, 2.5) {
                rootController.popToRoot(animated: false)
                let _ = (context.engine.data.get(TelegramEngine.EngineData.Item.Peer.Peer(id: peerId))
                |> deliverOnMainQueue).start(next: { peer in
                    if let peer, let controller = context.sharedContext.makePeerInfoController(context: context, updatedPresentationData: nil, peer: peer, mode: .generic, avatarInitiallyExpanded: false, fromChat: false, requestsContext: nil) {
                        push(controller)
                    }
                })
            }
        }

        // Settings.
        add("settings", 2.5) {
            rootController.popToRoot(animated: false)
            rootController.openSettings(edit: false)
        }
        add("settings-picture-and-ghost", 2.0) {
            let _ = FruitgramPicture.profile.set(self.picture([.systemTeal, .systemIndigo]))
            Fruitgram.setGhost(true)
        }
        page("root", .root)
        page("ghost", .ghost)
        page("filters", .filters)
        add("page-shadow-ban") {
            Fruitgram.setGhost(false)
            Fruitgram.setShadowBanned(self.lime, true)
            rootController.popToRoot(animated: false)
            push(fruitgramSettingsController(context: context, page: .shadowBan))
        }
        page("general", .general, scrolls: 1)
        page("appearance", .appearance, scrolls: 2)
        page("chats", .chats)
        add("page-chats-changed", 1.6) {
            Fruitgram.set(.noBubbleTail, true)
            Fruitgram.set(.fadeDeleted, true)
            Fruitgram.set(.iconsInsteadOfText, false)
            scroll(0.0)
        }
        page("other", .other)
        add("clear-deleted", 1.6) {
            self.resetSwitches()
            FruitgramPicture.profile.remove()
            func count(_ completed: @escaping (Int) -> Void) {
                let _ = (Fruitgram.deletedMessageIds(account: context.account)
                |> take(1)
                |> deliverOnMainQueue).start(next: { ids in
                    completed(ids.count)
                })
            }
            count { before in
                let _ = (Fruitgram.clearDeletedMessages(account: context.account)
                |> deliverOnMainQueue).start(completed: {
                    count { after in
                        self.check("kept messages can be cleared", before == 3 && after == 0, "\(before) -> \(after)")
                    }
                })
            }
        }
        add("streamer-mode", 1.6) {
            rootController.popToRoot(animated: false)
            Fruitgram.set(.streamerMode, true)
        }
        add("last", 1.6) {
            self.resetSwitches()
            Fruitgram.set(.hideAllChats, true)
            Fruitgram.avatarRounding = 25
            let _ = FruitgramPicture.chatList.set(self.picture([.systemPurple, .systemOrange]))
        }
        return steps
    }
}
