import AppKit
import Foundation
import SwiftUI
import ArchiveCore
import ArchiveEngines
import PureZipFinderSupport

/// Contextual action kinds supported by Quick Actions.
public enum PureActionKind: String, CaseIterable, Identifiable, Sendable {
    case installApplication = "installApplication"
    case installPackage     = "installPackage"
    case openNestedArchive  = "openNestedArchive"
    case copyToClipboard    = "copyToClipboard"
    case extractSelection   = "extractSelection"

    public var id: String { rawValue }
}

public struct PureActionDescriptor: Identifiable, Sendable {
    public let id = UUID()
    public let kind: PureActionKind
    public let title: String
    public let subtitle: String
    public let systemImage: String
    public let isPrimary: Bool
    public let badgeText: String?

    public init(
        kind: PureActionKind,
        title: String,
        subtitle: String,
        systemImage: String,
        isPrimary: Bool = false,
        badgeText: String? = nil
    ) {
        self.kind = kind
        self.title = title
        self.subtitle = subtitle
        self.systemImage = systemImage
        self.isPrimary = isPrimary
        self.badgeText = badgeText
    }
}

/// Dynamic contextual action resolver and executor for Quick Actions.
@MainActor
public final class PureActionsRouter {
    private static var inFlightPackageLeases: [UUID: ManagedWorkFileLease] = [:]

    private static let copyableImageExtensions: Set<String> = [
        "png", "jpg", "jpeg", "webp", "gif", "heic", "tiff", "bmp"
    ]

    private static let copyableTextExtensions: Set<String> = [
        "txt", "md", "json", "swift", "py", "sh", "yaml", "yml",
        "xml", "html", "css", "js", "ts", "c", "cpp", "h", "log", "csv"
    ]

    /// Inspects the selected entry and infers the optimal contextual Quick Actions.
    public static func resolveActions(for entry: ArchiveEntry) -> [PureActionDescriptor] {
        var actions: [PureActionDescriptor] = []
        let lowerPath = entry.path.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        let ext = (entry.name as NSString).pathExtension.lowercased()

        // 1. macOS Application Bundle (.app)
        if ext == "app" || lowerPath.hasSuffix(".app") {
            actions.append(PureActionDescriptor(
                kind: .installApplication,
                title: L10n.t("安装应用"),
                subtitle: L10n.t("直接安装至 /Applications 目录并就绪"),
                systemImage: "arrow.down.app.fill",
                isPrimary: true
            ))
        }

        // 2. System Installer Packages (.pkg, .mpkg)
        if ["pkg", "mpkg"].contains(ext) && entry.type != .directory {
            actions.append(PureActionDescriptor(
                kind: .installPackage,
                title: L10n.t("运行安装器"),
                subtitle: L10n.t("由系统安装器打开此软件包"),
                systemImage: "shippingbox.fill",
                isPrimary: true
            ))
        }

        // 3. Nested Archive Container (.zip, .7z, .tar, .tar.gz, .rar, etc.)
        let dummyURL = URL(fileURLWithPath: "/tmp/\(entry.name)")
        let detected = ArchiveFormatDescriptor.detect(at: dummyURL)
        if detected.format != .unknown && entry.type != .directory {
            actions.append(PureActionDescriptor(
                kind: .openNestedArchive,
                title: L10n.t("继续深入浏览"),
                subtitle: L10n.t("免解压直接展开嵌套归档"),
                systemImage: "arrow.down.right.and.arrow.up.left",
                isPrimary: true
            ))
        }

        // 4. Bitmap Image Files
        if copyableImageExtensions.contains(ext) && entry.type != .directory {
            actions.append(PureActionDescriptor(
                kind: .copyToClipboard,
                title: L10n.t("拷贝图片"),
                subtitle: L10n.t("提取并将图片放入剪贴板"),
                systemImage: "doc.on.clipboard",
                isPrimary: false
            ))
        }

        // 5. Text / Code / Config Files
        if copyableTextExtensions.contains(ext) && entry.type != .directory {
            actions.append(PureActionDescriptor(
                kind: .copyToClipboard,
                title: L10n.t("拷贝文本内容"),
                subtitle: L10n.t("提取全文并拷贝到剪贴板"),
                systemImage: "doc.on.doc",
                isPrimary: false
            ))
        }

        // Default Universal Action
        actions.append(PureActionDescriptor(
            kind: .extractSelection,
            title: entry.type == .directory ? L10n.t("解压此文件夹") : L10n.t("解压选中项"),
            subtitle: L10n.t("输出至归档所在同级目录"),
            systemImage: "tray.and.arrow.down",
            isPrimary: actions.isEmpty
        ))

        return actions
    }

