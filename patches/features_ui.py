"""Fruitgram features on the screens of the app. The code itself is in swift/,
here are only the places of the app that call it."""


def apply(edit):
    messages(edit)
    chat(edit)
    chat_list(edit)
    profile_and_settings(edit)
    avatars(edit)
    texts(edit)
    application(edit)


def messages(edit):
    chat = "submodules/TelegramUI/Components/Chat/"

    # Seconds and the mark of a deleted message next to the time.
    edit(chat + "ChatMessageDateAndStatusNode/Sources/StringForMessageTimestampStatus.swift",
         ("    var dateText = stringForMessageTimestamp(timestamp: timestamp, dateTimeFormat: dateTimeFormat)\n",
          "    var dateText = stringForMessageTimestamp(timestamp: timestamp, dateTimeFormat: dateTimeFormat, withSeconds: Fruitgram.isOn(.showSeconds))\n", 1),
         ("""            dateText = "\\(authorTitle), \\(dateText)"
        }
    }
""", """            dateText = "\\(authorTitle), \\(dateText)"
        }
    }
    if message._asMessage().isFruitgramDeleted {
        dateText = (Fruitgram.isOn(.iconsInsteadOfText) ? "🗑" : Fruitgram.text("удалено", "deleted")) + " " + dateText
    }
""", 1))
    edit(chat + "ChatMessageDateAndStatusNode/Sources/ChatMessageDateAndStatusNode.swift",
         ("""                    updatedDateText = "\\(arguments.presentationData.strings.Conversation_MessageEditedLabel) \\(updatedDateText)"
""", """                    let editedLabel = Fruitgram.isOn(.iconsInsteadOfText) ? "✏️" : arguments.presentationData.strings.Conversation_MessageEditedLabel
                    updatedDateText = "\\(editedLabel) \\(updatedDateText)"
""", 1))

    # The side "Share" button and the tail of a bubble.
    edit(chat + "ChatMessageBubbleItemNode/Sources/ChatMessageBubbleItemNode.swift",
         ("""        var tmpWidth: CGFloat
        if allowFullWidth {
            tmpWidth = baseWidth
""", """        if Fruitgram.isOn(.hideShareButton) && !isAd {
            needsShareButton = false
        }

        var tmpWidth: CGFloat
        if allowFullWidth {
            tmpWidth = baseWidth
""", 1),
         ("""        var forceBackgroundSide = false
        if actionButtonsSizeAndApply != nil {
""", """        var forceBackgroundSide = false
        if actionButtonsSizeAndApply != nil || Fruitgram.isOn(.noBubbleTail) {
""", 1))
    for name in ("Sticker", "InstantVideo", "AnimatedSticker"):
        edit(f"{chat}ChatMessage{name}ItemNode/Sources/ChatMessage{name}ItemNode.swift",
             ("""            var updatedShareButtonNode: ChatMessageShareButton?
            if needsShareButton {
""", """            var updatedShareButtonNode: ChatMessageShareButton?
            if needsShareButton && !Fruitgram.isOn(.hideShareButton) {
""", 1))

    # Replies without the colours and pictures of the other person.
    edit(chat + "ChatMessageReplyInfoNode/Sources/ChatMessageReplyInfoNode.swift",
         ("""            if arguments.isSummarized {
                authorNameColor = nil
            }
""", """            if arguments.isSummarized {
                authorNameColor = nil
            }
            if Fruitgram.isOn(.noColoredReplies) {
                authorNameColor = nil
                dashSecondaryColor = nil
                dashTertiaryColor = nil
                giftEmojiFileId = nil
            }
""", 1),
         ("                if let backgroundEmojiId = author?.backgroundEmojiId {\n",
          "                if !Fruitgram.isOn(.noColoredReplies), let backgroundEmojiId = author?.backgroundEmojiId {\n", 1))

    # "Cursed" text.
    edit(chat + "ChatMessageTextBubbleContentNode/Sources/ChatMessageTextBubbleContentNode.swift",
         ("                if incoming && item.associatedData.isSuspiciousPeer, let entities = messageEntities {\n",
          """                if Fruitgram.isOn(.zalgoFilter) {
                    let clean = Fruitgram.withoutZalgo(text: rawText, entities: messageEntities ?? [])
                    rawText = clean.text
                    if messageEntities != nil {
                        messageEntities = clean.entities
                    }
                }
                if incoming && item.associatedData.isSuspiciousPeer, let entities = messageEntities {
""", 1),
         # The preview on the page "Chats" (all previews in settings show 18:20).
         ("                        edited: edited && !item.presentationData.isPreview,\n",
          "                        edited: edited && (!item.presentationData.isPreview || item.message.timestamp == 66000),\n", 1))

    # Half-transparent deleted messages.
    edit(chat + "ChatMessageItemView/Sources/ChatMessageItemView.swift",
         ("""    open func setupItem(_ item: ChatMessageItem, synchronousLoad: Bool) {
        self.item = item
    }
""", """    private var fruitgramIsFaded = false

    open func setupItem(_ item: ChatMessageItem, synchronousLoad: Bool) {
        self.item = item

        let isFaded = Fruitgram.isOn(.fadeDeleted) && item.message.isFruitgramDeleted
        if self.fruitgramIsFaded != isFaded {
            self.fruitgramIsFaded = isFaded
            self.alpha = isFaded ? 0.5 : 1.0
        }
    }
""", 1))


