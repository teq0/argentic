#if os(macOS)
import AppKit
import XCTest
@testable import Argentic

final class MetalShortcutTests: XCTestCase {
    private final class KeyTestWindow: NSWindow {
        override var isKeyWindow: Bool { true }
    }

    @MainActor
    func testSpaceTogglesRenderingWithoutInterceptingText() async throws {
        let model = FractalModel(defaults: nil)
        model.renderingBackend = .cpu
        model.parameters.width = 64
        model.parameters.height = 96
        model.parameters.maxIterations = 8
        let window = KeyTestWindow(contentRect: NSRect(x: 0, y: 0, width: 240, height: 80),
                                   styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        let field = NSTextField(string: "ab")
        window.contentView?.addSubview(field)
        window.makeKeyAndOrderFront(nil)
        let coordinator = SpaceBarWindowObserver.Coordinator(model: model)
        coordinator.window = window
        coordinator.install()
        defer {
            coordinator.uninstall()
            model.abort()
            window.close()
        }

        func space(repeat isRepeat: Bool = false, modifiers: NSEvent.ModifierFlags = []) throws -> NSEvent {
            try XCTUnwrap(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: modifiers,
                                          timestamp: 0, windowNumber: window.windowNumber,
                                          context: nil, characters: " ", charactersIgnoringModifiers: " ",
                                          isARepeat: isRepeat, keyCode: 49))
        }

        XCTAssertTrue(window.makeFirstResponder(field))
        let editor = try XCTUnwrap(window.fieldEditor(false, for: field) as? NSTextView)
        editor.setSelectedRange(NSRange(location: 1, length: 0))
        let textSpace = try space()
        XCTAssertFalse(coordinator.handle(textSpace))
        NSApp.sendEvent(textSpace)
        XCTAssertEqual(editor.string, "a b")
        XCTAssertFalse(model.isRendering)

        XCTAssertTrue(window.makeFirstResponder(nil))
        XCTAssertFalse(window.firstResponder is NSTextView)
        XCTAssertFalse(window.firstResponder is NSControl)
        XCTAssertFalse(coordinator.handle(try space(modifiers: .command)))
        XCTAssertTrue(coordinator.handle(try space()))
        XCTAssertFalse(model.isRendering)
        model.draw()
        XCTAssertTrue(model.isRendering)
        XCTAssertTrue(coordinator.handle(try space()))
        XCTAssertTrue(model.isPausing)
        XCTAssertTrue(coordinator.handle(try space(repeat: true)))
        XCTAssertTrue(model.isPausing)
        let deadline = Date().addingTimeInterval(30)
        while model.isPausing && Date() < deadline {
            try await Task.sleep(for: .milliseconds(1))
        }
        XCTAssertTrue(model.isPaused)
        XCTAssertTrue(coordinator.handle(try space()))
        XCTAssertFalse(model.isPaused)
    }

    @MainActor
    func testContinueMenuIsDisabledAfterRenderCompletes() async throws {
        let image = try XCTUnwrap(NSApp.mainMenu?.items.first { $0.title == "Image" }?.submenu)
        let draw = try XCTUnwrap(image.items.first { $0.title == "Draw" })
        let continueItem = try XCTUnwrap(image.items.first { $0.title == "Continue" })
        let deadline = Date().addingTimeInterval(30)
        repeat {
            image.update()
            if draw.isEnabled { break }
            try await Task.sleep(for: .milliseconds(50))
        } while Date() < deadline
        XCTAssertTrue(draw.isEnabled, "Draw should become available after rendering completes")
        XCTAssertFalse(continueItem.isEnabled)
    }

    @MainActor
    func testRandomiseSettingsMenuContainsThreeEnabledOptions() throws {
        let image = try XCTUnwrap(NSApp.mainMenu?.items.first { $0.title == "Image" }?.submenu)
        let settings = try XCTUnwrap(image.items.first { $0.title == "Randomise Settings" }?.submenu)
        XCTAssertEqual(settings.items.map(\.title), ["View Centre and Scale", "Julia Mode and X/Y", "Inside Out"])
        XCTAssertTrue(settings.items.allSatisfy { $0.state == .on })
    }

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
    func testJuliaModeHasCommandJShortcut() throws {
        let image = try XCTUnwrap(NSApp.mainMenu?.items.first { $0.title == "Image" }?.submenu)
        let julia = try XCTUnwrap(image.items.first { $0.title == "Julia Mode" })
        XCTAssertEqual(julia.keyEquivalent, "j")
        XCTAssertEqual(julia.keyEquivalentModifierMask.intersection([.command, .option, .control, .shift]), .command)
        XCTAssertNotNil(julia.action)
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
