#if os(macOS)
import AppKit
import ImageIO
import XCTest
@testable import Argentic

final class ImageClipboardTests: XCTestCase {
    @MainActor
    func testCopyUsesFullResolutionRegardlessOfDisplayScaling() throws {
        let pasteboard = NSPasteboard.withUniqueName()
        defer { pasteboard.releaseGlobally() }
        let model = FractalModel(defaults: nil)
        let bitmap = try XCTUnwrap(CGContext(data: nil, width: 48, height: 32, bitsPerComponent: 8,
            bytesPerRow: 48 * 4, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        bitmap.setFillColor(CGColor(red: 0.25, green: 0.5, blue: 0.75, alpha: 1))
        bitmap.fill(CGRect(x: 0, y: 0, width: 48, height: 32))
        model.image = try XCTUnwrap(bitmap.makeImage())
        for mode in ImageDisplayMode.allCases {
            model.imageDisplayMode = mode
            XCTAssertTrue(model.copyImage(to: pasteboard))
            for type in [NSPasteboard.PasteboardType.png, .tiff] {
                let data = try XCTUnwrap(pasteboard.data(forType: type))
                let source = try XCTUnwrap(CGImageSourceCreateWithData(data as CFData, nil))
                let image = try XCTUnwrap(CGImageSourceCreateImageAtIndex(source, 0, nil))
                XCTAssertEqual(image.width, 48)
                XCTAssertEqual(image.height, 32)
            }
        }
    }

    @MainActor
    func testCopyWithoutImageDoesNotClearExistingClipboardContents() {
        let pasteboard = NSPasteboard.withUniqueName()
        defer { pasteboard.releaseGlobally() }
        pasteboard.setString("Keep this clipboard content", forType: .string)
        let model = FractalModel(defaults: nil)
        XCTAssertFalse(model.copyImage(to: pasteboard))
        XCTAssertFalse(model.copyThumbnail(to: pasteboard))
        XCTAssertEqual(pasteboard.string(forType: .string), "Keep this clipboard content")
    }

    @MainActor
    func testCopyThumbnailPreservesProportionsAndUsesSelectedSize() throws {
        let pasteboard = NSPasteboard.withUniqueName()
        defer { pasteboard.releaseGlobally() }
        let model = FractalModel(defaults: nil)
        for (width, height) in [(400, 200), (40, 80), (1, 2000)] {
            let bitmap = try XCTUnwrap(CGContext(data: nil, width: width, height: height, bitsPerComponent: 8,
                bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
            bitmap.setFillColor(CGColor(red: 0.25, green: 0.5, blue: 0.75, alpha: 1))
            bitmap.fill(CGRect(x: 0, y: 0, width: width, height: height))
            let original = try XCTUnwrap(bitmap.makeImage())
            model.image = original
            let expectedColor = try XCTUnwrap(NSBitmapImageRep(cgImage: original).colorAt(x: width / 2, y: height / 2))
            for size in ThumbnailSize.allCases {
                model.thumbnailSize = size
                XCTAssertTrue(model.copyThumbnail(to: pasteboard))
                let scale = Double(size.rawValue) / Double(max(width, height))
                for type in [NSPasteboard.PasteboardType.png, .tiff] {
                    let data = try XCTUnwrap(pasteboard.data(forType: type))
                    let source = try XCTUnwrap(CGImageSourceCreateWithData(data as CFData, nil))
                    let image = try XCTUnwrap(CGImageSourceCreateImageAtIndex(source, 0, nil))
                    XCTAssertEqual(image.width, max(1, Int((Double(width) * scale).rounded())))
                    XCTAssertEqual(image.height, max(1, Int((Double(height) * scale).rounded())))
                    let color = try XCTUnwrap(NSBitmapImageRep(cgImage: image).colorAt(x: image.width / 2, y: image.height / 2))
                    XCTAssertEqual(color.redComponent, expectedColor.redComponent, accuracy: 0.02)
                    XCTAssertEqual(color.greenComponent, expectedColor.greenComponent, accuracy: 0.02)
                    XCTAssertEqual(color.blueComponent, expectedColor.blueComponent, accuracy: 0.02)
                }
            }
        }
    }

    @MainActor
    func testEditMenuContainsImageCommandsAndThumbnailSize() throws {
        let edit = try XCTUnwrap(NSApp.mainMenu?.items.first { $0.title == "Edit" }?.submenu)
        let actions = edit.items.filter { !$0.isSeparatorItem }
        XCTAssertEqual(actions.map(\.title), ["Copy Image", "Copy Thumbnail", "Thumbnail Size"])
        let copy = try XCTUnwrap(actions.first)
        XCTAssertEqual(copy.keyEquivalent, "c")
        XCTAssertTrue(copy.keyEquivalentModifierMask.contains(.command))
        let sizes = try XCTUnwrap(actions.last?.submenu)
        XCTAssertEqual(sizes.items.count, 4)
    }

    @MainActor
    func testNoEmptyFormatMenuIsCreated() throws {
        let menu = try XCTUnwrap(NSApp.mainMenu)
        XCTAssertFalse(menu.items.contains { $0.title == "Format" })
    }

    @MainActor
    func testSystemTextItemsAreRemovedWhenMenuBeginsTracking() throws {
        let edit = try XCTUnwrap(NSApp.mainMenu?.items.first { $0.title == "Edit" }?.submenu)
        edit.addItem(NSMenuItem(title: "Writing Tools", action: nil, keyEquivalent: ""))
        edit.addItem(.separator())
        edit.addItem(NSMenuItem(title: "Emoji & Symbols", action: nil, keyEquivalent: ""))
        NotificationCenter.default.post(name: NSMenu.didBeginTrackingNotification, object: edit)
        XCTAssertEqual(edit.items.map(\.title), ["Copy Image", "Copy Thumbnail", "Thumbnail Size"], "The real launch-installed observer must remove late system additions")
    }

    @MainActor
    func testEditMenuContainsOnlyImageCommandsWhileOpen() throws {
        let edit = try XCTUnwrap(NSApp.mainMenu?.items.first { $0.title == "Edit" }?.submenu)
        for _ in 0..<2 {
            var titles: [String] = []
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                titles = edit.items.filter { !$0.isHidden }.map(\.title)
                edit.cancelTracking()
            }
            edit.popUp(positioning: nil, at: NSPoint(x: 100, y: 100), in: nil)
            XCTAssertEqual(titles, ["Copy Image", "Copy Thumbnail", "Thumbnail Size"])
        }
    }

    @MainActor
    func testEditMenuPolicyDoesNotModifyOtherMenus() {
        let main = NSMenu()
        let file = NSMenu()
        file.addItem(NSMenuItem(title: "Open", action: nil, keyEquivalent: "o"))
        let fileItem = NSMenuItem(title: "File", action: nil, keyEquivalent: "")
        fileItem.submenu = file
        main.addItem(fileItem)
        let edit = NSMenu()
        edit.addItem(NSMenuItem(title: "Copy Image", action: nil, keyEquivalent: "c"))
        edit.addItem(NSMenuItem(title: "Copy Thumbnail", action: nil, keyEquivalent: ""))
        edit.addItem(NSMenuItem(title: "Thumbnail Size", action: nil, keyEquivalent: ""))
        edit.addItem(NSMenuItem(title: "Cut", action: nil, keyEquivalent: "x"))
        let editItem = NSMenuItem(title: "Edit", action: nil, keyEquivalent: "")
        editItem.submenu = edit
        main.addItem(editItem)
        ImageEditMenuPolicy.keepOnlyCopyImage(in: main)
        XCTAssertEqual(edit.items.map(\.title), ["Copy Image", "Copy Thumbnail", "Thumbnail Size"])
        XCTAssertEqual(file.items.map(\.title), ["Open"])
    }
}
#endif