def chat(edit):
    ui = "submodules/TelegramUI/Sources/"

    # Filters.
    edit(ui + "ChatHistoryEntriesForView.swift",
         ("""        if pendingRemovedMessages.contains(message.id) {
            continue
        }
""", """        if pendingRemovedMessages.contains(message.id) {
            continue
        }
        if Fruitgram.hides(message, accountPeerId: context.account.peerId) {
            continue
        }
""", 1))
    edit(ui + "ChatHistoryListNode.swift",
         ("            self.chatPresentationDataPromise.get() |> debug_measureTimeToFirstEvent(",
          "            fruitgramRefreshed(self.chatPresentationDataPromise.get()) |> debug_measureTimeToFirstEvent(", 1))

    # Menu of a message.
    edit(ui + "ChatInterfaceStateContextMenus.swift",
         ("        if !isReplyThreadHead, (!data.messageActions.options.intersection([.deleteLocally, .deleteGlobally]).isEmpty || clearCacheAsDelete) {\n",
          """        actions.append(contentsOf: fruitgramMessageActions(context: context, message: message, controllerInteraction: controllerInteraction))

        if !isReplyThreadHead, (!data.messageActions.options.intersection([.deleteLocally, .deleteGlobally]).isEmpty || clearCacheAsDelete) {
""", 1))

    # Questions before sending; wallpapers and themes set by the other person.
    edit(ui + "ChatController.swift",
         ("            strongSelf.presentPaidMessageAlertIfNeeded(completion: { [weak strongSelf] postpone in\n",
          "            strongSelf.presentPaidMessageAlertIfNeeded(confirm: .confirmStickers, completion: { [weak strongSelf] postpone in\n", 1),
         ("                strongSelf.presentPaidMessageAlertIfNeeded(completion: { [weak self] postpone in\n",
          "                strongSelf.presentPaidMessageAlertIfNeeded(confirm: .confirmGifs, completion: { [weak self] postpone in\n", 1),
         ("""            strongSelf.enqueueChatContextResult(collection, result, hideVia: true, closeMediaInput: true, silentPosting: silentPosting, resetTextInputState: resetTextInputState)

            return true
""", """            strongSelf.fruitgramConfirm(.confirmGifs, send: { [weak strongSelf] in
                strongSelf?.enqueueChatContextResult(collection, result, hideVia: true, closeMediaInput: true, silentPosting: silentPosting, resetTextInputState: resetTextInputState)
            })

            return true
""", 1),
         ("""        let chatTheme: Signal<ChatTheme?, NoError> = self.chatThemePromise.get()
""", """        let chatTheme: Signal<ChatTheme?, NoError> = self.chatThemePromise.get()
        |> map { chatTheme -> ChatTheme? in
            return Fruitgram.isOn(.noChatWallpapers) ? nil : chatTheme
        }
""", 1),
         ("            return uploadingChatWallpaper ?? chatWallpaper\n",
          "            return uploadingChatWallpaper ?? (Fruitgram.isOn(.noChatWallpapers) ? nil : chatWallpaper)\n", 1))
    edit(ui + "Chat/ChatControllerLoadDisplayNode.swift",
         ("""        }, sendRecordedMedia: { [weak self] silentPosting, viewOnce in
            self?.presentPaidMessageAlertIfNeeded(count: 1, completion: { [weak self] postpone in
""", """        }, sendRecordedMedia: { [weak self] silentPosting, viewOnce in
            self?.presentPaidMessageAlertIfNeeded(confirm: self?.fruitgramRecordingFlag ?? .confirmVoice, completion: { [weak self] postpone in
""", 1))
    # A finished recording first waits in the panel, then the question appears.
    edit(ui + "Chat/ChatControllerMediaRecording.swift",
         ("""        if let _ = self.presentationInterfaceState.sendPaidMessageStars, case .send = action {
            updatedAction = .preview
            sendImmediately = true
        }
""", """        if let _ = self.presentationInterfaceState.sendPaidMessageStars, case .send = action {
            updatedAction = .preview
            sendImmediately = true
        }
        var fruitgramAsks = false
        var isViewOnce = false
        if case let .send(viewOnce) = updatedAction, Fruitgram.isOn(self.fruitgramRecordingFlag) {
            updatedAction = .preview
            sendImmediately = true
            fruitgramAsks = true
            isViewOnce = viewOnce
        }
""", 1),
         ("""                                    if sendImmediately {
                                        strongSelf.interfaceInteraction?.sendRecordedMedia(false, false)
""", """                                    if sendImmediately {
                                        strongSelf.interfaceInteraction?.sendRecordedMedia(false, isViewOnce)
""", 1),
         ("""                                    strongSelf.recorderFeedback = nil
                                    strongSelf.updateDownButtonVisibility()
                                }
                            }
                        }))
                    }
                default:
""", """                                    strongSelf.recorderFeedback = nil
                                    strongSelf.updateDownButtonVisibility()
                                    if fruitgramAsks {
                                        strongSelf.interfaceInteraction?.sendRecordedMedia(false, false)
                                    }
                                }
                            }
                        }))
                    }
                default:
""", 1))

    # Links: the app still asks when a link signs in somewhere or changes the proxy.
    edit("submodules/TelegramUI/Components/OpenUserGeneratedUrl/Sources/OpenUserGeneratedUrl.swift",
         ("    concealed = parsedConcealed\n",
          "    concealed = parsedConcealed && !Fruitgram.isOn(.noLinkWarning)\n", 1))