    /// Executes the chosen contextual Pure Action.
    public static func execute(
        action: PureActionKind,
        for entry: ArchiveEntry,
        session: ArchiveBrowsingSession
    ) async throws -> String {
        guard let archiveURL = session.currentArchiveURL else {
            throw ArchiveEngineError.io("未打开有效归档")
        }

        switch action {
        case .installApplication:
            // Extract the entire .app bundle to /Applications
            let appRootPath: String
            if let range = entry.path.range(of: ".app") {
                appRootPath = String(entry.path[..<range.upperBound])
            } else {
                appRootPath = entry.path
            }

            let appName = (appRootPath as NSString).lastPathComponent
            let targetURL = URL(fileURLWithPath: "/Applications/\(appName)")

            // Check if already exists in /Applications
            if FileManager.default.fileExists(atPath: targetURL.path) {
                let alert = NSAlert()
                alert.messageText = "应用程序已存在"
                alert.informativeText = "/Applications 目录下已存在同名程序 \"\(appName)\"，是否替换？"
                alert.addButton(withTitle: "替换并安装")
                alert.addButton(withTitle: "取消")
                if alert.runModal() != .alertFirstButtonReturn {
                    return "已取消应用安装"
                }
                try? FileManager.default.removeItem(at: targetURL)
            }

            let stageLease = try ManagedWorkFileStore.shared.makeStagingLease(prefix: "pureaction_app")
            defer { stageLease.release() }

            // Extract entries belonging to the .app bundle
            let index = session.entryIndex
            let appEntries = (try? index?.descendants(of: appRootPath)) ?? [entry]
            try await session.broker.extract(
                archiveURL,
                entries: appEntries,
                to: stageLease.url,
                password: session.currentArchivePassword
            )

            let extractedAppURL = stageLease.url.appendingPathComponent(appRootPath)
            guard FileManager.default.fileExists(atPath: extractedAppURL.path) else {
                throw ArchiveEngineError.io("未能提取完整的应用程序包: \(appRootPath)")
            }

            try FileManager.default.moveItem(at: extractedAppURL, to: targetURL)

            // Pure Actions Quick Install: remove quarantine tag if enabled
            if PureZipPreferences.shared.pureActionsQuickInstall {
                let p = Process()
                p.executableURL = URL(fileURLWithPath: "/usr/bin/xattr")
                p.arguments = ["-dr", "com.apple.quarantine", targetURL.path]
                try? p.run()
                p.waitUntilExit()
            }

            // 1. DMG Post-Install Special Action: Auto eject DMG & confirm delete
            let isDMG = archiveURL.pathExtension.lowercased() == "dmg" || archiveURL.path.hasPrefix("/Volumes/")
            if isDMG {
                DiskImageEngine.detach(diskImageURL: archiveURL)

                let alert = NSAlert()
                alert.messageText = "安装完成"
                alert.informativeText = "“\(appName)”已成功安装到“应用程序”文件夹。已自动推出磁盘映像。是否将原 DMG 文件移入废纸篓？"
                alert.addButton(withTitle: "移入废纸篓")
                alert.addButton(withTitle: "保留 DMG")
                alert.alertStyle = .informational

                let response = alert.runModal()
                if response == .alertFirstButtonReturn {
                    NSWorkspace.shared.recycle([archiveURL]) { _, _ in }
                    session.closeArchive()
                    MainWindowController.shared.hide()
                    NSWorkspace.shared.activateFileViewerSelecting([targetURL])
                    return "已将 “\(appName)” 安装至 /Applications，并已推出且移除 DMG 映像"
                } else {
                    session.closeArchive()
                    MainWindowController.shared.hide()
                    NSWorkspace.shared.activateFileViewerSelecting([targetURL])
                    return "已将 “\(appName)” 安装至 /Applications，并已自动推出 DMG 映像"
                }
            }

            // 2. Standard Archive Post-Install Action
            switch PureZipPreferences.shared.pureActionsPostAction {
            case "移入废纸篓":
                NSWorkspace.shared.recycle([archiveURL]) { _, _ in }
            case "每次均询问":
                let alert = NSAlert()
                alert.messageText = "应用安装完成"
                alert.informativeText = "应用 \"\(appName)\" 已成功安装至 /Applications。是否将原压缩包移入废纸篓？"
                alert.addButton(withTitle: "保留压缩包")
                alert.addButton(withTitle: "移入废纸篓")
                if alert.runModal() == .alertSecondButtonReturn {
                    NSWorkspace.shared.recycle([archiveURL]) { _, _ in }
                }
            default:
                break
            }

            // Pure Actions Auto Close: Dismiss window if enabled
            if PureZipPreferences.shared.pureActionsAutoClose {
                session.closeArchive()
                MainWindowController.shared.hide()
            }

            NSWorkspace.shared.activateFileViewerSelecting([targetURL])
            return "成功将 \"\(appName)\" 安装至 /Applications！"

        case .installPackage:
            let stageLease = try ManagedWorkFileStore.shared.makeStagingLease(prefix: "pureaction_pkg")
            try await session.broker.extract(
                archiveURL,
                entries: [entry],
                to: stageLease.url,
                password: session.currentArchivePassword
            )
            let pkgURL = stageLease.url.appendingPathComponent(entry.path)
            guard FileManager.default.fileExists(atPath: pkgURL.path) else {
                throw ArchiveEngineError.io("未能提取安装包: \(entry.name)")
            }
            // Retain the staging lease for 180 seconds so macOS Installer has ample time to load the package
            inFlightPackageLeases[stageLease.id] = stageLease
            DispatchQueue.main.asyncAfter(deadline: .now() + 180) {
                inFlightPackageLeases.removeValue(forKey: stageLease.id)
            }
            NSWorkspace.shared.open(pkgURL)
            return "已启动系统安装器处理 \"\(entry.name)\""

        case .openNestedArchive:
            await session.openNestedArchive(entry: entry)
            return "已展开嵌套归档 \"\(entry.name)\""

        case .copyToClipboard:
            let fileURL = try await session.resolvePreviewFileURL(for: entry)
            guard let data = try? Data(contentsOf: fileURL) else {
                throw ArchiveEngineError.io("未能读取条目内容")
            }

            let ext = (entry.name as NSString).pathExtension.lowercased()
            let pb = NSPasteboard.general
            pb.clearContents()
            if copyableImageExtensions.contains(ext), let image = NSImage(data: data) {
                pb.writeObjects([image])
                return "已将图片 \"\(entry.name)\" 拷贝至剪贴板"
            } else if let text = String(data: data, encoding: .utf8) {
                pb.setString(text, forType: .string)
                return "已将文本内容拷贝至剪贴板 (\(text.count) 字)"
            } else {
                throw ArchiveEngineError.io("未能以图片或文本格式拷贝 \"\(entry.name)\"")
            }

        case .extractSelection:
            let destination = archiveURL.deletingLastPathComponent()
            await session.extractArchive(entries: [entry], to: destination)
            return "已将 \"\(entry.name)\" 解压至 \(destination.lastPathComponent)"
        }
    }
}
