import AppKit
import SwiftUI
import ArchiveCore

/// Manages a native standalone macOS Settings window with standard titlebar chrome.
@MainActor
public final class SettingsWindowController: NSObject, NSWindowDelegate {
    public static let shared = SettingsWindowController()

    private var window: NSWindow?

    private override init() {
        super.init()
    }

    public func show(session: ArchiveBrowsingSession) {
        if let win = window {
            win.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            PureZipPreferences.shared.syncAppearance()
            return
        }

        let win = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 720, height: 580),
            styleMask: [.titled, .closable, .miniaturizable],
            backing: .buffered,
            defer: false
        )
        win.title = L10n.t("PureZip 设置")
        win.titleVisibility = .visible
        win.titlebarAppearsTransparent = false
        win.isMovableByWindowBackground = false
        win.isReleasedWhenClosed = false
        win.delegate = self
        win.center()

        let hostingView = NSHostingView(rootView: SettingsView(session: session))
        win.contentView = hostingView
        self.window = win
        PureZipPreferences.shared.syncAppearance()

        win.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    public func close() {
        window?.orderOut(nil)
        DockIconManager.shared.scheduleEvaluation()
    }

    // MARK: - NSWindowDelegate

    public func windowShouldClose(_ sender: NSWindow) -> Bool {
        sender.orderOut(nil)
        DockIconManager.shared.scheduleEvaluation()
        return false
    }

    public func windowWillClose(_ notification: Notification) {
        DockIconManager.shared.scheduleEvaluation()
    }
}