def chat_list(edit):
    lists = "submodules/ChatListUI/Sources/"

    edit(lists + "ChatListController.swift",
         ("""    private var presentationDataDisposable: Disposable?

    private let stateDisposable = MetaDisposable()
""", """    private var presentationDataDisposable: Disposable?
    private var fruitgramDisposable: Disposable?

    private let stateDisposable = MetaDisposable()
""", 1),
         ("""        self.presentationDataDisposable?.dispose()
        self.stateDisposable.dispose()
""", """        self.presentationDataDisposable?.dispose()
        self.fruitgramDisposable?.dispose()
        self.stateDisposable.dispose()
""", 1),
         ("""        self.presentationDataDisposable = (context.sharedContext.presentationData
        |> deliverOnMainQueue).startStrict(next: { [weak self] presentationData in
            if let strongSelf = self {
                let previousTheme""", """        self.fruitgramDisposable = (Fruitgram.changed
        |> filter(fruitgramChangesChatList)
        |> deliverOnMainQueue).startStrict(next: { [weak self] _ in
            self?.applyFruitgramSettings()
        }).strict()

        self.presentationDataDisposable = (context.sharedContext.presentationData
        |> deliverOnMainQueue).startStrict(next: { [weak self] presentationData in
            if let strongSelf = self {
                let previousTheme""", 1),
         ("""    private var initializedFilters = false
    private func reloadFilters(""", """    private func applyFruitgramSettings() {
        guard self.isNodeLoaded else {
            return
        }
        if case .chatList(.root) = self.location {
            self.reloadFilters()
        }
        self.chatListDisplayNode.mainContainerNode.redrawWithFruitgramSettings()
        self.requestLayout(transition: .immediate)
    }

    private var initializedFilters = false
    private func reloadFilters(""", 1),
         # Folders: no counters, no "All chats". A hidden tab is never selected.
         ("            let (_, items) = countAndFilterItems\n",
          "            let items = fruitgramFolders(countAndFilterItems.1, location: strongSelf.location)\n", 1),
         ("            let firstItem = countAndFilterItems.1.first?.0 ?? .allChats\n",
          "            let firstItem = items.first?.0 ?? .allChats\n", 1),
         ("""            var selectedEntryId = !strongSelf.initializedFilters ? firstItemEntryId""",
          """            let hidesAllChats = !items.isEmpty && !items.contains(where: { $0.0 == .allChats })
            var selectedEntryId = !strongSelf.initializedFilters ? firstItemEntryId""", 1),
         ("                        for i in (0 ..< index - 1).reversed() {\n",
          "                        for i in (0 ..< max(0, index - 1)).reversed() {\n", 1),
         ("""                    if !found {
                        selectedEntryId = .all
                    }
                } else {
                    selectedEntryId = .all
                }
""", """                    if !found {
                        selectedEntryId = hidesAllChats ? firstItemEntryId : .all
                    }
                } else {
                    selectedEntryId = hidesAllChats ? firstItemEntryId : .all
                }
""", 1),
         ("            if !hasAllChats {\n",
          "            if !hasAllChats && !hidesAllChats {\n", 1),
         ("""        guard !self.context.isFrozen else {
            return false
        }
        switch self.storyPostingAvailability {
""", """        guard !self.context.isFrozen && !Fruitgram.isOn(.hideStories) else {
            return false
        }
        switch self.storyPostingAvailability {
""", 1))

    edit(lists + "ChatListControllerNode.swift",
         ("""func shouldDisplayStoriesInChatListHeader(storySubscriptions: EngineStorySubscriptions, isHidden: Bool) -> Bool {
""", """func shouldDisplayStoriesInChatListHeader(storySubscriptions: EngineStorySubscriptions, isHidden: Bool) -> Bool {
    if Fruitgram.isOn(.hideStories) {
        return false
    }
""", 1),
         # The picture behind the chats.
         ("""public final class ChatListContainerNode: ASDisplayNode, ASGestureRecognizerDelegate {
""", """public final class ChatListContainerNode: ASDisplayNode, ASGestureRecognizerDelegate {
    private var fruitgramBackground: FruitgramChatListBackgroundView?
""", 1),
         ("""        self.itemNodes[.all] = itemNode
        self.addSubnode(itemNode)

        self._ready.set(itemNode.listNode.ready)
""", """        if controller != nil, !previewing, !isInlineMode, case .chatList = location {
            let fruitgramBackground = FruitgramChatListBackgroundView()
            self.fruitgramBackground = fruitgramBackground
            self.view.addSubview(fruitgramBackground)
        }
        self.itemNodes[.all] = itemNode
        self.addSubnode(itemNode)

        self._ready.set(itemNode.listNode.ready)
""", 1),
         ("""        self.panRecognizer?.isEnabled = !isEditing

        transition.updateFrame(layer: self.leftSeparatorLayer,""", """        self.fruitgramBackground?.update(size: layout.size, theme: self.presentationData.theme)

        self.panRecognizer?.isEnabled = !isEditing

        transition.updateFrame(layer: self.leftSeparatorLayer,""", 1),
         ("""    func playArchiveAnimation() {
        if let itemNode = self.itemNodes[self.selectedId] {
""", """    /// Draws the picture and all chats again.
    func redrawWithFruitgramSettings() {
        self.fruitgramBackground?.update(size: self.bounds.size, theme: self.presentationData.theme)
        for (_, itemNode) in self.itemNodes {
            itemNode.listNode.redrawWithFruitgramSettings()
        }
    }

    func playArchiveAnimation() {
        if let itemNode = self.itemNodes[self.selectedId] {
""", 1),
         # "All chats" is hidden: the first folder takes its place. It has to be
         # known to the container before the switch.
         ("""            if !availableFilters.contains(where: { $0.id == self.selectedId }) {
                self.switchToFilter(id: .all, completion: {
                    apply()
                })
""", """            if !availableFilters.contains(where: { $0.id == self.selectedId }), let firstFilter = availableFilters.first, !availableFilters.contains(where: { $0.id == .all }) {
                if !self.availableFilters.contains(where: { $0.id == firstFilter.id }) {
                    self.availableFilters.append(firstFilter)
                }
                self.switchToFilter(id: firstFilter.id, animated: false, completion: {
                    apply()
                })
            } else if !availableFilters.contains(where: { $0.id == self.selectedId }) {
                self.switchToFilter(id: .all, completion: {
                    apply()
                })
""", 1))

    edit(lists + "Node/ChatListItem.swift",
         ("""            storyState = groupReference.storyState
        }

        var peer: EnginePeer?
""", """            storyState = groupReference.storyState
        }
        if Fruitgram.isOn(.hideStories) {
            storyState = nil
        }

        var peer: EnginePeer?
""", 1),
         ("if textString.length == 0, case let .groupReference(data) = item.content, let storyState = data.storyState,",
          "if textString.length == 0, !Fruitgram.isOn(.hideStories), case let .groupReference(data) = item.content, let storyState = data.storyState,", 1),
         ("""                            backgroundColor = theme.pinnedItemBackgroundColor
                            highlightedBackgroundColor = theme.pinnedItemHighlightedBackgroundColor
""", """                            backgroundColor = FruitgramPicture.chatList.isSet ? theme.pinnedItemBackgroundColor.withMultipliedAlpha(0.5) : theme.pinnedItemBackgroundColor
                            highlightedBackgroundColor = theme.pinnedItemHighlightedBackgroundColor
""", 1))


