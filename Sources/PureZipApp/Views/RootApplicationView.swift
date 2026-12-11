import AppKit
import SwiftUI
import QuickLook
import UniformTypeIdentifiers
import ArchiveCore
import ArchiveEngines
import PureZipFinderSupport


// MARK: - Window Accessor & Configurator

public struct WindowAccessor: NSViewRepresentable {
    public let onWindow: (NSWindow) -> Void

    public init(onWindow: @escaping (NSWindow) -> Void) {
        self.onWindow = onWindow
    }

    public func makeNSView(context: Context) -> NSView {
        let view = NSView()
        DispatchQueue.main.async {
            if let window = view.window {
                onWindow(window)
            }
        }
        return view
    }

    public func updateNSView(_ nsView: NSView, context: Context) {
        DispatchQueue.main.async {
            if let window = nsView.window {
                onWindow(window)
            }
        }
    }
}

// MARK: - Floppy Disk Save Icon (Toolbar Save Action)

public struct FloppyDiskIcon: View {
    public init() {}

    public var body: some View {
        ZStack {
            // Disk outer body
            RoundedRectangle(cornerRadius: 2)
                .stroke(lineWidth: 1.25)
                .frame(width: 14, height: 14)

            VStack(spacing: 0) {
                // Top metal shutter
                RoundedRectangle(cornerRadius: 0.8)
                    .fill(Color.primary.opacity(0.85))
                    .frame(width: 7, height: 4)

                Spacer()

                // Bottom label / notch
                RoundedRectangle(cornerRadius: 0.8)
                    .stroke(lineWidth: 0.9)
                    .frame(width: 9, height: 4.2)
            }
            .frame(width: 14, height: 13)
            .padding(.vertical, 0.8)
        }
        .frame(width: 16, height: 16)
    }
}

// MARK: - Native File Entry Row Icon View (System Finder Icons)

public struct ArchiveEntryRowIconView: View {
    public let entry: ArchiveEntry

    public init(entry: ArchiveEntry) {
        self.entry = entry
    }

    public var body: some View {
        Group {
            if entry.type == .directory {
                if entry.name.hasSuffix(".app") {
                    Image(nsImage: NSWorkspace.shared.icon(for: .application))
                        .resizable()
                        .scaledToFit()
                } else {
                    Image(nsImage: NSWorkspace.shared.icon(for: .folder))
                        .resizable()
                        .scaledToFit()
                }
            } else {
                let ext = (entry.name as NSString).pathExtension.lowercased()
                let ut = UTType(filenameExtension: ext) ?? .data
                Image(nsImage: NSWorkspace.shared.icon(for: ut))
                    .resizable()
                    .scaledToFit()
            }
        }
        .frame(width: 18, height: 18)
    }
}

// MARK: - Root Adaptive Window View

public struct RootApplicationView: View {
    @ObservedObject var session: ArchiveBrowsingSession
    @ObservedObject private var batchManager = BatchExtractionManager.shared
    @ObservedObject private var prefs = PureZipPreferences.shared
    @State private var lastAppliedLayoutModeKey: String = ""
    @State private var isDropTargeted: Bool = false

    public init(session: ArchiveBrowsingSession) {
        self.session = session
    }

    private var currentLayoutModeKey: String {
        if session.creationSources != nil {
            return "creation"
        } else if session.currentArchiveURL == nil {
            return "welcome-shelf"
        } else if session.currentDescriptor?.format == .dmg {
            return session.isDMGCapsuleExpanded ? "dmg-expanded" : "dmg-compact"
        } else {
            return session.windowMode == .capsuleFloating ? "capsule" : "desk"
        }
    }

