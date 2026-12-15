#if os(macOS)
import AppKit
import XCTest
@testable import Argentic

final class MetalShortcutTests: XCTestCase {
    @MainActor
    func testZoomAndPanCommandsHaveCommandArrowShortcuts() throws {
        func items(in menu: NSMenu) -> [NSMenuItem] {
            menu.items.flatMap { [$0] + ($0.submenu.map { items(in: $0) } ?? []) }
        }
        let menu = try XCTUnwrap(NSApp.mainMenu)
        let allItems = items(in: menu)
        for (key, title) in [(NSUpArrowFunctionKey, "Small Zoom Out"), (NSDownArrowFunctionKey, "Small Zoom In"),
                             (NSLeftArrowFunctionKey, "Pan Left"), (NSRightArrowFunctionKey, "Pan Right")] {
            let matches = allItems.filter {
                $0.keyEquivalent == String(UnicodeScalar(key)!)
                    && $0.keyEquivalentModifierMask.intersection([.command, .option, .control, .shift]) == .command
            }
            XCTAssertEqual(matches.count, 1)
            XCTAssertTrue(matches.first?.title.hasPrefix(title) == true)
        }
    }

    @MainActor
    func testArrowKeysStillMoveTextCaret() throws {
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 240, height: 80),
                              styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        let field = NSTextField(string: "123")
        field.frame = NSRect(x: 10, y: 10, width: 200, height: 30)
        window.contentView?.addSubview(field)
        window.makeKeyAndOrderFront(nil)
        defer { window.close() }
        XCTAssertTrue(window.makeFirstResponder(field))
        let editor = try XCTUnwrap(window.fieldEditor(false, for: field) as? NSTextView)
        editor.setSelectedRange(NSRange(location: 2, length: 0))
        let event = try XCTUnwrap(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [.function, .numericPad],
                                                   timestamp: 0, windowNumber: window.windowNumber,
                                                   context: nil,
                                                   characters: String(UnicodeScalar(NSLeftArrowFunctionKey)!),
                                                   charactersIgnoringModifiers: String(UnicodeScalar(NSLeftArrowFunctionKey)!),
                                                   isARepeat: false, keyCode: 123))
        NSApp.sendEvent(event)
        XCTAssertEqual(editor.selectedRange(), NSRange(location: 1, length: 0))
    }

    @MainActor
    func testMetalToggleHasTheOnlyCommandMShortcut() throws {
        func items(in menu: NSMenu) -> [NSMenuItem] {
            menu.items.flatMap { [$0] + ($0.submenu.map { items(in: $0) } ?? []) }
        }
        let menu = try XCTUnwrap(NSApp.mainMenu)
        NotificationCenter.default.post(name: NSMenu.didBeginTrackingNotification, object: menu)
        let matches = items(in: menu).filter {
            $0.keyEquivalent == "m"
                && $0.keyEquivalentModifierMask.intersection([.command, .option, .control, .shift]) == .command
        }
        XCTAssertEqual(matches.map(\.title), ["Use Metal GPU Rendering"])
        XCTAssertNotNil(matches.first?.action)
    }

    @MainActor
    func testPolicyPreservesMinimizeAndUnrelatedShortcuts() {
        let menu = NSMenu()
        let windowMenu = NSMenu()
        let parent = NSMenuItem(title: "Window", action: nil, keyEquivalent: "")
        parent.submenu = windowMenu
        menu.addItem(parent)
        let minimize = NSMenuItem(title: "Localized Minimize", action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")
        minimize.keyEquivalentModifierMask = .command
        windowMenu.addItem(minimize)
        let alternate = NSMenuItem(title: "Other Minimize", action: #selector(NSWindow.miniaturize(_:)), keyEquivalent: "m")
        alternate.keyEquivalentModifierMask = [.command, .option]
        windowMenu.addItem(alternate)
        let metal = NSMenuItem(title: "Use Metal GPU Rendering", action: nil, keyEquivalent: "m")
        metal.keyEquivalentModifierMask = .command
        menu.addItem(metal)

        MetalShortcutMenuPolicy.removeMinimizeConflict(in: menu)

        XCTAssertEqual(minimize.keyEquivalent, "")
        XCTAssertEqual(minimize.action, #selector(NSWindow.performMiniaturize(_:)))
        XCTAssertTrue(windowMenu.items.contains(minimize))
        XCTAssertEqual(alternate.keyEquivalent, "m")
        XCTAssertEqual(alternate.keyEquivalentModifierMask, [.command, .option])
        XCTAssertEqual(metal.keyEquivalent, "m")
    }

    @MainActor
    func testInstalledPolicyClearsLateMinimizeShortcut() throws {
        let menu = try XCTUnwrap(NSApp.mainMenu)
        let item = NSMenuItem(title: "Late Minimize", action: #selector(NSWindow.miniaturize(_:)), keyEquivalent: "m")
        item.keyEquivalentModifierMask = .command
        menu.addItem(item)
        defer { menu.removeItem(item) }
        NotificationCenter.default.post(name: NSMenu.didBeginTrackingNotification, object: menu)
        XCTAssertEqual(item.keyEquivalent, "")
    }
}
#endif