def profile_and_settings(edit):
    info = "submodules/TelegramUI/Components/PeerInfo/PeerInfoScreen/Sources/"

    # The ID in profiles, after the phone, the user name and the description.
    edit(info + "PeerInfoProfileItems.swift",
         ("""    var result: [(AnyHashable, [PeerInfoScreenItem])] = []
    for section in InfoSection.allCases {
""", """    if Fruitgram.isOn(.showProfileId), let peer = data.peer {
        let index = (items[.peerInfo]!.lastIndex(where: { $0 is PeerInfoScreenLabeledValueItem }) ?? -1) + 1
        items[.peerInfo]!.insert(fruitgramIdItem(peerId: peer.id, context: context, interaction: interaction), at: index)
    }

    var result: [(AnyHashable, [PeerInfoScreenItem])] = []
    for section in InfoSection.allCases {
""", 1))

    # Fruitgram on the main settings page.
    edit(info + "PeerInfoSettingsItems.swift",
         ("""    case myProfile
    case wallet
""", """    case myProfile
    case fruitgram
    case wallet
""", 1),
         ("""    items[.shortcuts]!.append(PeerInfoScreenDisclosureItem(id: 1, text: presentationData.strings.Settings_SavedMessages,""",
          """    items[.fruitgram] = fruitgramSettingsItems(interaction: interaction)

    items[.shortcuts]!.append(PeerInfoScreenDisclosureItem(id: 1, text: presentationData.strings.Settings_SavedMessages,""", 1),
         ("Your access to Telegram Premium will expire soon!", "Your access to Fruitgram Premium will expire soon!", 1))
    edit(info + "PeerInfoScreenSettingsActions.swift",
         ("        case .language:\n",
          """        case .fruitgram:
            push(fruitgramSettingsController(context: self.context))
        case .language:
""", 1))
    edit(info + "PeerInfoScreen.swift",
         ("""enum PeerInfoSettingsSection {
    case avatar
""", """enum PeerInfoSettingsSection {
    case fruitgram
    case avatar
""", 1),
         ("    var refreshMessageTagStatsDisposable: Disposable?\n",
          "    var refreshMessageTagStatsDisposable: Disposable?\n    var fruitgramDisposable: Disposable?\n", 1),
         ("        self.refreshMessageTagStatsDisposable?.dispose()\n",
          "        self.refreshMessageTagStatsDisposable?.dispose()\n        self.fruitgramDisposable?.dispose()\n", 1),
         ("""        self.refreshMessageTagStatsDisposable = context.engine.messages.refreshMessageTagStats(""",
          """        self.fruitgramDisposable = (Fruitgram.changed
        |> deliverOnMainQueue).startStrict(next: { [weak self] _ in
            guard let self, let (layout, navigationHeight) = self.validLayout else {
                return
            }
            self.containerLayoutUpdated(layout: layout, navigationHeight: navigationHeight, transition: .immediate)
        })

        self.refreshMessageTagStatsDisposable = context.engine.messages.refreshMessageTagStats(""", 1))

    # The user's own picture behind their name.
    edit(info + "PeerInfoHeaderNode.swift",
         ("    let backgroundCover = ComponentView<Empty>()\n",
          "    let backgroundCover = ComponentView<Empty>()\n    private var fruitgramCover: FruitgramProfileCoverView?\n", 1),
         ("        let backgroundCoverSubject: PeerInfoCoverComponent.Subject?\n",
          "        let hasFruitgramCover = (self.isSettings || self.isMyProfile) && FruitgramProfileCoverView.isAvailable\n"
          "        let backgroundCoverSubject: PeerInfoCoverComponent.Subject?\n", 1),
         ("""        } else {
            backgroundCoverSubject = nil
        }
""", """        } else {
            backgroundCoverSubject = nil
        }
        if hasFruitgramCover {
            hasBackground = true
        }
""", 1),
         ("UIColor = peer?.effectiveProfileColor != nil ? ",
          "UIColor = (peer?.effectiveProfileColor != nil || hasFruitgramCover) ? ", 3),
         ("""        } else {
            regularNavigationContentsSecondaryColor = presentationData.theme.list.itemSecondaryTextColor
""", """        } else if hasFruitgramCover {
            regularNavigationContentsSecondaryColor = UIColor(white: 1.0, alpha: 0.8)
            regularContentButtonBackgroundColor = UIColor(white: 0.0, alpha: 0.35)
            regularHeaderButtonBackgroundColor = UIColor(white: 0.0, alpha: 0.35)

            hasCoverColor = true
        } else {
            regularNavigationContentsSecondaryColor = presentationData.theme.list.itemSecondaryTextColor
""", 1),
         ("""        if let profileGiftsContext, let peer {
            let giftsCoverSize = self.giftsCover.update(
""", """        if hasFruitgramCover {
            let fruitgramCover: FruitgramProfileCoverView
            if let current = self.fruitgramCover {
                fruitgramCover = current
            } else {
                fruitgramCover = FruitgramProfileCoverView()
                self.fruitgramCover = fruitgramCover
            }
            self.backgroundBannerView.addSubview(fruitgramCover)
            let coverFrame = CGRect(origin: CGPoint(x: 0.0, y: bannerFrame.height - backgroundCoverSize.height), size: CGSize(width: bannerFrame.width, height: backgroundCoverSize.height))
            if additive {
                transition.updateFrameAdditive(view: fruitgramCover, frame: coverFrame)
            } else {
                transition.updateFrame(view: fruitgramCover, frame: coverFrame)
            }
            fruitgramCover.update(size: coverFrame.size, transition: transition)
        } else if let fruitgramCover = self.fruitgramCover {
            self.fruitgramCover = nil
            fruitgramCover.removeFromSuperview()
        }

        if let profileGiftsContext, let peer {
            let giftsCoverSize = self.giftsCover.update(
""", 1))

    # App icons and the preview of a chat on Fruitgram pages.
    themes = "submodules/SettingsUI/Sources/Themes/"
    edit(themes + "ThemeSettingsAppIconItem.swift",
         ("""                                default:
                                    name = icon.name
""", """                                default:
                                    name = fruitgramAppIconTitle(icon.name) ?? icon.name
""", 1))
    edit(themes + "ThemeSettingsChatPreviewItem.swift",
         ("""        if lhs.backgroundEmojiId != rhs.backgroundEmojiId {
            return false
        }
        return true
""", """        if lhs.backgroundEmojiId != rhs.backgroundEmojiId {
            return false
        }
        if lhs.isFruitgramDeleted != rhs.isFruitgramDeleted || lhs.isFruitgramEdited != rhs.isFruitgramEdited {
            return false
        }
        return true
""", 1),
         ("""    let nameColor: PeerColor
    let backgroundEmojiId: Int64?
}
""", """    let nameColor: PeerColor
    let backgroundEmojiId: Int64?
    var isFruitgramDeleted = false
    var isFruitgramEdited = false
}
""", 1),
         ("""                let message = EngineRawMessage(stableId: 1,""", """                var attributes: [EngineMessage.Attribute] = []
                if messageItem.reply != nil {
                    attributes.append(ReplyMessageAttribute(messageId: replyMessageId, threadMessageId: nil, quote: nil, isQuote: false, innerSubject: nil))
                }
                if messageItem.isFruitgramEdited {
                    attributes.append(EditedMessageAttribute(date: 66000, isHidden: false))
                }

                let message = EngineRawMessage(stableId: 1,""", 1),
         ("flags: messageItem.outgoing ? [] : [.Incoming], tags: [], globalTags: [], localTags: [],",
          "flags: messageItem.outgoing ? [] : [.Incoming], tags: [], globalTags: [], localTags: messageItem.isFruitgramDeleted ? [.FruitgramDeleted] : [],", 1),
         ("attributes: messageItem.reply != nil ? [ReplyMessageAttribute(messageId: replyMessageId, threadMessageId: nil, quote: nil, isQuote: false, innerSubject: nil)] : [], media: []",
          "attributes: attributes, media: []", 1))
    # Switches are wider since iOS 26: long titles went under them.
    edit("submodules/ItemListUI/Sources/Items/ItemListSwitchItem.swift",
         ("maximumNumberOfLines: item.maximumNumberOfLines, truncationType: .end, constrainedSize: CGSize(width: params.width - leftInset - params.rightInset - 64.0,",
          "maximumNumberOfLines: item.maximumNumberOfLines, truncationType: .end, constrainedSize: CGSize(width: params.width - leftInset - params.rightInset - 88.0,", 1))
    # The edit history: blocks with the same corners as on the other pages.
    edit("submodules/ItemListUI/Sources/Items/ItemListMultilineTextItem.swift",
         ("            let separatorHeight = UIScreenPixel\n",
          "            let separatorHeight = UIScreenPixel\n"
          "            let isGlass = (item.tag as? String) == \"glass\"\n"
          "            let verticalInset: CGFloat = isGlass ? 15.0 : 11.0\n", 1),
         ("height: titleLayout.size.height + 22.0)", "height: titleLayout.size.height + verticalInset * 2.0)", 2),
         ("bottom: hasBottomCorners) : nil", "bottom: hasBottomCorners, glass: isGlass) : nil", 1),
         ("CGPoint(x: leftInset, y: 11.0), size: titleLayout.size)", "CGPoint(x: leftInset, y: verticalInset), size: titleLayout.size)", 1))
    edit("submodules/SettingsUI/Sources/Data and Storage/WebBrowserItem.swift",
         ('?.imageName ?? "BlueIcon"', '?.imageName ?? "FruitgramIcon60x60"', 1))


