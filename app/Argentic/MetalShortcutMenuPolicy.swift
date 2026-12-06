#if os(macOS)
import AppKit

/// Reserve Command-M for the Metal toggle without removing the native Minimize action.
@MainActor
final class MetalShortcutMenuPolicy {
    private var observers: [NSObjectProtocol] = []

    func install() {
        guard observers.isEmpty else { return }
        for name in [NSApplication.didUpdateNotification, NSMenu.didBeginTrackingNotification] {
            observers.append(NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { _ in
                MainActor.assumeIsolated { Self.removeMinimizeConflict(in: NSApp.mainMenu) }
            })
        }
        Self.removeMinimizeConflict(in: NSApp.mainMenu)
    }

    static func removeMinimizeConflict(in menu: NSMenu?) {
        guard let menu else { return }
        for item in menu.items {
            let isMinimize = item.action == #selector(NSWindow.performMiniaturize(_:))
                || item.action == #selector(NSWindow.miniaturize(_:))
            if isMinimize, item.keyEquivalent == "m",
               item.keyEquivalentModifierMask.intersection([.command, .option, .control, .shift]) == .command {
                item.keyEquivalent = ""
            }
            removeMinimizeConflict(in: item.submenu)
        }
    }

    deinit {
        for observer in observers { NotificationCenter.default.removeObserver(observer) }
    }
}
#endif
