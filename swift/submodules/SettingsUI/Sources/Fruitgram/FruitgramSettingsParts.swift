import Foundation
import UIKit
import PhotosUI
import Display
import AsyncDisplayKit
import SwiftSignalKit
import TelegramCore
import TelegramPresentationData
import ItemListUI
import AccountContext

// MARK: - Fruit badge

let fruitgramFruits: [(emoji: String, russian: String, english: String)] = [
    ("🍊", "Апельсин", "Orange"),
    ("🍎", "Яблоко", "Apple"),
    ("🍓", "Клубника", "Strawberry"),
    ("🍇", "Виноград", "Grapes"),
    ("🍉", "Арбуз", "Watermelon"),
    ("🍍", "Ананас", "Pineapple"),
    ("🥝", "Киви", "Kiwi"),
    ("🍒", "Вишня", "Cherries"),
    ("🍑", "Персик", "Peach"),
    ("🍋", "Лимон", "Lemon"),
    ("🥭", "Манго", "Mango"),
    ("🍌", "Банан", "Banana")
]

/// The fruit at the end of the name, if there is one.
func fruitgramCurrentFruit(_ peer: EnginePeer?) -> String? {
    guard case let .user(user) = peer else {
        return nil
    }
    let name = [user.firstName ?? "", user.lastName ?? ""].joined(separator: " ").trimmingCharacters(in: .whitespaces)
    return fruitgramFruits.first(where: { name.hasSuffix($0.emoji) })?.emoji
}

private func withoutFruit(_ name: String) -> String {
    var name = name.trimmingCharacters(in: .whitespaces)
    while let fruit = fruitgramFruits.first(where: { name.hasSuffix($0.emoji) }) {
        name = String(name.dropLast(fruit.emoji.count)).trimmingCharacters(in: .whitespaces)
    }
    return name
}

/// The name with the fruit at its end, or without any for nil. Nothing when no
/// first name would be left.
func fruitgramName(firstName: String, lastName: String, fruit: String?) -> (first: String, last: String)? {
    var first = withoutFruit(firstName)
    var last = withoutFruit(lastName)
    if first.isEmpty {
        return nil
    }
    if let fruit {
        if last.isEmpty {
            first += " " + fruit
        } else {
            last += " " + fruit
        }
    }
    return (first, last)
}

// MARK: - Choosing a picture

/// The system picker: works without access to the photo library.
final class FruitgramImagePicker: NSObject, PHPickerViewControllerDelegate {
    private static var current: FruitgramImagePicker?

    private let completion: (UIImage?) -> Void

    private init(completion: @escaping (UIImage?) -> Void) {
        self.completion = completion
    }

    /// Calls the completion with nil when the picture cannot be read, and does
    /// not call it at all when nothing was chosen.
    static func present(context: AccountContext, completion: @escaping (UIImage?) -> Void) {
        var configuration = PHPickerConfiguration()
        configuration.filter = .images
        configuration.selectionLimit = 1

        let delegate = FruitgramImagePicker(completion: completion)
        self.current = delegate
        let picker = PHPickerViewController(configuration: configuration)
        picker.delegate = delegate
        context.sharedContext.mainWindow?.presentNative(picker)
    }

    func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
        picker.dismiss(animated: true, completion: nil)
        guard let provider = results.first?.itemProvider else {
            FruitgramImagePicker.current = nil
            return
        }
        let completion = self.completion
        let finish: (UIImage?) -> Void = { image in
            Queue.mainQueue().async {
                completion(image)
                FruitgramImagePicker.current = nil
            }
        }
        guard provider.canLoadObject(ofClass: UIImage.self) else {
            finish(nil)
            return
        }
        provider.loadObject(ofClass: UIImage.self, completionHandler: { object, _ in
            finish(object as? UIImage)
        })
    }
}

// MARK: - Logo

/// A picture with a title and a text in the middle, without a plate behind it.
final class FruitgramLogoItem: ListViewItem, ItemListItem {
    let theme: PresentationTheme
    let image: UIImage?
    let title: String
    let text: String
    let requestsNoInset: Bool
    let sectionId: ItemListSectionId

    init(theme: PresentationTheme, image: UIImage?, title: String, text: String, isAttached: Bool, sectionId: ItemListSectionId) {
        self.theme = theme
        self.image = image
        self.title = title
        self.text = text
        self.requestsNoInset = isAttached
        self.sectionId = sectionId
    }

    func nodeConfiguredForParams(async: @escaping (@escaping () -> Void) -> Void, params: ListViewItemLayoutParams, synchronousLoads: Bool, neighbors: ListViewItemNeighbors, completion: @escaping (ListViewItemNode, @escaping () -> (Signal<Void, NoError>?, (ListViewItemApply) -> Void)) -> Void) {
        async {
            let node = FruitgramLogoItemNode()
            let (layout, apply) = node.asyncLayout()(self, params, itemListNeighbors(item: self, topFacet: neighbors.previous?.base(ItemListNeighborFacet.self), bottomFacet: neighbors.next?.base(ItemListNeighborFacet.self)))

            node.contentSize = layout.contentSize
            node.insets = layout.insets

            Queue.mainQueue().async {
                completion(node, {
                    return (nil, { _ in apply() })
                })
            }
        }
    }