def avatars(edit):
    source = "submodules/AvatarNode/Sources/"

    # Circles become squares with round corners.
    edit(source + "AvatarNode.swift",
         ("        private var parameters: AvatarNodeParameters?\n",
          "        private var parameters: AvatarNodeParameters?\n        private var fruitgramRounding = Fruitgram.avatarRounding\n", 1),
         ("            if updatedState != self.state || overrideImage != self.overrideImage || theme !== self.theme {\n",
          """            let fruitgramRounding = Fruitgram.avatarRounding
            let shapeChanged = self.fruitgramRounding != fruitgramRounding
            self.fruitgramRounding = fruitgramRounding
            if updatedState != self.state || overrideImage != self.overrideImage || theme !== self.theme || shapeChanged {
""", 2),
         ("""                        badgeView.update(content: .color(badgeColor))
                    }
                }
                if self.parameters == nil || self.parameters != parameters {
""", """                        badgeView.update(content: .color(badgeColor))
                    }
                }
                if self.parameters == nil || self.parameters != parameters || shapeChanged {
""", 2),
         ("                self.imageNode.cornerRadius = displayDimensions.height * 0.5\n",
          "                self.imageNode.cornerRadius = Fruitgram.avatarCornerRadius(displayDimensions)\n", 1),
         ("""                if case .round = parameters.clipStyle {
                    context.beginPath()
                    context.addEllipse(in: CGRect(x: 0.0, y: 0.0, width: bounds.size.width, height:
                        bounds.size.height))
                    context.clip()
""", """                if case .round = parameters.clipStyle {
                    context.beginPath()
                    context.addPath(Fruitgram.avatarPath(CGRect(x: 0.0, y: 0.0, width: bounds.size.width, height: bounds.size.height)))
                    context.clip()
""", 1),
         # No story rings when stories are off.
         ("""    public func setStoryStats(storyStats: StoryStats?, presentationParams: StoryPresentationParams, transition: ComponentTransition) {
""", """    public func setStoryStats(storyStats: StoryStats?, presentationParams: StoryPresentationParams, transition: ComponentTransition) {
        let storyStats = Fruitgram.isOn(.hideStories) ? nil : storyStats
""", 1),
         ("isRoundedRect: self.contentNode.clipStyle == .roundedRect || storyPresentationParams.forceRoundedRect",
          "isRoundedRect: self.contentNode.clipStyle == .roundedRect || storyPresentationParams.forceRoundedRect || (self.contentNode.clipStyle == .round && Fruitgram.avatarsLookSquare)", 1))
    edit(source + "PeerAvatar.swift",
         ("""                                if displayDimensions.width != 60.0 {
                                    context.addEllipse(in: CGRect(origin: CGPoint(), size: displayDimensions).insetBy(dx: inset, dy: inset))
""", """                                if displayDimensions.width != 60.0 || Fruitgram.avatarRounding < 100 {
                                    context.addPath(Fruitgram.avatarPath(CGRect(origin: CGPoint(), size: displayDimensions).insetBy(dx: inset, dy: inset)))
""", 1),
         ("                                if displayDimensions.width == 60.0 {\n",
          "                                if displayDimensions.width == 60.0 && Fruitgram.avatarRounding >= 100 {\n", 1),
         ("context.fillEllipse(in: CGRect(origin: CGPoint(), size: displayDimensions).insetBy(dx: inset, dy: inset))\n",
          "context.addPath(Fruitgram.avatarPath(CGRect(origin: CGPoint(), size: displayDimensions).insetBy(dx: inset, dy: inset)))\n"
          "                            context.fillPath()\n", 3),
         ("""        context.addEllipse(in: CGRect(x: 0.0, y: 0.0, width: size.width, height:
            size.height))
        context.clip()
""", """        context.addPath(Fruitgram.avatarPath(CGRect(x: 0.0, y: 0.0, width: size.width, height: size.height)))
        context.clip()
""", 1))


    # The avatar in the header of a chat sits in a round button: a square one
    # would stick out of it.
    edit("submodules/TelegramUI/Components/Chat/ChatAvatarNavigationNode/Sources/ChatAvatarNavigationNode.swift",
         ("        self.avatarNode.setPeer(context: context, theme: theme, peer: peer, authorOfMessage: authorOfMessage, overrideImage: overrideImage, emptyColor: emptyColor, clipStyle: clipStyle, synchronousLoad: synchronousLoad, displayDimensions: displayDimensions, storeUnrounded: storeUnrounded)\n",
          "        self.avatarNode.setPeer(context: context, theme: theme, peer: peer, authorOfMessage: authorOfMessage, overrideImage: overrideImage, emptyColor: emptyColor, clipStyle: clipStyle, synchronousLoad: synchronousLoad, displayDimensions: displayDimensions, storeUnrounded: storeUnrounded)\n"
          "        self.avatarNode.contentNode.layer.cornerRadius = clipStyle == .round ? self.avatarNode.bounds.height * 0.5 : 0.0\n"
          "        self.avatarNode.contentNode.layer.masksToBounds = clipStyle == .round\n", 1))


