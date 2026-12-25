import Foundation
import Postbox
import SwiftSignalKit
import TelegramApi
import MtProtoKit

// MARK: - Settings

/// One switch on the Fruitgram settings pages.
public struct FruitgramFlag: Hashable {
    public let key: String
    public let isOnByDefault: Bool

    public init(_ key: String, isOnByDefault: Bool = false) {
        self.key = key
        self.isOnByDefault = isOnByDefault
    }
}

public extension FruitgramFlag {
    // Ghost mode.
    static let ghostRead = FruitgramFlag("ghostRead")
    static let ghostTyping = FruitgramFlag("ghostTyping")
    static let ghostOnline = FruitgramFlag("ghostOnline")
    static let ghostStories = FruitgramFlag("ghostStories")
    /// "Don't send read receipts" was on at least once.
    static let ghostReadUsed = FruitgramFlag("ghostReadUsed")

    static let ghostParts: [FruitgramFlag] = [.ghostRead, .ghostTyping, .ghostOnline, .ghostStories]

    // Filters.
    static let filters = FruitgramFlag("filters")
    static let hideFromBlocked = FruitgramFlag("hideFromBlocked")
    static let hideAds = FruitgramFlag("hideAds", isOnByDefault: true)

    // General.
    static let hideStories = FruitgramFlag("hideStories")
    static let noLinkWarning = FruitgramFlag("noLinkWarning")
    static let noSimilarChannels = FruitgramFlag("noSimilarChannels")
    static let zalgoFilter = FruitgramFlag("zalgoFilter")
    static let confirmStickers = FruitgramFlag("confirmStickers")
    static let confirmGifs = FruitgramFlag("confirmGifs")
    static let confirmVoice = FruitgramFlag("confirmVoice")
    static let confirmRound = FruitgramFlag("confirmRound")
    static let showSeconds = FruitgramFlag("showSeconds")
    static let botApiIds = FruitgramFlag("botApiIds", isOnByDefault: true)
    static let keepDeleted = FruitgramFlag("keepDeleted", isOnByDefault: true)
    static let keepEdits = FruitgramFlag("keepEdits", isOnByDefault: true)

    // Appearance.
    static let hidePremiumStatuses = FruitgramFlag("hidePremiumStatuses")
    static let noChatWallpapers = FruitgramFlag("noChatWallpapers")
    static let hideFolderCounters = FruitgramFlag("hideFolderCounters")
    static let hideAllChats = FruitgramFlag("hideAllChats")
    static let quickGhost = FruitgramFlag("quickGhost", isOnByDefault: true)
    static let quickStreamer = FruitgramFlag("quickStreamer", isOnByDefault: true)

    // Chats.
    static let iconsInsteadOfText = FruitgramFlag("iconsInsteadOfText", isOnByDefault: true)
    static let noBubbleTail = FruitgramFlag("noBubbleTail")
    static let hideShareButton = FruitgramFlag("hideShareButton")
    static let noColoredReplies = FruitgramFlag("noColoredReplies")
    static let fadeDeleted = FruitgramFlag("fadeDeleted")
    static let messageDetails = FruitgramFlag("messageDetails", isOnByDefault: true)

    // Other.
    static let showProfileId = FruitgramFlag("showProfileId", isOnByDefault: true)
    static let streamerMode = FruitgramFlag("streamerMode")
}

/// Everything Fruitgram remembers. The values are read for every message on screen
/// and for every request, from any thread, so they live in memory; UserDefaults
/// only keeps them between launches.
public enum Fruitgram {
    private static let flags = Atomic<[String: Bool]>(value: [:])
    private static let numbers = Atomic<[String: Int]>(value: [:])
    private static let peerLists = Atomic<[String: Set<Int64>]>(value: [:])
    private static let changedPipe = ValuePipe<String>()

    /// The key of every setting that changes.
    public static var changed: Signal<String, NoError> {
        return self.changedPipe.signal()
    }

    /// For things that are not switches, such as a new background picture.
    public static func notifyChanged(_ key: String) {
        self.changedPipe.putNext(key)
    }

    private static func storageKey(_ key: String) -> String {
        return "fruitgram." + key
    }

