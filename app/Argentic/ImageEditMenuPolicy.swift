#if os(macOS)
import AppKit

/// AppKit adds text services independently of SwiftUI's command groups. Keep only our image commands.
@MainActor
final class ImageEditMenuPolicy {
    private var observers: [NSObjectProtocol] = []

    func install() {
        guard observers.isEmpty else { return }
        for name in [NSApplication.didUpdateNotification, NSMenu.didBeginTrackingNotification] {
            observers.append(NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { _ in
                MainActor.assumeIsolated { Self.keepOnlyCopyImage(in: NSApp.mainMenu) }
            })
        }
        observers.append(NotificationCenter.default.addObserver(forName: NSMenu.didAddItemNotification, object: nil, queue: .main) { notification in
            MainActor.assumeIsolated {
                guard let edit = notification.object as? NSMenu,
                      edit === Self.editMenu(in: NSApp.mainMenu) else { return }
                // SwiftUI inserts system items while opening the menu; removing them mid-update breaks its indices.
                for item in edit.items where !Self.isImageCommand(item) {
                    item.isHidden = true
                }
            }
        })
        Self.keepOnlyCopyImage(in: NSApp.mainMenu)
    }

    static func keepOnlyCopyImage(in mainMenu: NSMenu?) {
        guard let edit = editMenu(in: mainMenu) else { return }
        for item in edit.items where !isImageCommand(item) {
            edit.removeItem(item)
        }
    }

    private static func editMenu(in mainMenu: NSMenu?) -> NSMenu? {
        // Locate our command rather than relying on the system's localized "Edit" menu title.
        mainMenu?.items.compactMap(\.submenu).first(where: { menu in
            menu.items.contains(where: isCopyImageCommand)
        })
    }

    private static func isImageCommand(_ item: NSMenuItem) -> Bool {
        isCopyImageCommand(item) || item.title == "Copy Thumbnail" || item.title == "Thumbnail Size"
    }

    private static func isCopyImageCommand(_ item: NSMenuItem) -> Bool {
        item.title == "Copy Image" && item.keyEquivalent == "c" && item.keyEquivalentModifierMask.contains(.command)
    }

    deinit {
        for observer in observers { NotificationCenter.default.removeObserver(observer) }
    }
}
#endif