def texts(edit):
    data = "submodules/TelegramPresentationData/Sources/"

    # The name of the app in every language. The user name of the channel with
    # tips stays, it is needed to open the channel.
    edit(data + "PresentationData.swift",
         ("""                dict["\\(key)_any"] = other
        }
    }
    return dict
}
""", """                dict["\\(key)_any"] = other
        }
    }
    return fruitgramRenamed(dict)
}

/// The app never calls itself by the name of the original.
func fruitgramRenamed(_ dict: [String: String]) -> [String: String] {
    var result = dict.mapValues { value -> String in
        // A few headers are written in capital letters.
        return Fruitgram.renamed(value).replacingOccurrences(of: "TELEGRAM", with: "FRUITGRAM")
    }
    result["Settings.TipsUsername"] = dict["Settings.TipsUsername"]
    return result
}
""", 1),
         ("let nameDisplayOrder = contactSettings.nameDisplayOrder\n",
          "let nameDisplayOrder = contactSettings.nameDisplayOrder\n        Fruitgram.setLanguage(stringsValue.baseLanguageCode)\n", 2))
    edit(data + "DefaultPresentationStrings.swift",
         ('dict: NSDictionary(contentsOf: URL(fileURLWithPath: getAppBundle().path(forResource: "Localizable", ofType: "strings", inDirectory: nil, forLocalization: "en")!)) as! [String : String])',
          'dict: fruitgramRenamed(NSDictionary(contentsOf: URL(fileURLWithPath: getAppBundle().path(forResource: "Localizable", ofType: "strings", inDirectory: nil, forLocalization: "en")!)) as! [String : String]))', 1))

    # Texts written in the code.
    premium = ("[Telegram Premium]()", "[Fruitgram Premium]()", 1)
    edit("submodules/TelegramUI/Components/PeerInfo/PeerCopyProtectionInfoScreen/Sources/PeerCopyProtectionInfoScreen.swift", premium)
    edit("submodules/TelegramUI/Sources/Chat/ChatMessageActionOptions.swift", premium)
    # The photo album, and the letter to the support about problems with a login.
    edit("submodules/TelegramUI/Sources/StoreDownloadedMedia.swift",
         ('let albumName = "Telegram"', 'let albumName = "Fruitgram"', 1))
    edit("submodules/AuthorizationUI/Sources/AuthorizationSequenceController.swift",
         ('emailBody.append("Telegram: \\(appVersion)\\n")', 'emailBody.append("Fruitgram: \\(appVersion)\\n")', 1))


