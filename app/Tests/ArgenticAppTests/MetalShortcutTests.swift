#if os(macOS)
import AppKit
import XCTest
@testable import Argentic

final class MetalShortcutTests: XCTestCase {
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
