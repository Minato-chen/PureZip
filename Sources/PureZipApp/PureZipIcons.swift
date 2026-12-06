import AppKit
import SwiftUI

public enum PureZipIcons {
    /// Generates the crisp monochrome template icon for the macOS Menu Bar (C-3: solid rounded square with Z cutout).
    public static var menuBarPureShelfIcon: NSImage {
        let size = NSSize(width: 18, height: 18)
        let img = NSImage(size: size, flipped: true) { _ in
            NSColor.black.setFill()

            let path = NSBezierPath()
            path.appendRoundedRect(NSRect(x: 2.0, y: 2.0, width: 14.0, height: 14.0), xRadius: 2.2, yRadius: 2.2)

            path.move(to: NSPoint(x: 5.5, y: 5.1))
            path.curve(to: NSPoint(x: 4.5, y: 6.1), controlPoint1: NSPoint(x: 4.9, y: 5.1), controlPoint2: NSPoint(x: 4.5, y: 5.5))
            path.curve(to: NSPoint(x: 5.5, y: 7.1), controlPoint1: NSPoint(x: 4.5, y: 6.7), controlPoint2: NSPoint(x: 4.9, y: 7.1))
            path.line(to: NSPoint(x: 10.0, y: 7.1))
            path.line(to: NSPoint(x: 4.9, y: 11.4))
            path.curve(to: NSPoint(x: 4.8, y: 12.7), controlPoint1: NSPoint(x: 4.5, y: 11.7), controlPoint2: NSPoint(x: 4.5, y: 12.3))
            path.curve(to: NSPoint(x: 5.6, y: 13.0), controlPoint1: NSPoint(x: 5.0, y: 12.9), controlPoint2: NSPoint(x: 5.3, y: 13.0))
            path.line(to: NSPoint(x: 12.5, y: 13.0))
            path.curve(to: NSPoint(x: 13.5, y: 12.0), controlPoint1: NSPoint(x: 13.1, y: 13.0), controlPoint2: NSPoint(x: 13.5, y: 12.6))
            path.curve(to: NSPoint(x: 12.5, y: 11.0), controlPoint1: NSPoint(x: 13.5, y: 11.4), controlPoint2: NSPoint(x: 13.1, y: 11.0))
            path.line(to: NSPoint(x: 8.0, y: 11.0))
            path.line(to: NSPoint(x: 13.1, y: 6.7))
            path.curve(to: NSPoint(x: 13.2, y: 5.4), controlPoint1: NSPoint(x: 13.5, y: 6.4), controlPoint2: NSPoint(x: 13.5, y: 5.8))
            path.curve(to: NSPoint(x: 12.4, y: 5.1), controlPoint1: NSPoint(x: 13.0, y: 5.2), controlPoint2: NSPoint(x: 12.7, y: 5.1))
            path.close()

            path.windingRule = .evenOdd
            path.fill()
            return true
        }
        img.isTemplate = true
        return img
    }

    public static var menuBarArchIcon: NSImage {
        menuBarPureShelfIcon
    }
}