    public static func isOn(_ flag: FruitgramFlag) -> Bool {
        if let value = self.flags.with({ $0[flag.key] }) {
            return value
        }
        let value = (UserDefaults.standard.object(forKey: self.storageKey(flag.key)) as? NSNumber)?.boolValue ?? flag.isOnByDefault
        self.remember(flag, value)
        return value
    }

    public static func set(_ flag: FruitgramFlag, _ value: Bool) {
        if flag == .ghostRead && value && !self.isOn(.ghostReadUsed) {
            self.set(.ghostReadUsed, true)
        }
        self.remember(flag, value)
        UserDefaults.standard.set(value, forKey: self.storageKey(flag.key))
        self.changedPipe.putNext(flag.key)
    }

    private static func remember(_ flag: FruitgramFlag, _ value: Bool) {
        let _ = self.flags.modify { current in
            var current = current
            current[flag.key] = value
            return current
        }
    }

    public static func number(_ key: String, default defaultValue: Int) -> Int {
        if let value = self.numbers.with({ $0[key] }) {
            return value
        }
        let value = (UserDefaults.standard.object(forKey: self.storageKey(key)) as? NSNumber)?.intValue ?? defaultValue
        let _ = self.numbers.modify { current in
            var current = current
            current[key] = value
            return current
        }
        return value
    }

    public static func setNumber(_ key: String, _ value: Int) {
        let _ = self.numbers.modify { current in
            var current = current
            current[key] = value
            return current
        }
        UserDefaults.standard.set(value, forKey: self.storageKey(key))
        self.changedPipe.putNext(key)
    }

    /// 100 is the usual circle, 0 is a square.
    public static var avatarRounding: Int {
        get {
            return self.number("avatarRounding", default: 100)
        }
        set {
            self.setNumber("avatarRounding", newValue)
        }
    }

    /// How much of the theme colour covers the picture behind the chat list, in percent.
    public static var chatListDimming: Int {
        get {
            return self.number("chatListDimming", default: 45)
        }
        set {
            self.setNumber("chatListDimming", newValue)
        }
    }

    // MARK: Ghost mode

    /// On only when every part of it is on.
    public static var isGhost: Bool {
        return FruitgramFlag.ghostParts.allSatisfy({ self.isOn($0) })
    }

    public static func setGhost(_ value: Bool) {
        for flag in FruitgramFlag.ghostParts {
            self.set(flag, value)
        }
    }

    /// Requests that must not leave the phone. They fail at once, and every caller
    /// already treats an error here as "done", so nothing waits or repeats.
    static func dropsRequest(_ name: String) -> Bool {
        switch name {
        case "messages.readHistory", "channels.readHistory", "messages.readEncryptedHistory",
             "messages.readDiscussion", "messages.readSavedHistory",
             "messages.readMessageContents", "channels.readMessageContents":
            return self.isOn(.ghostRead)
        case "stories.readStories", "stories.incrementStoryViews":
            return self.isOn(.ghostStories)
        case "messages.getSponsoredMessages", "contacts.getSponsoredPeers":
            return self.isOn(.hideAds)
        default:
            return false
        }
    }

    /// The phone may know about more read messages than the server: it was not told
    /// on purpose. Without this the app would compare the two again and again.
    static var trustsLocalReadState: Bool {
        return self.isOn(.ghostRead) || self.isOn(.ghostReadUsed)
    }

    static func droppedRequest<T>() -> Signal<T, MTRpcError> {
        return .fail(MTRpcError(errorCode: 400, errorDescription: "FRUITGRAM_NOT_SENT"))
    }

    // MARK: Language

    private static let isRussianLanguage = Atomic<Bool>(value: isRussianCode(Locale.preferredLanguages.first ?? "en"))

    private static func isRussianCode(_ code: String) -> Bool {
        return ["ru", "uk", "be"].contains(String(code.lowercased().prefix(2)))
    }

    public static func setLanguage(_ code: String) {
        let _ = self.isRussianLanguage.swap(self.isRussianCode(code))
    }

    /// Russian text for Russian, Ukrainian and Belarusian, English for the rest.
    public static func text(_ russian: String, _ english: String) -> String {
        return self.isRussianLanguage.with({ $0 }) ? russian : english
    }

