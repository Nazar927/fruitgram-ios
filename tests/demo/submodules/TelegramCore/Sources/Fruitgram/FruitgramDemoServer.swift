import Foundation
import Postbox
import SwiftSignalKit
import TelegramApi
import MtProtoKit

/// Only in test builds: does what the app does when the server sends news.
public enum FruitgramDemoServer {
    /// "These messages were deleted" and "this message has a new text", through
    /// the same code that handles real updates.
    public static func sendNews(account: Account, accountManager: AccountManager<TelegramAccountManagerTypes>, deleted: [MessageId], deletedByNumber: [Int32], edited: [(id: MessageId, text: String, date: Int32)]) -> Signal<Void, NoError> {
        return account.postbox.transaction { transaction -> Void in
            let initialState = AccountInitialState(state: AuthorizedAccountState.State(pts: 1, qts: 1, date: 1, seq: 1), peerIds: Set(), peerIdsRequiringLocalChatState: Set(), channelStates: [:], peerChatInfos: [:], locallyGeneratedMessageTimestamps: [:], cloudReadStates: [:], channelsToPollExplicitely: Set())
            var state = AccountMutableState(initialState: initialState, initialPeers: [:], initialReferencedReplyMessageIds: ReferencedReplyMessageIds(), initialReferencedGeneralMessageIds: Set(), initialStoredMessages: Set(), initialStoredStories: [:], initialReadInboxMaxIds: [:], storedMessagesByPeerIdAndTimestamp: [:], initialSentScheduledMessageIds: Set())
            if !deleted.isEmpty {
                state.deleteMessages(deleted)
            }
            if !deletedByNumber.isEmpty {
                state.deleteMessagesWithGlobalIds(deletedByNumber)
            }
            for item in edited {
                guard let message = transaction.getMessage(item.id) else {
                    continue
                }
                var attributes = message.attributes.filter({ !($0 is EditedMessageAttribute) && !($0 is FruitgramEditsMessageAttribute) })
                attributes.append(EditedMessageAttribute(date: item.date, isHidden: false))
                state.editMessage(item.id, message: StoreMessage(id: message.id, customStableId: nil, globallyUniqueId: message.globallyUniqueId, groupingKey: message.groupingKey, threadId: message.threadId, timestamp: message.timestamp, flags: StoreMessageFlags(message.flags), tags: message.tags, globalTags: message.globalTags, localTags: [], forwardInfo: nil, authorId: message.author?.id, text: item.text, attributes: attributes, media: message.media))
            }
            let finalState = AccountFinalState(state: state, shouldPoll: false, incomplete: false, missingUpdatesFromChannels: Set(), discard: false)
            let _ = replayFinalState(accountManager: accountManager, postbox: account.postbox, accountPeerId: account.peerId, mediaBox: account.postbox.mediaBox, encryptionProvider: account.network.encryptionProvider, transaction: transaction, auxiliaryMethods: account.auxiliaryMethods, finalState: finalState, removePossiblyDeliveredMessagesUniqueIds: [:], ignoreDate: false, skipVerification: true)
        }
    }

    /// What happens to a request: "dropped" at once, or "sent" (here nobody answers).
    private static func fate<T>(of request: (FunctionDescription, Buffer, DeserializeFunctionResponse<T>), account: Account) -> Signal<String, NoError> {
        return (account.network.request(request)
        |> map { _ -> String in
            return "answered"
        }
        |> `catch` { error -> Signal<String, NoError> in
            return .single(error.errorDescription == "FRUITGRAM_NOT_SENT" ? "dropped" : "error \(error.errorDescription ?? "")")
        })
        |> timeout(1.5, queue: Queue.concurrentDefaultQueue(), alternate: .single("sent"))
        |> take(1)
    }

    public static func requests(account: Account) -> Signal<[(String, String)], NoError> {
        let user = Api.InputPeer.inputPeerSelf
        return combineLatest(
            self.fate(of: Api.functions.messages.readHistory(peer: user, maxId: 1), account: account),
            self.fate(of: Api.functions.messages.readMessageContents(id: [1]), account: account),
            self.fate(of: Api.functions.stories.readStories(peer: user, maxId: 1), account: account),
            self.fate(of: Api.functions.help.getConfig(), account: account)
        )
        |> map { read, contents, stories, other -> [(String, String)] in
            return [("read", read), ("contents", contents), ("stories", stories), ("other", other)]
        }
    }

    public static func hides(_ message: Message, accountPeerId: PeerId) -> Bool {
        return Fruitgram.hides(message, accountPeerId: accountPeerId)
    }

    public static func setBlocked(_ peerId: PeerId, _ value: Bool, accountPeerId: PeerId) {
        Fruitgram.setBlocked(peerId, value, accountPeerId: accountPeerId)
    }
}