    public var body: some View {
        Group {
            if session.currentArchiveURL == nil {
                // Screen 1: 随航搁板 / 欢迎首页
                PureZipWelcomeView(session: session)
            } else if session.currentDescriptor?.format == .dmg {
                // Screen 2: DMG files ALWAYS use the dedicated Pure Capsule / Canvas view (expanded or compact size)
                CapsuleArchiveWindowView(session: session)
            } else {
                switch session.windowMode {
                case .completeDesk:
                    // Screen 3: 标注大小工作区窗口
                    CompleteDeskView(session: session)
                case .capsuleFloating:
                    // Screen 2: Pure Capsule 胶囊浮窗
                    CapsuleArchiveWindowView(session: session)
                }
            }
        }
        .preferredColorScheme(prefs.preferredColorScheme)
        .sheet(isPresented: Binding(
            get: { session.creationSources != nil },
            set: { if !$0 { session.creationSources = nil } }
        )) {
            if let sources = session.creationSources {
                ArchiveCreationDialogView(sources: sources, session: session)
                    .id(sources.map(\.path).joined(separator: "|"))
            }
        }
        .sheet(isPresented: $session.isShowingPasswordPrompt) {
            ArchivePasswordPromptView(session: session)
        }
        .sheet(isPresented: $batchManager.isShowingSheet) {
            BatchExtractionSheetView()
        }
        .quickLookPreview($session.quickLookItemURL)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .contentShape(Rectangle())
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .stroke(isDropTargeted ? Color.accentColor : Color.clear, lineWidth: 2.5)
                .padding(3)
                .allowsHitTesting(false)
        )
        .onDrop(of: [.fileURL, .url, .item, .data], isTargeted: $isDropTargeted) { providers in
            handleDroppedProviders(providers)
        }
        .background(
            WindowAccessor { window in
                MainWindowController.shared.attach(window: window, session: session)
                if window.titleVisibility != .hidden {
                    window.titleVisibility = .hidden
                }
                if !window.titlebarAppearsTransparent {
                    window.titlebarAppearsTransparent = true
                }
                if !window.isMovableByWindowBackground {
                    window.isMovableByWindowBackground = true
                }
                if !window.styleMask.contains(.resizable) {
                    window.styleMask.insert(.resizable)
                }
                if window.styleMask.contains(.fullSizeContentView) {
                    window.styleMask.remove(.fullSizeContentView)
                }
                let maxUnbounded = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
                if window.maxSize != maxUnbounded {
                    window.maxSize = maxUnbounded
                }
                session.updateWindowFloatingLevel()

                let targetSize: NSSize
                let minSize: NSSize

                if session.creationSources != nil {
                    targetSize = NSSize(width: 560, height: 470)
                    minSize = NSSize(width: 510, height: 410)
                } else if session.currentArchiveURL == nil {
                    targetSize = NSSize(width: 440, height: 480)
                    minSize = NSSize(width: 380, height: 380)
                } else if session.currentDescriptor?.format == .dmg {
                    if session.isDMGCapsuleExpanded {
                        targetSize = NSSize(width: 680, height: 500)
                        minSize = NSSize(width: 440, height: 380)
                    } else {
                        targetSize = NSSize(width: 420, height: 440)
                        minSize = NSSize(width: 360, height: 340)
                    }
                } else {
                    switch session.windowMode {
                    case .capsuleFloating:
                        targetSize = NSSize(width: 420, height: 440)
                        minSize = NSSize(width: 360, height: 340)
                    case .completeDesk:
                        targetSize = NSSize(width: 1080, height: 680)
                        minSize = NSSize(width: 860, height: 560)
                    }
                }

                window.minSize = minSize

                let modeKey = currentLayoutModeKey
                let cur = window.frame.size
                if lastAppliedLayoutModeKey != modeKey {
                    DispatchQueue.main.async {
                        self.lastAppliedLayoutModeKey = modeKey
                    }
                    // When switching layout modes, apply the mode's default targetSize (or keep user's larger size if transitioning between shelf & capsule)
                    var frame = window.frame
                    let dy = frame.size.height - targetSize.height
                    frame.origin.y += dy
                    frame.size = targetSize
                    window.setFrame(frame, display: true, animate: true)
                } else if cur.width < minSize.width || cur.height < minSize.height {
                    // Only enforce minimum bounds; never shrink a window that the user manually enlarged!
                    var frame = window.frame
                    let newWidth = max(cur.width, minSize.width)
                    let newHeight = max(cur.height, minSize.height)
                    frame.origin.y -= (newHeight - frame.size.height)
                    frame.size = NSSize(width: newWidth, height: newHeight)
                    window.setFrame(frame, display: true, animate: false)
                }
            }
        )
    }

    private func handleDroppedProviders(_ providers: [NSItemProvider]) -> Bool {
        // 1. Direct drag pasteboard check for Finder drag events (reliable for external disks, DMG, network volumes).
        // Never fall back to `NSPasteboard.general` because stale copy/paste clipboard entries would hijack drops!
        if let dragURLs = NSPasteboard(name: .drag).readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL], !dragURLs.isEmpty {
            let resolved = dragURLs.map { $0.standardizedFileURL }
            Task { @MainActor in
                await handleDroppedURLs(resolved)
            }
            return true
        }

        // 2. Asynchronous NSItemProvider fallback
        guard !providers.isEmpty else { return false }
        Task {
            var urls: [URL] = []
            for provider in providers {
                if let url = await Self.resolveURL(from: provider) {
                    urls.append(url.standardizedFileURL)
                }
            }
            guard !urls.isEmpty else { return }
            await handleDroppedURLs(urls)
        }
        return true
    }

    private static func resolveURL(from provider: NSItemProvider) async -> URL? {
        // Priority A: UTType.fileURL
        if let url = await withCheckedContinuation({ (continuation: CheckedContinuation<URL?, Never>) in
            provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { item, _ in
                continuation.resume(returning: Self.extractURL(from: item))
            }
        }) {
            return url
        }

        // Priority B: "public.file-url" string identifier
        if let url = await withCheckedContinuation({ (continuation: CheckedContinuation<URL?, Never>) in
            provider.loadItem(forTypeIdentifier: "public.file-url", options: nil) { item, _ in
                continuation.resume(returning: Self.extractURL(from: item))
            }
        }) {
            return url
        }

        // Priority C: loadObject(ofClass: URL.self)
        if provider.canLoadObject(ofClass: URL.self) {
            if let url = await withCheckedContinuation({ (continuation: CheckedContinuation<URL?, Never>) in
                _ = provider.loadObject(ofClass: URL.self) { url, _ in
                    continuation.resume(returning: url)
                }
            }) {
                return url
            }
        }

        // Priority D: UTType.item
        if let url = await withCheckedContinuation({ (continuation: CheckedContinuation<URL?, Never>) in
            provider.loadItem(forTypeIdentifier: UTType.item.identifier, options: nil) { item, _ in
                continuation.resume(returning: Self.extractURL(from: item))
            }
        }) {
            return url
        }

        return nil
    }

    private static func extractURL(from item: NSSecureCoding?) -> URL? {
        if let u = item as? URL {
            return u
        } else if let data = item as? Data {
            if let u = URL(dataRepresentation: data, relativeTo: nil) {
                return u
            }
            if let str = String(data: data, encoding: .utf8) {
                return URL(string: str)?.isFileURL == true ? URL(string: str) : URL(fileURLWithPath: str)
            }
        } else if let str = item as? String {
            return URL(string: str)?.isFileURL == true ? URL(string: str) : URL(fileURLWithPath: str)
        }
        return nil
    }

    @MainActor
    private func handleDroppedURLs(_ urls: [URL]) async {
        guard !urls.isEmpty else { return }

        // If the dropped item(s) are archive files, or if current archive failed to load / is empty, OPEN them!
        let droppedArchives = urls.filter { ArchiveFormatDescriptor.detect(at: $0).format != .unknown }
        if session.currentArchiveURL == nil || session.displayedEntries.isEmpty || session.lastLoadError != nil || (urls.count == 1 && !droppedArchives.isEmpty) {
            let dedupedArchives = ArchiveVolumeFamily.deduplicatedPrimaryArchives(from: droppedArchives)
            if !dedupedArchives.isEmpty {
                if dedupedArchives.count == 1, let first = dedupedArchives.first {
                    await session.openArchive(at: first)
                    return
                } else {
                    BatchExtractionManager.shared.startBatch(urls: dedupedArchives)
                    if let first = dedupedArchives.first {
                        await session.openArchive(at: first)
                    }
                    return
                }
            } else if urls.allSatisfy({ ArchiveVolumeFamily.isSplitArchive(at: $0) }) {
                let primary = ArchiveVolumeFamily.deduplicatedPrimaryArchives(from: urls)
                if let first = primary.first {
                    await session.openArchive(at: first)
                    return
                }
            }
        }

        // Case 1: An archive is ALREADY OPEN (even if current subfolder is empty).
        // Dragging regular files into the open archive means ADDING them!
        if session.currentArchiveURL != nil && session.lastLoadError == nil {
            if session.isCapsuleMode && !PureZipPreferences.shared.capsuleWindowAllowEditing {
                session.reportUserError("当前迷你工作区处于只读模式（可在「设置 → 浏览与操作」开启编辑，或切换至完整工作区添加）")
                return
            }
            if session.currentDescriptor?.capabilities.contains(.update) == true {
                await session.addFilesToCurrentArchive(urls)
            } else {
                session.reportUserError("当前归档 (\(session.currentDescriptor?.displayName ?? "")) 不支持追加文件")
            }
            return
        }

        // Case 2: Dropping regular files to Pure Desk opens archive creation dialog!
        session.creationSources = urls
    }
}