    /// The app never calls itself by the name of the original.
    public static func renamed(_ text: String) -> String {
        guard text.contains("Telegram") else {
            return text
        }
        return text.replacingOccurrences(of: "Telegram", with: "Fruitgram")
    }

    // MARK: People

    private static func peerList(_ key: String) -> Set<Int64> {
        if let value = self.peerLists.with({ $0[key] }) {
            return value
        }
        let stored = UserDefaults.standard.array(forKey: self.storageKey(key)) as? [NSNumber] ?? []
        let value = Set(stored.map(\.int64Value))
        let _ = self.peerLists.modify { current in
            var current = current
            current[key] = value
            return current
        }
        return value
    }

    private static func setPeerList(_ key: String, _ value: Set<Int64>) {
        let _ = self.peerLists.modify { current in
            var current = current
            current[key] = value
            return current
        }
        UserDefaults.standard.set(value.map({ NSNumber(value: $0) }), forKey: self.storageKey(key))
        self.changedPipe.putNext(key)
    }

    /// Accounts of this app: their own premium status stays visible to them.
    private static let ownPeerIds = Atomic<Set<PeerId>>(value: Set())

    static func registerAccount(_ peerId: PeerId) {
        let _ = self.ownPeerIds.modify { current in
            return current.union([peerId])
        }
    }

    static func hidesStatus(of peerId: PeerId) -> Bool {
        return self.isOn(.hidePremiumStatuses) && !self.ownPeerIds.with({ $0.contains(peerId) })
    }

    /// The local "shadow ban": the person does not know, others see everything.
    public static var shadowBanned: [PeerId] {
        return self.peerList("shadowBanned").map({ PeerId($0) })
    }

    public static func isShadowBanned(_ peerId: PeerId) -> Bool {
        return self.peerList("shadowBanned").contains(peerId.toInt64())
    }

    public static func setShadowBanned(_ peerId: PeerId, _ value: Bool) {
        var list = self.peerList("shadowBanned")
        if value {
            list.insert(peerId.toInt64())
            self.set(.filters, true)
        } else {
            list.remove(peerId.toInt64())
        }
        self.setPeerList("shadowBanned", list)
    }

    private static func blockedKey(_ accountPeerId: PeerId) -> String {
        return "blocked.\(accountPeerId.toInt64())"
    }

    static func setBlocked(_ peerId: PeerId, _ value: Bool, accountPeerId: PeerId) {
        var list = self.peerList(self.blockedKey(accountPeerId))
        if value {
            list.insert(peerId.toInt64())
        } else {
            list.remove(peerId.toInt64())
        }
        self.setPeerList(self.blockedKey(accountPeerId), list)
    }

    /// Asks the server who is blocked. Needed only by the filter.
    public static func refreshBlocked(account: Account) -> Signal<Never, NoError> {
        guard self.isOn(.filters) && self.isOn(.hideFromBlocked) else {
            return .complete()
        }
        let key = self.blockedKey(account.peerId)
        return self.loadBlocked(network: account.network, offset: 0, loaded: Set())
        |> afterNext { list in
            self.setPeerList(key, list)
        }
        |> ignoreValues
    }

    private static func loadBlocked(network: Network, offset: Int32, loaded: Set<Int64>) -> Signal<Set<Int64>, NoError> {
        return network.request(Api.functions.contacts.getBlocked(flags: 0, offset: offset, limit: 100))
        |> map(Optional.init)
        |> `catch` { _ -> Signal<Api.contacts.Blocked?, NoError> in
            return .single(nil)
        }
        |> mapToSignal { result -> Signal<Set<Int64>, NoError> in
            guard let result else {
                return .complete()
            }
            let page: [Api.PeerBlocked]
            let total: Int32
            switch result {
            case let .blocked(data):
                page = data.blocked
                total = offset + Int32(data.blocked.count)
            case let .blockedSlice(data):
                page = data.blocked
                total = data.count
            }
            var loaded = loaded
            for item in page {
                switch item {
                case let .peerBlocked(data):
                    loaded.insert(data.peerId.peerId.toInt64())
                }
            }
            let nextOffset = offset + Int32(page.count)
            if page.isEmpty || nextOffset >= total {
                return .single(loaded)
            }
            return self.loadBlocked(network: network, offset: nextOffset, loaded: loaded)
        }
    }