def application(edit):
    ui = "submodules/TelegramUI/Sources/"

    edit(ui + "AppDelegate.swift",
         # Streamer mode.
         ("        self.nativeWindow = window\n",
          "        self.nativeWindow = window\n        FruitgramStreamerMode.attach(to: hostView.containerView)\n", 1),
         # Own icons. Another app cannot change them, so none inside LiveContainer.
         ("""        }, getAvailableAlternateIcons: {
            if #available(iOS 10.3, *) {
                var icons = [
                    PresentationAppIcon(name: "BlueIcon", imageName: "BlueIcon", isDefault: buildConfig.isAppStoreBuild),
                    PresentationAppIcon(name: "New2", imageName: "New2"),
                    PresentationAppIcon(name: "New1", imageName: "New1"),
                    PresentationAppIcon(name: "BlackIcon", imageName: "BlackIcon"),
                    PresentationAppIcon(name: "BlueClassicIcon", imageName: "BlueClassicIcon"),
                    PresentationAppIcon(name: "BlackClassicIcon", imageName: "BlackClassicIcon"),
                    PresentationAppIcon(name: "BlueFilledIcon", imageName: "BlueFilledIcon"),
                    PresentationAppIcon(name: "BlackFilledIcon", imageName: "BlackFilledIcon")
                ]
                if buildConfig.isInternalBuild {
                    icons.append(PresentationAppIcon(name: "WhiteFilledIcon", imageName: "WhiteFilledIcon"))
                }

                icons.append(PresentationAppIcon(name: "Premium", imageName: "Premium", isPremium: true))
                icons.append(PresentationAppIcon(name: "PremiumTurbo", imageName: "PremiumTurbo", isPremium: true))
                icons.append(PresentationAppIcon(name: "PremiumBlack", imageName: "PremiumBlack", isPremium: true))

                return icons
            } else {
                return []
            }
""", """        }, getAvailableAlternateIcons: {
            return fruitgramAppIcons()
""", 1))

    # Who is blocked, for the filter.
    edit(ui + "ApplicationContext.swift",
         ("        self.rootController = TelegramRootController(context: context)\n",
          "        self.rootController = TelegramRootController(context: context)\n"
          "        let _ = Fruitgram.refreshBlocked(account: context.account).startStandalone()\n", 1),
         # Chats waited for the phone contacts and did not open at all until the
         # question about access to them was answered. A sideloaded app may never
         # get to ask it.
         ("""        self.context.sharedContext.deviceContactPhoneNumbers.set(optionalImportableContacts
        |> map { contacts in
            return Set(contacts.keys.map { cleanPhoneNumber($0.rawValue) })
        })
""", """        self.context.sharedContext.deviceContactPhoneNumbers.set(Signal<Set<String>, NoError>.single(Set())
        |> then(optionalImportableContacts
        |> map { contacts -> Set<String> in
            return Set(contacts.keys.map { cleanPhoneNumber($0.rawValue) })
        }))
""", 1))
