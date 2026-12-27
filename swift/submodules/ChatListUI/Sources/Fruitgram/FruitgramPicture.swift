import Foundation
import UIKit
import Display
import SwiftSignalKit
import TelegramCore

/// Pictures the user puts behind the chat list and behind their own profile.
/// They never leave this phone.
public enum FruitgramPicture: String {
    case chatList
    case profile

    /// What is already read from the disk; "no picture" is remembered too.
    private static let loaded = Atomic<[String: UIImage?]>(value: [:])

    /// `Fruitgram.changed` sends this key after a new picture is set or removed.
    public var changeKey: String {
        return "picture." + self.rawValue
    }

    private var file: URL? {
        guard let folder = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else {
            return nil
        }
        return folder.appendingPathComponent("fruitgram-\(self.rawValue).jpg")
    }

    public var image: UIImage? {
        if let known = FruitgramPicture.loaded.with({ $0[self.rawValue] }) {
            return known
        }
        var image: UIImage?
        if let file = self.file, let data = try? Data(contentsOf: file) {
            image = UIImage(data: data)
        }
        self.remember(image)
        return image
    }

    public var isSet: Bool {
        return self.image != nil
    }

    private func remember(_ image: UIImage?) {
        let _ = FruitgramPicture.loaded.modify { current in
            var current = current
            current.updateValue(image, forKey: self.rawValue)
            return current
        }
    }

    /// Saves the picture no larger than the screen needs. Returns false when it cannot be saved.
    public func set(_ image: UIImage) -> Bool {
        let pixelSize = CGSize(width: image.size.width * image.scale, height: image.size.height * image.scale)
        let fittedSize = pixelSize.width > 1800.0 || pixelSize.height > 1800.0 ? pixelSize.aspectFitted(CGSize(width: 1800.0, height: 1800.0)) : pixelSize
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1.0
        format.opaque = true
        let result = UIGraphicsImageRenderer(size: fittedSize, format: format).image { _ in
            image.draw(in: CGRect(origin: CGPoint(), size: fittedSize))
        }
        guard let file = self.file, let data = result.jpegData(compressionQuality: 0.9) else {
            return false
        }
        try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true, attributes: nil)
        do {
            try data.write(to: file, options: .atomic)
        } catch {
            return false
        }
        self.remember(result)
        Fruitgram.notifyChanged(self.changeKey)
        return true
    }

    public func remove() {
        if let file = self.file {
            try? FileManager.default.removeItem(at: file)
        }
        self.remember(nil)
        Fruitgram.notifyChanged(self.changeKey)
    }
}