    /// Filters: true for messages that must not be shown in a chat.
    public static func hides(_ message: Message, accountPeerId: PeerId) -> Bool {
        guard self.isOn(.filters), message.flags.contains(.Incoming), let author = message.author, author.id != accountPeerId else {
            return false
        }
        if message.media.contains(where: { $0 is TelegramMediaAction }) {
            return false
        }
        if self.isShadowBanned(author.id) {
            return true
        }
        // In a private chat with a blocked person the history stays.
        if self.isOn(.hideFromBlocked) && message.id.peerId.namespace != Namespaces.Peer.CloudUser {
            return self.peerList(self.blockedKey(accountPeerId)).contains(author.id.toInt64())
        }
        return false
    }

    /// The ID shown in profiles: as bots see it, or as the servers do.
    public static func formattedId(_ peerId: PeerId) -> String {
        let value = peerId.id._internalGetInt64Value()
        guard self.isOn(.botApiIds) else {
            return "\(value)"
        }
        switch peerId.namespace {
        case Namespaces.Peer.CloudChannel:
            return "-100\(value)"
        case Namespaces.Peer.CloudGroup:
            return "-\(value)"
        default:
            return "\(value)"
        }
    }

    // MARK: Text

    /// Removes "cursed" text: three and more marks above or below one letter.
    /// Usual accents stay. Formatting moves together with the letters.
    public static func withoutZalgo(text: String, entities: [MessageTextEntity]) -> (text: String, entities: [MessageTextEntity]) {
        var result = String.UnicodeScalarView()
        var marks: [Unicode.Scalar] = []
        // Removed pieces: where they were and how long, in UTF-16 units.
        var removed: [(position: Int, length: Int)] = []
        var position = 0

        func finishMarks() {
            let length = marks.reduce(0, { $0 + ($1.value > 0xffff ? 2 : 1) })
            if marks.count >= 3 {
                removed.append((position - length, length))
            } else {
                result.append(contentsOf: marks)
            }
            marks.removeAll()
        }

        for scalar in text.unicodeScalars {
            switch scalar.properties.generalCategory {
            case .nonspacingMark, .enclosingMark:
                marks.append(scalar)
            default:
                if !marks.isEmpty {
                    finishMarks()
                }
                result.append(scalar)
            }
            position += scalar.value > 0xffff ? 2 : 1
        }
        if !marks.isEmpty {
            finishMarks()
        }
        if removed.isEmpty {
            return (text, entities)
        }

        func moved(_ offset: Int) -> Int {
            var value = offset
            for item in removed where item.position < offset {
                value -= min(item.length, offset - item.position)
            }
            return value
        }
        let movedEntities = entities.compactMap { entity -> MessageTextEntity? in
            let range = moved(entity.range.lowerBound) ..< moved(entity.range.upperBound)
            return range.isEmpty ? nil : MessageTextEntity(range: range, type: entity.type)
        }
        return (String(result), movedEntities)
    }
}

// MARK: - Deleted messages

public extension LocalMessageTags {
    /// The other side deleted this message, Fruitgram kept it.
    static let FruitgramDeleted = LocalMessageTags(rawValue: 1 << 16)
}

public extension Message {
    var isFruitgramDeleted: Bool {
        return self.localTags.contains(.FruitgramDeleted)
    }

    /// Earlier versions of an edited message, the oldest first.
    var fruitgramEdits: [FruitgramEditsMessageAttribute.Version] {
        for attribute in self.attributes {
            if let attribute = attribute as? FruitgramEditsMessageAttribute {
                return attribute.versions
            }
        }
        return []
    }
}

