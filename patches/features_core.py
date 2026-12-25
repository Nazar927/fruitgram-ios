"""Fruitgram features inside TelegramCore. The code itself is in swift/, here
are only the places of the app that call it."""


def apply(edit):
    core = "submodules/TelegramCore/Sources/"

    # Ghost mode, ads: requests that are not sent.
    blocked = """        if Fruitgram.dropsRequest(data.0.name) {
            return Fruitgram.droppedRequest()
        }
"""
    edit(core + "Network/Network.swift",
         ("""automaticFloodWait: Bool = true, onFloodWaitError: ((String) -> Void)? = nil) -> Signal<NetworkRequestResult<T>, MTRpcError> {
        let requestService = self.requestService
""", """automaticFloodWait: Bool = true, onFloodWaitError: ((String) -> Void)? = nil) -> Signal<NetworkRequestResult<T>, MTRpcError> {
""" + blocked + """        let requestService = self.requestService
""", 1),
         ("""automaticFloodWait: Bool = true, onFloodWaitError: ((String) -> Void)? = nil) -> Signal<T, MTRpcError> {
        let requestService = self.requestService
""", """automaticFloodWait: Bool = true, onFloodWaitError: ((String) -> Void)? = nil) -> Signal<T, MTRpcError> {
""" + blocked + """        let requestService = self.requestService
""", 1))

    # Ads saved from before are not shown either.
    edit(core + "TelegramEngine/Messages/AdMessages.swift",
         ("""        if messageId == nil {
            self.state.set(CachedState.getCached(""", """        if Fruitgram.isOn(.hideAds) {
            self.state.set(.single(State(interPostInterval: nil, messages: [])))
        } else if messageId == nil {
            self.state.set(CachedState.getCached(""", 1))

    # Ghost mode: "typing". Speaking in a voice chat stays visible: there it is
    # about the sound, not about the person.
    edit(core + "State/ManagedLocalInputActivities.swift",
         ("""private func requestActivity(postbox: Postbox, network: Network, accountPeerId: PeerId, peerId: PeerId, threadId: Int64?, activity: PeerInputActivity?) -> Signal<Void, NoError> {
""", """private func requestActivity(postbox: Postbox, network: Network, accountPeerId: PeerId, peerId: PeerId, threadId: Int64?, activity: PeerInputActivity?) -> Signal<Void, NoError> {
    if Fruitgram.isOn(.ghostTyping) {
        if case .speakingInGroupCall? = activity {
        } else {
            return .complete()
        }
    }
""", 1))

    # Ghost mode: "online". The usual reminder every 30 seconds says "offline".
    edit(core + "State/ManagedAccountPresence.swift",
         ("    private var shouldKeepOnlinePresenceDisposable: Disposable?\n",
          "    private var shouldKeepOnlinePresenceDisposable: Disposable?\n"
          "    private var fruitgramDisposable: Disposable?\n", 1),
         ("""                self.wasOnline = value
                self.updatePresence(value)
            }
        })
""", """                self.wasOnline = value
                self.updatePresence(value)
            }
        })
        self.fruitgramDisposable = (Fruitgram.changed
        |> filter { $0 == FruitgramFlag.ghostOnline.key }
        |> deliverOn(self.queue)).start(next: { [weak self] _ in
            guard let self, self.wasOnline else {
                return
            }
            self.onlineTimer?.invalidate()
            self.updatePresence(true)
        })
""", 1),
         ("        self.shouldKeepOnlinePresenceDisposable?.dispose()\n",
          "        self.shouldKeepOnlinePresenceDisposable?.dispose()\n"
          "        self.fruitgramDisposable?.dispose()\n", 1),
         ("updateStatus(offline: .boolFalse)",
          "updateStatus(offline: Fruitgram.isOn(.ghostOnline) ? .boolTrue : .boolFalse)", 1))

    # Ghost mode: what is read here stays read, even if the server says otherwise.
    edit(core + "State/SynchronizePeerReadState.swift",
         ("""                                    if localMaxIncomingReadId > updatedMaxIncomingReadId {
                                        return .retry
""", """                                    if localMaxIncomingReadId > updatedMaxIncomingReadId {
                                        if Fruitgram.trustsLocalReadState {
                                            transaction.confirmSynchronizedIncomingReadState(peerId)
                                            return nil
                                        }
                                        return .retry
""", 1))

    # Deleted messages stay with a mark, edited ones remember the old text.
    edit(core + "State/AccountStateManagementUtils.swift",
         ("""            case let .DeleteMessagesWithGlobalIds(ids):
                var resourceIds: [MediaResourceId] = []
""", """            case let .DeleteMessagesWithGlobalIds(allIds):
                let allMessageIds = transaction.messageIdsForGlobalIds(allIds)
                let keptIds = Set(allMessageIds).subtracting(Fruitgram.keepDeleted(transaction: transaction, ids: allMessageIds)).map(\.id)
                let ids = allIds.filter({ !keptIds.contains($0) })
                var resourceIds: [MediaResourceId] = []
""", 1),
         ("""            case let .DeleteMessages(ids):
                _internal_deleteMessages(transaction: transaction, mediaBox: mediaBox, ids: ids, manual""",
          """            case let .DeleteMessages(allIds):
                let ids = Fruitgram.keepDeleted(transaction: transaction, ids: allIds)
                _internal_deleteMessages(transaction: transaction, mediaBox: mediaBox, ids: ids, manual""", 1),
         ("                    return .update(message.withUpdatedLocalTags(updatedLocalTags).withUpdatedFlags(updatedFlags).withUpdatedAttributes(updatedAttributes).withUpdatedMedia(updatedMedia))\n",
          "                    return .update(Fruitgram.withEditHistory(previous: previousMessage, updated: message.withUpdatedLocalTags(updatedLocalTags).withUpdatedFlags(updatedFlags).withUpdatedAttributes(updatedAttributes).withUpdatedMedia(updatedMedia)))\n", 1))

    # The same when the app compares its history with the server.
    edit(core + "State/HistoryViewStateValidation.swift",
         ("return .update(message.withUpdatedLocalTags(updatedLocalTags))",
          "return .update(Fruitgram.withEditHistory(previous: currentMessage, updated: message.withUpdatedLocalTags(updatedLocalTags)))", 2),
         ("_internal_deleteMessages(transaction: transaction, mediaBox: postbox.mediaBox, ids: [id])",
          "_internal_deleteMessages(transaction: transaction, mediaBox: postbox.mediaBox, ids: Fruitgram.keepDeleted(transaction: transaction, ids: [id], channelPts: channelPts))", 2))

    edit(core + "Account/AccountManager.swift",
         ("    declareEncodable(EditedMessageAttribute.self, f: { EditedMessageAttribute(decoder: $0) })\n",
          "    declareEncodable(EditedMessageAttribute.self, f: { EditedMessageAttribute(decoder: $0) })\n"
          "    declareEncodable(FruitgramEditsMessageAttribute.self, f: { FruitgramEditsMessageAttribute(decoder: $0) })\n", 1))

    # Premium statuses of other people.
    edit(core + "Utils/PeerUtils.swift",
         ("""    var emojiStatus: PeerEmojiStatus? {
        switch self {
""", """    var emojiStatus: PeerEmojiStatus? {
        if Fruitgram.hidesStatus(of: self.id) {
            return nil
        }
        switch self {
""", 1))
    edit(core + "Account/Account.swift",
         ("        self.accountPresenceManager = AccountPresenceManager(",
          "        Fruitgram.registerAccount(peerId)\n"
          "        self.accountPresenceManager = AccountPresenceManager(", 1))

    # Who is blocked, for the filter.
    edit(core + "TelegramEngine/Privacy/BlockedPeers.swift",
         ("""                        if result != nil {
                            transaction.updatePeerCachedData(peerIds: Set([peerId]), update: { _, current in
                                let previous: CachedUserData
                                if let current = current as? CachedUserData {
                                    previous = current
                                } else {
                                    previous = CachedUserData()
                                }
                                return previous.withUpdatedIsBlocked(isBlocked)
""", """                        if result != nil {
                            Fruitgram.setBlocked(peerId, isBlocked, accountPeerId: account.peerId)
                            transaction.updatePeerCachedData(peerIds: Set([peerId]), update: { _, current in
                                let previous: CachedUserData
                                if let current = current as? CachedUserData {
                                    previous = current
                                } else {
                                    previous = CachedUserData()
                                }
                                return previous.withUpdatedIsBlocked(isBlocked)
""", 1))

    # Similar channels are neither asked for nor shown.
    edit(core + "TelegramEngine/Peers/ChannelRecommendation.swift",
         ("""func _internal_requestRecommendedChannels(account: Account, peerId: EnginePeer.Id?, forceUpdate: Bool) -> Signal<Never, NoError> {
""", """func _internal_requestRecommendedChannels(account: Account, peerId: EnginePeer.Id?, forceUpdate: Bool) -> Signal<Never, NoError> {
    if Fruitgram.isOn(.noSimilarChannels) {
        return .complete()
    }
""", 1),
         ("""func _internal_recommendedChannels(account: Account, peerId: EnginePeer.Id?) -> Signal<RecommendedChannels?, NoError> {
""", """func _internal_recommendedChannels(account: Account, peerId: EnginePeer.Id?) -> Signal<RecommendedChannels?, NoError> {
    if Fruitgram.isOn(.noSimilarChannels) {
        return .single(nil)
    }
""", 1))
