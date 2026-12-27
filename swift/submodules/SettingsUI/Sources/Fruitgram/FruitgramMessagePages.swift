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
import LocalizedPeerData

/// Pages opened from the menu of a message: its earlier versions and its details.

private enum FruitgramMessageRow: Equatable {
    case header(String)
    case text(String)
    case value(title: String, value: String)
    case hint(String)
}

private struct FruitgramMessageEntry: ItemListNodeEntry {
    let index: Int
    let section: ItemListSectionId
    let row: FruitgramMessageRow

    var stableId: Int {
        return self.index
    }

    static func <(lhs: FruitgramMessageEntry, rhs: FruitgramMessageEntry) -> Bool {
        return lhs.index < rhs.index
    }

    func item(presentationData: ItemListPresentationData, arguments: Any) -> ListViewItem {
        let copy = arguments as! (String) -> Void
        switch self.row {
        case let .header(text):
            return ItemListSectionHeaderItem(presentationData: presentationData, text: text, sectionId: self.section)
        case let .text(text):
            return ItemListMultilineTextItem(presentationData: presentationData, text: text, enabledEntityTypes: [], sectionId: self.section, style: .blocks, action: {
                copy(text)
            }, tag: "glass")
        case let .value(title, value):
            return ItemListDisclosureItem(presentationData: presentationData, systemStyle: .glass, title: title, label: value, sectionId: self.section, style: .blocks, disclosureStyle: .none, action: {
                copy(value)
            })
        case let .hint(text):
            return ItemListTextItem(presentationData: presentationData, text: .plain(text), sectionId: self.section)
        }
    }
}

private func fruitgramDate(_ timestamp: Int32, seconds: Bool) -> String {
    let formatter = DateFormatter()
    formatter.dateFormat = seconds ? "dd.MM.yyyy HH:mm:ss" : "dd.MM.yyyy HH:mm"
    return formatter.string(from: Date(timeIntervalSince1970: Double(timestamp)))
}

private func fruitgramMessageController(context: AccountContext, title: String, blocks: [[FruitgramMessageRow]]) -> ViewController {
    var entries: [FruitgramMessageEntry] = []
    for (section, rows) in blocks.enumerated() {
        for row in rows {
            entries.append(FruitgramMessageEntry(index: entries.count, section: ItemListSectionId(section), row: row))
        }
    }

    var copyImpl: ((String) -> Void)?
    let copy: (String) -> Void = { text in
        copyImpl?(text)
    }

    let signal = context.sharedContext.presentationData
    |> deliverOnMainQueue
    |> map { presentationData -> (ItemListControllerState, (ItemListNodeState, Any)) in
        let controllerState = ItemListControllerState(presentationData: ItemListPresentationData(presentationData), title: .text(title), leftNavigationButton: nil, rightNavigationButton: nil, backNavigationButton: ItemListBackButton(title: presentationData.strings.Common_Back))
        let listState = ItemListNodeState(presentationData: ItemListPresentationData(presentationData), entries: entries, style: .blocks, animateChanges: false)
        return (controllerState, (listState, copy))
    }

    let controller = ItemListController(context: context, state: signal)
    copyImpl = { [weak controller] text in
        UIPasteboard.general.string = text
        let presentationData = context.sharedContext.currentPresentationData.with { $0 }
        controller?.present(UndoOverlayController(presentationData: presentationData, content: .copy(text: Fruitgram.text("Скопировано", "Copied")), elevatedLayout: false, action: { _ in
            return false
        }), in: .current)
    }
    return controller
}

/// Every version of an edited message, the current one first.
public func fruitgramEditHistoryController(context: AccountContext, message: EngineRawMessage) -> ViewController {
    var blocks: [[FruitgramMessageRow]] = [
        [.header(Fruitgram.text("Сейчас", "Now").uppercased()), .text(message.text)]
    ]
    for version in message.fruitgramEdits.reversed() {
        blocks.append([.header(fruitgramDate(version.date, seconds: false)), .text(version.text)])
    }
    blocks.append([.hint(Fruitgram.text(
        "Нажмите на текст, чтобы скопировать его. Старые версии хранятся только на этом телефоне.",
        "Tap a text to copy it. Old versions are kept only on this phone."))])
    return fruitgramMessageController(context: context, title: Fruitgram.text("История правок", "Edit history"), blocks: blocks)
}

public func fruitgramMessageDetailsController(context: AccountContext, message: EngineRawMessage) -> ViewController {
    let t = Fruitgram.text

    var ids: [FruitgramMessageRow] = [
        .value(title: t("ID сообщения", "Message ID"), value: "\(message.id.id)"),
        .value(title: t("ID чата", "Chat ID"), value: Fruitgram.formattedId(message.id.peerId))
    ]
    if let groupingKey = message.groupingKey {
        ids.append(.value(title: t("ID альбома", "Album ID"), value: "\(groupingKey)"))
    }

    var sender: [FruitgramMessageRow] = []
    if let author = message.author {
        sender.append(.value(title: t("Отправитель", "Sender"), value: EnginePeer(author).compactDisplayTitle))
        sender.append(.value(title: t("ID отправителя", "Sender ID"), value: Fruitgram.formattedId(author.id)))
    }

    var dates: [FruitgramMessageRow] = [
        .value(title: t("Отправлено", "Sent"), value: fruitgramDate(message.timestamp, seconds: true))
    ]
    if let editedTime = message.editedTime, editedTime != 0 {
        dates.append(.value(title: t("Изменено", "Edited"), value: fruitgramDate(editedTime, seconds: true)))
    }
    if let forwardInfo = message.forwardInfo {
        dates.append(.value(title: t("Оригинал от", "Original from"), value: fruitgramDate(forwardInfo.date, seconds: true)))
    }

    var last: [FruitgramMessageRow] = []
    if message.isFruitgramDeleted {
        last.append(.value(title: "🗑", value: t("Удалено собеседником", "Deleted by the other side")))
    }
    last.append(.hint(t("Нажмите на строку, чтобы скопировать.", "Tap a line to copy it.")))

    return fruitgramMessageController(context: context, title: t("Детали", "Details"), blocks: [ids, sender, dates, last].filter({ !$0.isEmpty }))
}