public extension Fruitgram {
    /// The server says these messages are gone. Marks the ones to keep and returns
    /// the rest, which must be deleted as usual.
    internal static func keepDeleted(transaction: Transaction, ids: [MessageId], channelPts: Int32? = nil) -> [MessageId] {
        guard self.isOn(.keepDeleted) else {
            return ids
        }
        return ids.filter { id in
            guard id.namespace == Namespaces.Message.Cloud && id.peerId.namespace != Namespaces.Peer.SecretChat else {
                return true
            }
            var isKept = false
            transaction.updateMessage(id, update: { message in
                if message.media.contains(where: { $0 is TelegramMediaAction }) {
                    return .skip
                }
                isKept = true
                if message.isFruitgramDeleted && channelPts == nil {
                    return .skip
                }
                var forwardInfo: StoreMessageForwardInfo?
                if let info = message.forwardInfo {
                    forwardInfo = StoreMessageForwardInfo(authorId: info.author?.id, sourceId: info.source?.id, sourceMessageId: info.sourceMessageId, date: info.date, authorSignature: info.authorSignature, psaType: info.psaType, flags: info.flags)
                }
                var attributes = message.attributes
                if let channelPts {
                    // Marked as checked, or the app would ask about it again and again.
                    attributes.removeAll(where: { $0 is ChannelMessageStateVersionAttribute })
                    attributes.append(ChannelMessageStateVersionAttribute(pts: channelPts))
                }
                return .update(StoreMessage(id: message.id, customStableId: nil, globallyUniqueId: message.globallyUniqueId, groupingKey: message.groupingKey, threadId: message.threadId, timestamp: message.timestamp, flags: StoreMessageFlags(message.flags), tags: message.tags, globalTags: message.globalTags, localTags: message.localTags.union(.FruitgramDeleted), forwardInfo: forwardInfo, authorId: message.author?.id, text: message.text, attributes: attributes, media: message.media))
            })
            return !isKept
        }
    }

    static func deletedMessageIds(account: Account) -> Signal<[MessageId], NoError> {
        let key = PostboxViewKey.localMessageTag(.FruitgramDeleted)
        return account.postbox.combinedView(keys: [key])
        |> map { views -> [MessageId] in
            guard let view = views.views[key] as? LocalMessageTagsView else {
                return []
            }
            return Array(view.messages.keys)
        }
    }

    /// Removes the kept messages from this phone for good.
    static func clearDeletedMessages(account: Account) -> Signal<Never, NoError> {
        return self.deletedMessageIds(account: account)
        |> take(1)
        |> mapToSignal { ids -> Signal<Never, NoError> in
            return account.postbox.transaction { transaction -> Void in
                _internal_deleteMessages(transaction: transaction, mediaBox: account.postbox.mediaBox, ids: ids)
            }
            |> ignoreValues
        }
    }
}

// MARK: - Edit history

/// Earlier versions of an edited message. Lives in the message itself, so it goes
/// away together with it.
public final class FruitgramEditsMessageAttribute: MessageAttribute {
    public struct Version: Equatable {
        public let text: String
        public let date: Int32

        public init(text: String, date: Int32) {
            self.text = text
            self.date = date
        }
    }

    public let versions: [Version]

    public init(versions: [Version]) {
        self.versions = versions
    }

    public init(decoder: PostboxDecoder) {
        let texts = decoder.decodeStringArrayForKey("t")
        let dates = decoder.decodeInt32ArrayForKey("d")
        self.versions = zip(texts, dates).map({ Version(text: $0.0, date: $0.1) })
    }

    public func encode(_ encoder: PostboxEncoder) {
        encoder.encodeStringArray(self.versions.map(\.text), forKey: "t")
        encoder.encodeInt32Array(self.versions.map(\.date), forKey: "d")
    }
}

extension Fruitgram {
    /// The server sent a new version of a message: the old text goes to its history.
    static func withEditHistory(previous: Message, updated: StoreMessage) -> StoreMessage {
        var versions = previous.fruitgramEdits
        if self.isOn(.keepEdits) && !previous.text.isEmpty && previous.text != updated.text {
            let editDate = previous.attributes.compactMap({ ($0 as? EditedMessageAttribute)?.date }).first
            versions.append(FruitgramEditsMessageAttribute.Version(text: previous.text, date: editDate ?? previous.timestamp))
            if versions.count > 30 {
                versions.removeFirst(versions.count - 30)
            }
        }
        if versions.isEmpty {
            return updated
        }
        var attributes = updated.attributes.filter({ !($0 is FruitgramEditsMessageAttribute) })
        attributes.append(FruitgramEditsMessageAttribute(versions: versions))
        return updated.withUpdatedAttributes(attributes)
    }
}
