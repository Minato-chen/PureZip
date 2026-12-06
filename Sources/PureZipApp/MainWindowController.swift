import AppKit
import SwiftUI
import ArchiveCore

/// Native window controller managing the lifecycle of the PureZip main application window.
@MainActor
public final class MainWindowController: NSObject, NSWindowDelegate {
    public static let shared = MainWindowController()
    public static let mainWindowIdentifier = NSUserInterfaceItemIdentifier("com.minato.purezip.mainWindow")

    public private(set) var window: NSWindow?
    private var session: ArchiveBrowsingSession?

    private override init() {
        super.init()
    }

    private func isEligibleMainWindow(_ candidate: NSWindow) -> Bool {
        if candidate is NSPanel { return false }
        if candidate.contentView == nil { return false }
        if candidate.identifier == SettingsWindowController.settingsWindowIdentifier { return false }
        let className = NSStringFromClass(type(of: candidate))
        if className.contains("StatusBar") || className.contains("Popover") || className.contains("Menu") {
            return false
        }
        return true
    }

    /// Attaches the SwiftUI-created window instance so it is intercepted and never demolished.
    public func attach(window: NSWindow, session: ArchiveBrowsingSession) {
        guard isEligibleMainWindow(window) else { return }

        if let existing = self.window {
            if existing === window {
                if window.identifier != Self.mainWindowIdentifier {
                    window.identifier = Self.mainWindowIdentifier
                }
                return
            }
            if existing.isVisible {
                existing.makeKeyAndOrderFront(nil)
            }
            return
        }

        window.identifier = Self.mainWindowIdentifier
        self.window = window
        self.session = session
        window.delegate = self
        window.isReleasedWhenClosed = false
        session.mainWindow = window
        PureZipPreferences.shared.syncAppearance()
        session.updateWindowFloatingLevel()
    }

    private func bringToFront(_ window: NSWindow) {
        NSApp.unhide(nil)
        if window.isMiniaturized {
            window.deminiaturize(nil)
        }
        window.orderFrontRegardless()
        DockIconManager.shared.evaluatePolicy()
        NSRunningApplication.current.activate(options: [.activateAllWindows, .activateIgnoringOtherApps])
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
        window.orderFrontRegardless()

        DispatchQueue.main.async { [weak window] in
            guard let window, window.isVisible else { return }
            NSRunningApplication.current.activate(options: [.activateAllWindows, .activateIgnoringOtherApps])
            NSApp.activate(ignoringOtherApps: true)
            window.makeKeyAndOrderFront(nil)
            window.orderFrontRegardless()
        }
    }

    /// Presents and focuses the PureZip main window, ensuring it is never dismantled or lost.
    public func show(session: ArchiveBrowsingSession) {
        self.session = session

        let existingMain: NSWindow? = {
            if let win = self.window, isEligibleMainWindow(win) {
                return win
            }
            return NSApp.windows.first(where: { $0.identifier == Self.mainWindowIdentifier && isEligibleMainWindow($0) })
        }()

        if let existing = existingMain {
            self.window = existing
            session.mainWindow = existing

            if !existing.isVisible {
                existing.center()
            }
            session.updateWindowFloatingLevel()
            bringToFront(existing)
            return
        }

        let rootView = RootApplicationView(session: session)
        let hosting = NSHostingView(rootView: rootView)

        let initialSize: NSSize
        let minSize: NSSize
        if session.currentArchiveURL == nil {
            initialSize = NSSize(width: 440, height: 480)
            minSize = NSSize(width: 380, height: 380)
        } else if session.currentDescriptor?.format == .dmg {
            if session.isDMGCapsuleExpanded {
                initialSize = NSSize(width: 680, height: 500)
                minSize = NSSize(width: 440, height: 380)
            } else {
                initialSize = NSSize(width: 420, height: 440)
                minSize = NSSize(width: 360, height: 340)
            }
        } else if session.windowMode == .capsuleFloating {
            initialSize = NSSize(width: 420, height: 440)
            minSize = NSSize(width: 360, height: 340)
        } else {
            initialSize = NSSize(width: 1080, height: 680)
            minSize = NSSize(width: 860, height: 560)
        }

        let win = NSWindow(
            contentRect: NSRect(origin: .zero, size: initialSize),
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: false
        )
        win.identifier = Self.mainWindowIdentifier
        win.titleVisibility = .hidden
        win.titlebarAppearsTransparent = true
        win.isMovableByWindowBackground = true
        win.contentView = hosting
        win.minSize = minSize
        win.isReleasedWhenClosed = false
        win.delegate = self
        win.center()
        self.window = win
        session.mainWindow = win

        PureZipPreferences.shared.syncAppearance()
        session.updateWindowFloatingLevel()
        bringToFront(win)
    }

    public func hide() {
        window?.orderOut(nil)
        DockIconManager.shared.scheduleEvaluation()
    }

    // MARK: - NSWindowDelegate

    public func windowShouldClose(_ sender: NSWindow) -> Bool {
        if let session = self.session, session.currentArchiveURL != nil {
            guard session.closeArchive() else {
                // User cancelled closing due to unsaved changes
                return false
            }
        }
        // Hide window instead of destroying, keeping window instance ready for instant reopen
        sender.orderOut(nil)
        DockIconManager.shared.scheduleEvaluation()
        return false
    }

    public func windowWillClose(_ notification: Notification) {
        // Extra safeguard
        DockIconManager.shared.scheduleEvaluation()
    }
}