// MARK: - Extract All Split Button (Plan A: 解压到同名文件夹 / 当前文件夹 / 其他位置...)

public struct ExtractAllSplitButton: View {
    @ObservedObject var session: ArchiveBrowsingSession
    @Environment(\.colorScheme) private var colorScheme
    let showsReturnBadge: Bool

    public init(session: ArchiveBrowsingSession, showsReturnBadge: Bool = true) {
        self.session = session
        self.showsReturnBadge = showsReturnBadge
    }

    private var folderStem: String {
        session.suggestedExtractionFolderName
    }

    public var body: some View {
        HStack(spacing: 0) {
            Button {
                Task { await session.extractToNamedSubfolder() }
            } label: {
                HStack(spacing: 4) {
                    Text("全部解压")
                        .font(.system(size: 11.5, weight: .semibold))
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                    if showsReturnBadge {
                        Text("↩")
                            .font(.system(size: 9.5, weight: .semibold))
                            .padding(.horizontal, 4)
                            .padding(.vertical, 0.5)
                            .background(Color.white.opacity(0.22))
                            .clipShape(RoundedRectangle(cornerRadius: 3, style: .continuous))
                    }
                }
                .foregroundStyle(.white)
                .padding(.leading, 10)
                .padding(.trailing, 7)
                .frame(height: 26)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("解压到同名文件夹「\(folderStem)/」")

            Rectangle()
                .fill(Color.white.opacity(0.25))
                .frame(width: 1, height: 15)

            ZStack {
                Menu {
                    Button {
                        Task { await session.extractToNamedSubfolder() }
                    } label: {
                        Label("解压到同名文件夹「\(folderStem)/」", systemImage: "folder.badge.plus")
                    }

                    Button {
                        Task { await session.extractToCurrentDirectory() }
                    } label: {
                        Label("解压到当前文件夹", systemImage: "arrow.down.doc")
                    }

                    Divider()

                    Button {
                        Task { await session.extractToNamedSubfolder(expandNestedArchives: true) }
                    } label: {
                        Label("解压并递归展开内部压缩包「\(folderStem)/」", systemImage: "square.stack.3d.down.right")
                    }

                    Button {
                        Task { await session.extractToCurrentDirectory(expandNestedArchives: true) }
                    } label: {
                        Label("解压到当前文件夹（并展开内部压缩包）", systemImage: "square.stack.3d.up")
                    }

                    Divider()

                    Button {
                        session.extractToCustomDestination()
                    } label: {
                        Label("解压到其他位置...", systemImage: "ellipsis.circle")
                    }

                    Button {
                        session.extractToCustomDestination(expandNestedArchives: true)
                    } label: {
                        Label("解压并递归展开到其他位置...", systemImage: "folder.badge.gearshape")
                    }

                    Divider()

                    Button {
                        Task { await session.testCurrentArchiveIntegrity() }
                    } label: {
                        Label("测试归档完整性 (CRC32)", systemImage: "checkmark.shield")
                    }
                } label: {
                    Color.clear
                        .frame(width: 24, height: 26)
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .frame(width: 24, height: 26)

                Image(systemName: "chevron.down")
                    .font(.system(size: 8.5, weight: .bold))
                    .foregroundStyle(.white)
                    .allowsHitTesting(false)
            }
            .frame(width: 24, height: 26)
            .help("选择解压方式")
        }
        .frame(height: 26)
        .background(Color.accentColor)
        .clipShape(RoundedRectangle(cornerRadius: 6.5, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 6.5, style: .continuous)
                .stroke(Color.black.opacity(0.10), lineWidth: 0.5)
        )
        .fixedSize(horizontal: true, vertical: false)
    }
}

// MARK: - 2. Screen 2: Pure Capsule 胶囊浮窗 (Pure Capsule Window)

public struct VisualEffectBackground: NSViewRepresentable {
    public var material: NSVisualEffectView.Material = .sidebar
    public var blendingMode: NSVisualEffectView.BlendingMode = .behindWindow
    public var state: NSVisualEffectView.State = .active

    public init(
        material: NSVisualEffectView.Material = .sidebar,
        blendingMode: NSVisualEffectView.BlendingMode = .behindWindow,
        state: NSVisualEffectView.State = .active
    ) {
        self.material = material
        self.blendingMode = blendingMode
        self.state = state
    }

    public func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = material
        view.blendingMode = blendingMode
        view.state = state
        return view
    }

    public func updateNSView(_ nsView: NSVisualEffectView, context: Context) {
        nsView.material = material
        nsView.blendingMode = blendingMode
        nsView.state = state
    }
}