    func updateNode(async: @escaping (@escaping () -> Void) -> Void, node: @escaping () -> ListViewItemNode, params: ListViewItemLayoutParams, neighbors: ListViewItemNeighbors, animation: ListViewItemUpdateAnimation, completion: @escaping (ListViewItemNodeLayout, @escaping (ListViewItemApply) -> Void) -> Void) {
        Queue.mainQueue().async {
            guard let nodeValue = node() as? FruitgramLogoItemNode else {
                assertionFailure()
                return
            }
            let makeLayout = nodeValue.asyncLayout()
            async {
                let (layout, apply) = makeLayout(self, params, itemListNeighbors(item: self, topFacet: neighbors.previous?.base(ItemListNeighborFacet.self), bottomFacet: neighbors.next?.base(ItemListNeighborFacet.self)))
                Queue.mainQueue().async {
                    completion(layout, { _ in
                        apply()
                    })
                }
            }
        }
    }
}

private final class FruitgramLogoItemNode: ListViewItemNode {
    private let imageNode: ASImageNode
    private let titleNode: TextNode
    private let textNode: TextNode

    init() {
        self.imageNode = ASImageNode()
        self.imageNode.displaysAsynchronously = false
        self.imageNode.displayWithoutProcessing = true
        self.titleNode = TextNode()
        self.titleNode.isUserInteractionEnabled = false
        self.textNode = TextNode()
        self.textNode.isUserInteractionEnabled = false

        super.init(layerBacked: false)

        self.addSubnode(self.imageNode)
        self.addSubnode(self.titleNode)
        self.addSubnode(self.textNode)
    }

    func asyncLayout() -> (_ item: FruitgramLogoItem, _ params: ListViewItemLayoutParams, _ neighbors: ItemListNeighbors) -> (ListViewItemNodeLayout, () -> Void) {
        let makeTitleLayout = TextNode.asyncLayout(self.titleNode)
        let makeTextLayout = TextNode.asyncLayout(self.textNode)

        return { [weak self] item, params, neighbors in
            let availableWidth = params.width - params.leftInset - params.rightInset
            let textSize = CGSize(width: availableWidth - 48.0, height: CGFloat.greatestFiniteMagnitude)

            let titleString = NSAttributedString(string: item.title, font: Font.bold(item.text.isEmpty ? 17.0 : 22.0), textColor: item.theme.list.itemPrimaryTextColor)
            let (titleLayout, titleApply) = makeTitleLayout(TextNodeLayoutArguments(attributedString: titleString, backgroundColor: nil, maximumNumberOfLines: 1, truncationType: .end, constrainedSize: textSize, alignment: .center, lineSpacing: 0.0, cutout: nil, insets: UIEdgeInsets()))

            let textString = NSAttributedString(string: item.text, font: Font.regular(15.0), textColor: item.theme.list.freeTextColor)
            let (textLayout, textApply) = makeTextLayout(TextNodeLayoutArguments(attributedString: textString, backgroundColor: nil, maximumNumberOfLines: 0, truncationType: .end, constrainedSize: textSize, alignment: .center, lineSpacing: 0.15, cutout: nil, insets: UIEdgeInsets()))

            var imageSize = CGSize()
            if let image = item.image {
                imageSize = image.size.aspectFitted(CGSize(width: 110.0, height: 110.0))
            }

            var height: CGFloat = 8.0
            let imageOriginY = height
            if imageSize.height > 0.0 {
                height += imageSize.height + 12.0
            }
            let titleOriginY = height
            height += titleLayout.size.height
            var textOriginY = height
            if !item.text.isEmpty {
                textOriginY += 6.0
                height += 6.0 + textLayout.size.height
            }
            height += 10.0

            let layout = ListViewItemNodeLayout(contentSize: CGSize(width: params.width, height: height), insets: itemListNeighborsGroupedInsets(neighbors, params))

            return (layout, {
                guard let self else {
                    return
                }
                let middle = params.leftInset + availableWidth / 2.0

                self.imageNode.image = item.image
                self.imageNode.frame = CGRect(origin: CGPoint(x: floorToScreenPixels(middle - imageSize.width / 2.0), y: imageOriginY), size: imageSize)

                let _ = titleApply()
                self.titleNode.frame = CGRect(origin: CGPoint(x: floorToScreenPixels(middle - titleLayout.size.width / 2.0), y: titleOriginY), size: titleLayout.size)

                let _ = textApply()
                self.textNode.frame = CGRect(origin: CGPoint(x: floorToScreenPixels(middle - textLayout.size.width / 2.0), y: textOriginY), size: textLayout.size)
            })
        }
    }

    override func animateInsertion(_ currentTimestamp: Double, duration: Double, options: ListViewItemAnimationOptions) {
        self.layer.animateAlpha(from: 0.0, to: 1.0, duration: 0.4)
    }

    override func animateRemoved(_ currentTimestamp: Double, duration: Double) {
        self.layer.animateAlpha(from: 1.0, to: 0.0, duration: 0.15, removeOnCompletion: false)
    }
}
