import SwiftUI
import ImageIO
import UniformTypeIdentifiers
#if os(macOS)
import AppKit
#else
import UIKit
#endif

extension FractalModel {
    private func thumbnail() -> (CGImage, Data)? {
        guard let image else { return nil }
        let scale = Double(thumbnailSize.rawValue) / Double(max(image.width, image.height))
        let width = max(1, Int((Double(image.width) * scale).rounded()))
        let height = max(1, Int((Double(image.height) * scale).rounded()))
        let colorSpace = image.colorSpace.flatMap { $0.model == .rgb ? $0 : nil } ?? CGColorSpaceCreateDeviceRGB()
        guard let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8,
                                      bytesPerRow: 0, space: colorSpace,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else {
            message = "Could not create the thumbnail."
            return nil
        }
        context.interpolationQuality = .high
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        guard let resized = context.makeImage() else {
            message = "Could not create the thumbnail."
            return nil
        }
        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil) else {
            message = "Could not encode the thumbnail for copying."
            return nil
        }
        CGImageDestinationAddImage(destination, resized, nil)
        guard CGImageDestinationFinalize(destination) else {
            message = "Could not encode the thumbnail for copying."
            return nil
        }
        return (resized, data as Data)
    }

    #if os(macOS)
    @discardableResult
    func copyImage(to pasteboard: NSPasteboard = .general) -> Bool {
        guard let image else { return false }
        guard let png = imageData(as: .png) else {
            message = "Could not encode the image for copying."
            return false
        }
        return copyImage(image, png: png, to: pasteboard)
    }

    @discardableResult
    func copyThumbnail(to pasteboard: NSPasteboard = .general) -> Bool {
        guard let (image, png) = thumbnail() else { return false }
        return copyImage(image, png: png, to: pasteboard)
    }

    private func copyImage(_ image: CGImage, png: Data, to pasteboard: NSPasteboard) -> Bool {
        let item = NSPasteboardItem()
        guard item.setData(png, forType: .png) else {
            message = "Could not prepare the image for the clipboard."
            return false
        }
        // TIFF supports apps expecting the traditional macOS image type.
        if let tiff = NSBitmapImageRep(cgImage: image).representation(using: .tiff, properties: [:]) {
            item.setData(tiff, forType: .tiff)
        }
        pasteboard.clearContents()
        guard pasteboard.writeObjects([item]) else {
            message = "Could not copy the image to the clipboard."
            return false
        }
        return true
    }
    #else
    @discardableResult
    func copyImage() -> Bool {
        guard image != nil else { return false }
        guard let png = imageData(as: .png) else {
            message = "Could not encode the image for copying."
            return false
        }
        UIPasteboard.general.setItems([[UTType.png.identifier: png]])
        return true
    }

    @discardableResult
    func copyThumbnail() -> Bool {
        guard let (_, png) = thumbnail() else { return false }
        UIPasteboard.general.setItems([[UTType.png.identifier: png]])
        return true
    }
    #endif
}
