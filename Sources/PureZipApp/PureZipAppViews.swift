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

private struct CapsuleEntryRowView: View {
    let entry: ArchiveEntry
    @ObservedObject var session: ArchiveBrowsingSession
    let isSelected: Bool
    let allowsEditing: Bool

    var body: some View {
        HStack(spacing: 10) {
            ArchiveEntryRowIconView(entry: entry)

            Text(entry.name)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(isSelected ? .white : .primary)
                .lineLimit(1)

            Spacer()

            if entry.type != .directory {
                Text(ByteCountFormatter.string(fromByteCount: entry.uncompressedSize, countStyle: .file))
                    .font(.system(size: 12, weight: .medium, design: .monospaced))
                    .foregroundStyle(isSelected ? .white.opacity(0.85) : .secondary)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(isSelected ? Color.accentColor : Color.clear)
        )
        .contentShape(Rectangle())
        .id(entry.id)
        .onTapGesture(count: 2) {
            session.handleDoubleClick(on: entry)
        }
        .onTapGesture(count: 1) {
            session.selectEntry(entry)
        }
        .onHover { isHovered in
            HoverPreviewCoordinator.shared.onRowHover(entry: entry, isHovered: isHovered, session: session)
        }
        .onDrag {
            ArchiveDragExportManager.shared.itemProvider(for: entry, session: session)
        }
        .contextMenu {
            if entry.isNestedArchive {
                Button {
                    Task { await session.openNestedArchive(entry: entry) }
                } label: {
                    Label("进入内部压缩包浏览", systemImage: "arrow.right.doc.on.clipboard")
                }

                Button {
                    Task { await session.extractNestedArchiveEntryDirectly(entry) }
                } label: {
                    Label("直接解压内部压缩包到同名文件夹", systemImage: "square.stack.3d.down.right")
                }

                Divider()
            }

            Button {
                session.selectEntry(entry)
                session.toggleQuickLookForSelected()
            } label: {
                Label("系统快速预览 (空格)", systemImage: "eye")
            }

            Button {
                session.selectEntry(entry)
                session.copySelectedEntry()
            } label: {
                Label("拷贝 (⌘C)", systemImage: "doc.on.doc")
            }

            if allowsEditing && (session.currentDescriptor?.capabilities.contains(.update) == true) {
                Button {
                    session.selectEntry(entry)
                    session.duplicateSelectedEntry()
                } label: {
                    Label("创建副本 (⌘D)", systemImage: "plus.square.on.square")
                }

                Button {
                    session.pasteFromClipboard()
                } label: {
                    Label("粘贴至此 (⌘V)", systemImage: "doc.on.clipboard")
                }

                Button {
                    session.promptRename(for: entry)
                } label: {
                    Label("重命名... (Return)", systemImage: "pencil")
                }
            }

            Divider()

            let actions = PureActionsRouter.resolveActions(for: entry)
            ForEach(actions) { act in
                Button {
                    Task {
                        let msg = try? await PureActionsRouter.execute(action: act.kind, for: entry, session: session)
                        session.statusMessage = msg ?? "已执行 \(act.title)"
                    }
                } label: {
                    Label(act.title, systemImage: act.systemImage)
                }
            }

            if allowsEditing && (session.currentDescriptor?.capabilities.contains(.update) == true) {
                Divider()

                Button(role: .destructive) {
                    session.stageDelete(entries: [entry])
                } label: {
                    Label("从归档中删除", systemImage: "trash")
                }
            }
        }
    }
}

// MARK: - Root Adaptive Window View

public struct RootApplicationView: View {
    @ObservedObject var session: ArchiveBrowsingSession
    @ObservedObject private var batchManager = BatchExtractionManager.shared
    @ObservedObject private var prefs = PureZipPreferences.shared
    @State private var lastAppliedLayoutModeKey: String = ""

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
        .onDrop(of: [.fileURL, .url, .item, .data], isTargeted: nil) { providers in
            handleDroppedProviders(providers)
        }
        .background(
            WindowAccessor { window in
                MainWindowController.shared.attach(window: window, session: session)
                window.titleVisibility = .hidden
                window.titlebarAppearsTransparent = true
                window.isMovableByWindowBackground = true
                window.styleMask.insert([.resizable, .fullSizeContentView])
                window.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
                session.updateWindowFloatingLevel()

                let targetSize: NSSize
                let minSize: NSSize

                if session.creationSources != nil {
                    targetSize = NSSize(width: 700, height: 620)
                    minSize = NSSize(width: 640, height: 540)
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
        if session.currentArchiveURL != nil && session.isCapsuleMode && !PureZipPreferences.shared.capsuleWindowAllowEditing {
            session.statusMessage = "当前 Pure Capsule 浮窗处于只读模式（可在设置中开启编辑权限）"
            return false
        }

        // 1. Direct pasteboard check for Finder drag events (100% reliable for external disks, DMG, network volumes)
        if let dragURLs = NSPasteboard(name: .drag).readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL], !dragURLs.isEmpty {
            Task { @MainActor in
                await handleDroppedURLs(dragURLs)
            }
            return true
        }
        if let genURLs = NSPasteboard.general.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL], !genURLs.isEmpty {
            Task { @MainActor in
                await handleDroppedURLs(genURLs)
            }
            return true
        }

        // 2. Asynchronous NSItemProvider fallback
        Task {
            var urls: [URL] = []
            for provider in providers {
                if let url = await Self.resolveURL(from: provider) {
                    urls.append(url)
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

        // Case 1: An archive is ALREADY OPEN and loaded with entries.
        // Dragging regular files into the open archive means ADDING them!
        if session.currentArchiveURL != nil && !session.displayedEntries.isEmpty {
            if session.isCapsuleMode && !PureZipPreferences.shared.capsuleWindowAllowEditing {
                session.statusMessage = "当前 Pure Capsule 浮窗处于只读模式（可在设置中开启编辑权限）"
                return
            }
            if session.currentDescriptor?.capabilities.contains(.update) == true {
                await session.addFilesToCurrentArchive(urls)
            } else {
                session.statusMessage = "当前归档 (\(session.currentDescriptor?.displayName ?? "")) 不支持追加文件"
            }
            return
        }

        // Case 2: Dropping regular files to Pure Desk opens archive creation dialog!
        session.creationSources = urls
    }
}

// MARK: - 1. Screen 1: 起航工作台 / 欢迎首页 (Pure Desk Main)

public struct PureZipWelcomeView: View {
    @ObservedObject var session: ArchiveBrowsingSession
    @Environment(\.colorScheme) private var colorScheme

    public var body: some View {
        VStack(spacing: 0) {
            // Native-proportioned unified header aligned with macOS traffic lights
            HStack(spacing: 8) {
                Color.clear
                    .frame(width: 66, height: 1)

                Text("PureZip")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.primary)

                Spacer()

                HStack(spacing: 4) {
                    Button {
                        session.isPinnedOnTop.toggle()
                    } label: {
                        Image(systemName: session.isPinnedOnTop ? "pin.fill" : "pin")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(session.isPinnedOnTop ? Color.accentColor : .secondary)
                            .frame(width: 26, height: 26)
                            .background(
                                RoundedRectangle(cornerRadius: 6, style: .continuous)
                                    .fill(session.isPinnedOnTop ? Color.accentColor.opacity(0.14) : Color.clear)
                            )
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .help(session.isPinnedOnTop ? "取消窗口置顶" : "置顶当前窗口")

                    Button {
                        session.openSettings(tab: .general)
                    } label: {
                        Image(systemName: "gearshape")
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(.secondary)
                            .frame(width: 26, height: 26)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .help("偏好设置")
                }
            }
            .padding(.horizontal, 12)
            .frame(height: 38)
            .background(Color(NSColor.windowBackgroundColor))

            Divider()

            // Clean single-column native welcome surface (no recent archives list)
            VStack(spacing: 16) {
                Spacer(minLength: 12)

                PureZipLogoSymbolView(size: 64)

                VStack(spacing: 5) {
                    Text("欢迎使用 PureZip")
                        .font(.system(size: 20, weight: .bold))
                        .foregroundStyle(.primary)

                    Text("拖入压缩包直接浏览，或拖入文件快速打包")
                        .font(.system(size: 12.5))
                        .foregroundStyle(.secondary)
                }

                VStack(spacing: 8) {
                    Image(systemName: "tray.and.arrow.down")
                        .font(.system(size: 26, weight: .light))
                        .foregroundStyle(.secondary)
                    Text("将压缩包或文件拖放到此窗口")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 24)
                .background(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(colorScheme == .dark ? Color.white.opacity(0.03) : Color.black.opacity(0.025))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(
                            Color(NSColor.separatorColor).opacity(0.75),
                            style: StrokeStyle(lineWidth: 1, dash: [5, 4])
                        )
                )

                HStack(spacing: 10) {
                    Button {
                        promptOpenArchive()
                    } label: {
                        Text(L10n.t("打开压缩包"))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 3)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.large)

                    Button {
                        promptCreateArchive()
                    } label: {
                        Text(L10n.t("创建压缩包"))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 3)
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                }

                Spacer(minLength: 12)
            }
            .padding(.horizontal, 32)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(colorScheme == .dark ? Color(NSColor.windowBackgroundColor) : Color(NSColor.textBackgroundColor))
        }
        .frame(minWidth: 380, maxWidth: .infinity, minHeight: 380, maxHeight: .infinity)
    }

    private func promptOpenArchive() {
        NSApp.activate(ignoringOtherApps: true)
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = true
        panel.message = "选择要浏览或解压的归档文件"
        if panel.runModal() == .OK, !panel.urls.isEmpty {
            let selectedURLs = panel.urls
            let deduped = ArchiveVolumeFamily.deduplicatedPrimaryArchives(from: selectedURLs)
            if deduped.count == 1, let single = deduped.first {
                Task { await session.openArchive(at: single) }
            } else if deduped.count > 1 {
                Task {
                    BatchExtractionManager.shared.startBatch(urls: deduped)
                    if let first = deduped.first {
                        await session.openArchive(at: first)
                    }
                }
            } else if let first = selectedURLs.first {
                Task { await session.openArchive(at: first) }
            }
        }
    }

    private func promptCreateArchive() {
        NSApp.activate(ignoringOtherApps: true)
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = true
        panel.prompt = "选择要打包的文件或文件夹"
        if panel.runModal() == .OK, !panel.urls.isEmpty {
            session.creationSources = panel.urls
        }
    }
}

// MARK: - DMG 拖拽安装画布视图 (Disk Image Icon Canvas View)

public struct DiskImageIconCanvasView: View {
    @ObservedObject var session: ArchiveBrowsingSession
    @Environment(\.colorScheme) private var colorScheme
    @State private var isTargeted: Bool = false
    @State private var isInstalling: Bool = false
    @State private var isMounterHovered: Bool = false

    private var appEntry: ArchiveEntry? {
        session.diskImagePresentation?.applicationBundleEntries.first
    }

    private var appIcon: NSImage {
        if let custom = session.dmgAppIcon {
            return custom
        }
        let icon = NSWorkspace.shared.icon(for: .applicationBundle)
        icon.size = NSSize(width: 96, height: 96)
        return icon
    }

    private var applicationsIcon: NSImage {
        let icon = NSWorkspace.shared.icon(forFile: "/Applications")
        icon.size = NSSize(width: 96, height: 96)
        return icon
    }

    public var body: some View {
        VStack(spacing: 0) {
            // Instruction header with enhanced Prominent System Mount button (Option B)
            HStack(alignment: .center) {
                Text("拖移应用至“应用程序”文件夹完成安装")
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(.secondary)

                Spacer()

                Button {
                    session.openCurrentDMGWithSystemMounter()
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "externaldrive.badge.plus")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(Color(red: 0.05, green: 0.48, blue: 0.98))

                        Text("使用系统挂载打开")
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundStyle(isMounterHovered ? Color.primary : Color.primary.opacity(0.85))
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(
                        RoundedRectangle(cornerRadius: 7)
                            .fill(
                                isMounterHovered
                                    ? (colorScheme == .dark ? Color.white.opacity(0.18) : Color.black.opacity(0.09))
                                    : (colorScheme == .dark ? Color.white.opacity(0.10) : Color.black.opacity(0.05))
                            )
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 7)
                            .stroke(
                                colorScheme == .dark ? Color.white.opacity(0.15) : Color.black.opacity(0.10),
                                lineWidth: 1
                            )
                    )
                    .shadow(
                        color: Color.black.opacity(colorScheme == .dark ? 0.20 : 0.05),
                        radius: 2,
                        y: 1
                    )
                }
                .buttonStyle(.plain)
                .onHover { isHovered in
                    withAnimation(.easeInOut(duration: 0.15)) {
                        isMounterHovered = isHovered
                    }
                }
                .help("退出 PureZip 预览，使用 macOS 原生磁盘挂载工具打开此 DMG")
            }
            .padding(.horizontal, 20)
            .padding(.top, 14)
            .padding(.bottom, 10)

            Spacer()

            if let app = appEntry {
                // Interactive Drag & Drop Canvas
                HStack(spacing: 36) {
                    // 1. Source App Icon (Draggable)
                    VStack(spacing: 8) {
                        Image(nsImage: appIcon)
                            .resizable()
                            .frame(width: 84, height: 84)
                            .shadow(color: Color.black.opacity(colorScheme == .dark ? 0.40 : 0.18), radius: 10, y: 5)
                            .overlay(
                                RoundedRectangle(cornerRadius: 18)
                                    .stroke(colorScheme == .dark ? Color.white.opacity(0.15) : Color.black.opacity(0.08), lineWidth: 1)
                            )
                            .onDrag {
                                ArchiveDragExportManager.shared.itemProvider(for: app, session: session)
                            }

                        Text(app.name)
                            .font(.system(size: 14, weight: .bold))
                            .foregroundStyle(.primary)
                            .lineLimit(1)

                        Text("可拖动")
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2.5)
                            .background(
                                RoundedRectangle(cornerRadius: 4.5)
                                    .fill(colorScheme == .dark ? Color.white.opacity(0.12) : Color.black.opacity(0.06))
                            )
                    }
                    .frame(width: 120)

                    // 2. Center Directional Installation Arrow
                    VStack(spacing: 6) {
                        Image(systemName: "arrow.right.circle.fill")
                            .font(.system(size: 32, weight: .bold))
                            .foregroundStyle(
                                LinearGradient(
                                    colors: [Color(red: 0.40, green: 0.55, blue: 1.0), Color(red: 0.65, green: 0.35, blue: 0.95)],
                                    startPoint: .leading,
                                    endPoint: .trailing
                                )
                            )
                            .shadow(color: Color(red: 0.40, green: 0.55, blue: 1.0).opacity(0.4), radius: 8)

                        Text("拖入安装")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(.secondary)
                    }

                    // 3. Drop Target: Applications Folder
                    VStack(spacing: 8) {
                        ZStack {
                            RoundedRectangle(cornerRadius: 18)
                                .fill(
                                    isTargeted
                                        ? Color.blue.opacity(0.25)
                                        : (colorScheme == .dark ? Color.white.opacity(0.08) : Color.black.opacity(0.05))
                                )
                                .frame(width: 96, height: 96)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 18)
                                        .stroke(
                                            isTargeted
                                                ? Color.blue
                                                : (colorScheme == .dark ? Color.white.opacity(0.16) : Color.black.opacity(0.10)),
                                            lineWidth: isTargeted ? 2 : 1
                                        )
                                )
                                .scaleEffect(isTargeted ? 1.08 : 1.0)
                                .animation(.spring(response: 0.25, dampingFraction: 0.7), value: isTargeted)

                            Image(nsImage: applicationsIcon)
                                .resizable()
                                .frame(width: 80, height: 80)
                                .shadow(
                                    color: isTargeted ? Color.blue.opacity(0.6) : Color.black.opacity(colorScheme == .dark ? 0.35 : 0.16),
                                    radius: 10,
                                    y: 5
                                )
                        }

                        Text("Applications")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundStyle(isTargeted ? Color.blue : .primary)
                            .lineLimit(1)

                        Text("释放至此")
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(isTargeted ? Color.blue : .secondary)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2.5)
                            .background(
                                RoundedRectangle(cornerRadius: 4.5)
                                    .fill(
                                        isTargeted
                                            ? Color.blue.opacity(0.2)
                                            : (colorScheme == .dark ? Color.white.opacity(0.12) : Color.black.opacity(0.06))
                                    )
                            )
                    }
                    .frame(width: 120)
                    .contentShape(Rectangle())
                    .onDrop(of: [.plainText, .text, .item, .data, .fileURL], isTargeted: $isTargeted) { _ in
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                            triggerInstall(app)
                        }
                        return true
                    }
                }
                .padding(.vertical, 20)
            } else {
                Text("此磁盘映像中未检测到应用程序包")
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
            }

            Spacer()

            // Bottom spacing for dock bar
            Spacer()
                .frame(height: 56)
        }
        .frame(minWidth: 360, maxWidth: .infinity, minHeight: 340, maxHeight: .infinity)
        .background(
            (colorScheme == .dark ? Color(white: 0.12) : Color(white: 0.97)).opacity(0.20)
        )
        .overlay(
            Button("") {
                Task { await session.reloadArchiveInPlace() }
            }
            .keyboardShortcut("r", modifiers: .command)
            .opacity(0)
            .allowsHitTesting(false)
        )
    }

    private func triggerInstall(_ app: ArchiveEntry) {
        guard !isInstalling else { return }
        isInstalling = true
        Task { @MainActor in
            defer { isInstalling = false }
            do {
                let msg = try await PureActionsRouter.execute(action: .installApplication, for: app, session: session)
                session.statusMessage = msg
            } catch {
                session.statusMessage = "安装失败: \(error.localizedDescription)"
            }
        }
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
                .frame(height: 24)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("解压到同名文件夹「\(folderStem)/」")

            Rectangle()
                .fill(Color.white.opacity(0.25))
                .frame(width: 1, height: 14)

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
                Image(systemName: "chevron.down")
                    .font(.system(size: 8.5, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 22, height: 24)
                    .contentShape(Rectangle())
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .help("选择解压方式")
        }
        .background(Color.accentColor)
        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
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

public struct CapsuleArchiveWindowView: View {
    @ObservedObject var session: ArchiveBrowsingSession
    @ObservedObject private var prefs = PureZipPreferences.shared
    @Environment(\.colorScheme) private var colorScheme

    public var body: some View {
        ZStack {
            if prefs.useLiquidGlass {
                VisualEffectBackground(material: .sidebar, blendingMode: .behindWindow)
                    .overlay(colorScheme == .dark ? Color.black.opacity(0.28) : Color.white.opacity(0.45))
                    .ignoresSafeArea()
            } else {
                Color(NSColor.windowBackgroundColor)
                    .ignoresSafeArea()
            }

            VStack(spacing: 0) {
                // Plan 1: Native unified top header aligned with traffic lights; window controls on trailing edge
                HStack(spacing: 8) {
                    Color.clear
                        .frame(width: 66, height: 1)

                    VStack(alignment: .leading, spacing: 1) {
                        Text(session.currentArchiveURL?.lastPathComponent ?? "未命名压缩包")
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundStyle(.primary)
                            .lineLimit(1)
                            .truncationMode(.middle)
                        Text("\(session.currentDescriptor?.displayName ?? "ZIP 压缩包") · \(session.totalIndexedCount) 个项目")
                            .font(.system(size: 10.5))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }

                    Spacer(minLength: 6)

                    // Window-level controls: Pin & Expand/Switch mode
                    HStack(spacing: 3) {
                        let useColor = prefs.useColorWindowButtons
                        let isDMG = (session.currentDescriptor?.format == .dmg)

                        Button {
                            session.isPinnedOnTop.toggle()
                        } label: {
                            Image(systemName: session.isPinnedOnTop ? "pin.fill" : "pin")
                                .font(.system(size: 11.5, weight: .medium))
                                .foregroundStyle(
                                    session.isPinnedOnTop
                                        ? Color.accentColor
                                        : (useColor ? Color.orange : .secondary)
                                )
                                .frame(width: 24, height: 24)
                                .background(
                                    RoundedRectangle(cornerRadius: 5.5, style: .continuous)
                                        .fill(
                                            session.isPinnedOnTop
                                                ? Color.accentColor.opacity(0.15)
                                                : (useColor ? Color.orange.opacity(0.12) : Color.clear)
                                        )
                                )
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .help(session.isPinnedOnTop ? "取消窗口置顶" : "置顶悬浮窗")

                        Button {
                            session.toggleWindowMode()
                        } label: {
                            Image(systemName: isDMG
                                ? (session.isDMGCapsuleExpanded ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right")
                                : "arrow.up.left.and.arrow.down.right"
                            )
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundStyle(useColor ? Color.accentColor : .secondary)
                            .frame(width: 24, height: 24)
                            .background(
                                RoundedRectangle(cornerRadius: 5.5, style: .continuous)
                                    .fill(useColor ? Color.accentColor.opacity(0.12) : Color.clear)
                            )
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .help(isDMG
                            ? (session.isDMGCapsuleExpanded ? "还原迷你窗口尺寸" : "扩大迷你窗口尺寸")
                            : "切换至完整工作区"
                        )
                    }
                }
                .padding(.horizontal, 12)
                .frame(height: 42)
                .background(Color(NSColor.windowBackgroundColor).opacity(prefs.useLiquidGlass ? 0.55 : 1.0))

                Divider()

                // Secondary navigation / DMG mode strip
                if session.currentDescriptor?.format == .dmg && session.diskImagePresentation?.applicationBundleEntries.isEmpty == false && session.dmgViewMode == .canvas {
                    HStack(spacing: 8) {
                        Button {
                            session.openCurrentDMGWithSystemMounter()
                        } label: {
                            Label("系统挂载", systemImage: "externaldrive.badge.plus")
                                .font(.system(size: 11, weight: .medium))
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                        .help("使用系统原生方式装载此磁盘映像")

                        Spacer()

                        Picker("", selection: $session.dmgViewMode) {
                            Text("画布").tag(ArchiveBrowsingSession.DMGViewMode.canvas)
                            Text("列表").tag(ArchiveBrowsingSession.DMGViewMode.list)
                        }
                        .labelsHidden()
                        .pickerStyle(.segmented)
                        .controlSize(.small)
                        .frame(width: 104)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(Color(NSColor.controlBackgroundColor).opacity(prefs.useLiquidGlass ? 0.45 : 0.7))

                    Divider()
                } else {
                    HStack(spacing: 8) {
                        HStack(spacing: 2) {
                            Button {
                                session.navigateUp()
                            } label: {
                                Image(systemName: "chevron.left")
                                    .font(.system(size: 10.5, weight: .semibold))
                                    .foregroundStyle(!session.canNavigateUp ? Color(NSColor.tertiaryLabelColor) : .primary)
                                    .frame(width: 22, height: 20)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .disabled(!session.canNavigateUp)
                            .help("返回上一级目录或外层压缩包")

                            Button {
                                session.navigateUp()
                            } label: {
                                Image(systemName: "chevron.up")
                                    .font(.system(size: 10.5, weight: .semibold))
                                    .foregroundStyle(!session.canNavigateUp ? Color(NSColor.tertiaryLabelColor) : .primary)
                                    .frame(width: 22, height: 20)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .disabled(!session.canNavigateUp)
                            .help("向上返回")
                        }
                        .padding(1)
                        .background(
                            RoundedRectangle(cornerRadius: 5, style: .continuous)
                                .fill(Color(NSColor.separatorColor).opacity(0.18))
                        )

                        ScrollViewReader { proxy in
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 4) {
                                    ForEach(Array(session.nestedStack.enumerated()), id: \.element.id) { stackIdx, crumb in
                                        Button {
                                            Task { await session.popToNestedArchive(at: stackIdx, directoryPath: "") }
                                        } label: {
                                            HStack(spacing: 3) {
                                                Image(systemName: "doc.zipper")
                                                    .font(.system(size: 10))
                                                    .foregroundStyle(.orange)
                                                Text(crumb.displayName)
                                                    .font(.system(size: 11, weight: .medium))
                                                    .foregroundStyle(.secondary)
                                            }
                                        }
                                        .buttonStyle(.plain)
                                        .help("返回外层压缩包「\(crumb.displayName)」根目录")

                                        if !crumb.directoryPath.isEmpty {
                                            let parentSegs = crumb.directoryPath.split(separator: "/").map(String.init)
                                            ForEach(Array(parentSegs.enumerated()), id: \.offset) { pIdx, pSeg in
                                                let pSegPath = parentSegs[0...pIdx].joined(separator: "/")
                                                Image(systemName: "chevron.right")
                                                    .font(.system(size: 8, weight: .semibold))
                                                    .foregroundStyle(Color(NSColor.tertiaryLabelColor))

                                                Button {
                                                    Task { await session.popToNestedArchive(at: stackIdx, directoryPath: pSegPath) }
                                                } label: {
                                                    Text(pSeg)
                                                        .font(.system(size: 11, weight: .medium))
                                                        .foregroundStyle(.secondary)
                                                }
                                                .buttonStyle(.plain)
                                            }
                                        }

                                        Image(systemName: "chevron.right")
                                            .font(.system(size: 8, weight: .semibold))
                                            .foregroundStyle(Color(NSColor.tertiaryLabelColor))
                                    }

                                    Button {
                                        session.navigateToDirectory("")
                                    } label: {
                                        Text(session.currentArchiveURL?.lastPathComponent ?? "归档")
                                            .font(.system(size: 11, weight: .semibold))
                                            .foregroundStyle(.primary)
                                    }
                                    .buttonStyle(.plain)
                                    .id("capsule-crumb-root")

                                    if !session.currentDirectoryPath.isEmpty {
                                        let segments = session.currentDirectoryPath.split(separator: "/").map(String.init)
                                        ForEach(Array(segments.enumerated()), id: \.offset) { idx, seg in
                                            let segPath = segments[0...idx].joined(separator: "/")
                                            Image(systemName: "chevron.right")
                                                .font(.system(size: 8, weight: .semibold))
                                                .foregroundStyle(Color(NSColor.tertiaryLabelColor))

                                            Button {
                                                session.navigateToDirectory(segPath)
                                            } label: {
                                                Text(seg)
                                                    .font(.system(size: 11, weight: .medium))
                                                    .foregroundStyle(.primary)
                                            }
                                            .buttonStyle(.plain)
                                            .id("capsule-crumb-\(idx)")
                                        }
                                    }

                                    Color.clear
                                        .frame(width: 1, height: 1)
                                        .id("capsule-crumb-trailing-anchor")
                                }
                                .padding(.vertical, 2)
                            }
                            .onChange(of: session.currentDirectoryPath) {
                                withAnimation(.easeOut(duration: 0.2)) {
                                    proxy.scrollTo("capsule-crumb-trailing-anchor", anchor: .trailing)
                                }
                            }
                            .onChange(of: session.nestedStack.count) {
                                withAnimation(.easeOut(duration: 0.2)) {
                                    proxy.scrollTo("capsule-crumb-trailing-anchor", anchor: .trailing)
                                }
                            }
                            .onAppear {
                                DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
                                    proxy.scrollTo("capsule-crumb-trailing-anchor", anchor: .trailing)
                                }
                            }
                        }

                        if session.currentDescriptor?.format == .dmg {
                            Button {
                                session.openCurrentDMGWithSystemMounter()
                            } label: {
                                Label("系统挂载", systemImage: "externaldrive.badge.plus")
                                    .font(.system(size: 10.5, weight: .medium))
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                            .help("使用系统原生方式装载此磁盘映像")

                            if session.diskImagePresentation?.applicationBundleEntries.isEmpty == false {
                                Picker("", selection: $session.dmgViewMode) {
                                    Text("画布").tag(ArchiveBrowsingSession.DMGViewMode.canvas)
                                    Text("列表").tag(ArchiveBrowsingSession.DMGViewMode.list)
                                }
                                .labelsHidden()
                                .pickerStyle(.segmented)
                                .controlSize(.small)
                                .frame(width: 96)
                            }
                        }
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(Color(NSColor.controlBackgroundColor).opacity(prefs.useLiquidGlass ? 0.45 : 0.7))

                    Divider()
                }

                // Main Content Area
                if session.currentDescriptor?.format == .dmg && session.diskImagePresentation?.applicationBundleEntries.isEmpty == false && session.dmgViewMode == .canvas {
                    DiskImageIconCanvasView(session: session)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if session.isBusy && session.displayedEntries.isEmpty {
                    VStack(spacing: 10) {
                        Spacer()
                        ProgressView()
                            .controlSize(.regular)
                        Text(session.statusMessage)
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 24)
                        Spacer()
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if let errorMsg = session.lastLoadError, session.displayedEntries.isEmpty {
                    VStack(spacing: 10) {
                        Spacer()
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(.system(size: 32))
                            .foregroundStyle(.orange)
                        Text("归档载入未完成")
                            .font(.system(size: 13, weight: .semibold))
                        Text(errorMsg)
                            .font(.system(size: 11.5))
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 24)
                        if let currentURL = session.currentArchiveURL {
                            Button("重新尝试载入") {
                                Task { await session.openArchive(at: currentURL) }
                            }
                            .buttonStyle(.borderedProminent)
                            .controlSize(.small)
                            .padding(.top, 2)
                        }
                        Spacer()
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if session.displayedEntries.isEmpty {
                    VStack(spacing: 10) {
                        Spacer()
                        Image(systemName: session.totalIndexedCount > 0 ? "folder.badge.gearshape" : "folder.badge.questionmark")
                            .font(.system(size: 30))
                            .foregroundStyle(Color(NSColor.tertiaryLabelColor))
                        Text(session.totalIndexedCount > 0 ? "当前层级无直接条目 (共 \(session.totalIndexedCount) 个项目)" : "当前目录为空")
                            .font(.system(size: 12.5, weight: .medium))
                            .foregroundStyle(.secondary)
                        if session.totalIndexedCount > 0 {
                            Button("在完整工作区查看全部") {
                                session.windowMode = .completeDesk
                            }
                            .buttonStyle(.borderedProminent)
                            .controlSize(.small)
                        }
                        Spacer()
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    ScrollViewReader { proxy in
                        ScrollView {
                            LazyVStack(spacing: 2) {
                                ForEach(session.displayedEntries) { entry in
                                    CapsuleEntryRowView(
                                        entry: entry,
                                        session: session,
                                        isSelected: session.selectedEntryID == entry.id,
                                        allowsEditing: prefs.capsuleWindowAllowEditing
                                    )
                                }
                            }
                            .id("capsule-entries-\(session.currentArchiveURL?.path ?? "")-\(session.indexRevision)-\(session.currentDirectoryPath)-\(prefs.capsuleWindowAllowEditing)")
                            .padding(.horizontal, 8)
                            .padding(.vertical, 6)
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .onChange(of: session.selectedEntryID) { _, newID in
                            if let id = newID {
                                withAnimation(.easeInOut(duration: 0.15)) {
                                    proxy.scrollTo(id, anchor: nil)
                                }
                            }
                        }
                    }
                }

                Divider()

                // Plan 1 Native Docked Bottom Action Bar
                HStack(spacing: 8) {
                    if session.currentDescriptor?.format == .dmg {
                        Text(prefs.capsuleWindowAllowEditing ? "DMG 磁盘映像" : "DMG 磁盘映像 · 只读")
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)

                        Spacer()

                        if let app = session.diskImagePresentation?.applicationBundleEntries.first {
                            Button {
                                Task {
                                    let msg = try? await PureActionsRouter.execute(action: .installApplication, for: app, session: session)
                                    session.statusMessage = msg ?? "已完成安装"
                                }
                            } label: {
                                HStack(spacing: 5) {
                                    Image(systemName: "arrow.down.app.fill")
                                        .font(.system(size: 11))
                                    Text("安装应用")
                                        .font(.system(size: 11.5, weight: .semibold))
                                        .fixedSize(horizontal: true, vertical: false)
                                    Text("↩")
                                        .font(.system(size: 9.5, weight: .semibold))
                                        .padding(.horizontal, 4)
                                        .padding(.vertical, 0.5)
                                        .background(Color.white.opacity(0.22))
                                        .clipShape(RoundedRectangle(cornerRadius: 3, style: .continuous))
                                }
                            }
                            .buttonStyle(.borderedProminent)
                            .controlSize(.small)
                            .keyboardShortcut(.return, modifiers: [])
                        }
                    } else {
                        // Left slot dedicated exclusively to Pure Actions (or quiet item count fallback)
                        if let entry = session.selectedEntryPreview?.entry ?? (session.selectedEntryID.flatMap { selID in session.displayedEntries.first(where: { $0.id == selID }) }),
                           let prime = PureActionsRouter.resolveActions(for: entry).first {
                            Button {
                                Task {
                                    let msg = try? await PureActionsRouter.execute(action: prime.kind, for: entry, session: session)
                                    session.statusMessage = msg ?? "已完成 \(prime.title)"
                                }
                            } label: {
                                ViewThatFits(in: .horizontal) {
                                    HStack(spacing: 4) {
                                        Image(systemName: prime.systemImage.isEmpty ? "bolt.fill" : prime.systemImage)
                                            .font(.system(size: 10.5, weight: .semibold))
                                            .foregroundStyle(Color.accentColor)
                                        Text(prime.title)
                                            .font(.system(size: 11.5, weight: .semibold))
                                            .lineLimit(1)
                                            .fixedSize(horizontal: true, vertical: false)
                                    }
                                    HStack(spacing: 4) {
                                        Image(systemName: prime.systemImage.isEmpty ? "bolt.fill" : prime.systemImage)
                                            .font(.system(size: 10.5, weight: .semibold))
                                            .foregroundStyle(Color.accentColor)
                                        Text(compactActionTitle(prime.title))
                                            .font(.system(size: 11.5, weight: .semibold))
                                            .lineLimit(1)
                                            .fixedSize(horizontal: true, vertical: false)
                                    }
                                    Image(systemName: prime.systemImage.isEmpty ? "bolt.fill" : prime.systemImage)
                                        .font(.system(size: 11, weight: .semibold))
                                        .foregroundStyle(Color.accentColor)
                                }
                                .foregroundStyle(.primary)
                                .padding(.horizontal, 9)
                                .frame(height: 24)
                                .background(
                                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                                        .fill(Color.accentColor.opacity(0.14))
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                                        .stroke(Color.accentColor.opacity(0.45), lineWidth: 0.5)
                                )
                            }
                            .buttonStyle(.plain)
                            .help("智能操作：\(prime.title)")
                            .layoutPriority(1)
                        } else {
                            Text("\(session.displayedEntries.count) 个项目\(prefs.capsuleWindowAllowEditing ? "" : " · 只读")")
                                .font(.system(size: 11))
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }

                        Spacer(minLength: 6)

                        Button {
                            session.toggleQuickLookForSelected()
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: "eye")
                                    .font(.system(size: 11))
                                Text("预览")
                                    .font(.system(size: 11.5, weight: .medium))
                                    .fixedSize(horizontal: true, vertical: false)
                            }
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                        .help("快速预览 (空格)")
                        .keyboardShortcut(.space, modifiers: [])

                        ExtractAllSplitButton(session: session, showsReturnBadge: true)
                    }
                }
                .padding(.horizontal, 12)
                .frame(height: 40)
                .background(Color(NSColor.windowBackgroundColor).opacity(prefs.useLiquidGlass ? 0.65 : 1.0))
            }
        }
        .frame(minWidth: 360, maxWidth: .infinity, minHeight: 340, maxHeight: .infinity)
        .sheet(isPresented: $session.isShowingRenameSheet) {
            ArchiveEntryRenameSheet(session: session)
        }
        .background(
            Button("") {
                Task { await session.reloadArchiveInPlace() }
            }
            .keyboardShortcut("r", modifiers: .command)
            .opacity(0)
            .allowsHitTesting(false)
        )
        .background(
            Button("") {
                guard prefs.capsuleWindowAllowEditing else { return }
                guard !session.isShowingRenameSheet && !session.isShowingPasswordPrompt else { return }
                session.stageDeleteSelected()
            }
            .keyboardShortcut(.delete, modifiers: [])
            .opacity(0)
            .allowsHitTesting(false)
        )
        .background(
            Button("") {
                guard prefs.capsuleWindowAllowEditing && session.currentDescriptor?.format != .dmg else { return }
                guard !session.isShowingRenameSheet && !session.isShowingPasswordPrompt else { return }
                if let found = session.selectedEntryPreview?.entry ?? (session.selectedEntryID.flatMap { selID in session.displayedEntries.first(where: { $0.id == selID }) }) {
                    session.promptRename(for: found)
                }
            }
            .keyboardShortcut(.return, modifiers: [])
            .opacity(0)
            .allowsHitTesting(false)
        )
    }

    private func compactActionTitle(_ title: String) -> String {
        if title.contains("解压") { return "解压" }
        if title.contains("安装") { return "安装" }
        if title.contains("打开") { return "打开" }
        return title
    }

    private func fileIconName(for entry: ArchiveEntry) -> String {
        let ext = (entry.name as NSString).pathExtension.lowercased()
        if ext == "pdf" { return "doc.richtext" }
        if ["png", "jpg", "jpeg", "webp"].contains(ext) { return "photo" }
        return "doc.text"
    }
}

// MARK: - 3. Screen 3: 标准工作区窗口 (Full Desk Window)

public struct CompleteDeskView: View {
    @ObservedObject var session: ArchiveBrowsingSession
    @Environment(\.colorScheme) private var colorScheme
    @State private var isSearching: Bool = false

    public var body: some View {
        VStack(spacing: 0) {
            // Unified Native macOS Toolbar (aligned beside traffic lights)
            HStack(spacing: 8) {
                Color.clear
                    .frame(width: 66, height: 1)

                Image(systemName: "doc.zipper")
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(Color.accentColor)

                Text("\(session.currentArchiveURL?.lastPathComponent ?? "未命名归档")")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                    .truncationMode(.middle)

                Spacer(minLength: 10)

                // Native Segmented View Mode Picker [Icons | List | Columns]
                Picker("", selection: $session.viewMode) {
                    ForEach(DeskViewMode.allCases) { mode in
                        Text(L10n.t(mode.rawValue)).tag(mode)
                    }
                }
                .labelsHidden()
                .pickerStyle(.segmented)
                .controlSize(.small)
                .frame(width: 156)

                Divider()
                    .frame(height: 16)
                    .padding(.horizontal, 2)

                // Delete (Staged Delete)
                Button {
                    session.stageDeleteSelected()
                } label: {
                    Image(systemName: "trash")
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundStyle(session.selectedEntryID != nil ? Color.red : Color(NSColor.tertiaryLabelColor))
                        .frame(width: 26, height: 26)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(session.selectedEntryID == nil)
                .help("从归档中删除选定条目 (可按 ⌘Z 撤销)")

                // Add external files/folders
                Button {
                    promptAddFiles()
                } label: {
                    Image(systemName: "plus")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(.primary)
                        .frame(width: 26, height: 26)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("添加外部文件或文件夹至当前目录...")

                // Save pending changes (⌘S)
                Button {
                    Task {
                        await session.savePendingChanges()
                    }
                } label: {
                    ZStack(alignment: .topTrailing) {
                        FloppyDiskIcon()
                            .foregroundStyle(session.hasUnsavedChanges ? Color.accentColor : Color(NSColor.secondaryLabelColor).opacity(0.65))
                            .frame(width: 26, height: 26)
                            .background(
                                RoundedRectangle(cornerRadius: 5.5, style: .continuous)
                                    .fill(session.hasUnsavedChanges ? Color.accentColor.opacity(0.14) : Color.clear)
                            )

                        if session.hasUnsavedChanges {
                            Circle()
                                .fill(Color.accentColor)
                                .frame(width: 5.5, height: 5.5)
                                .offset(x: -3, y: 3)
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(!session.hasUnsavedChanges || session.isBusy)
                .help(session.hasUnsavedChanges ? "保存所有修改到压缩包 (⌘S)" : "无未保存的修改")

                // Collapsible Native Search Field
                if isSearching {
                    HStack(spacing: 5) {
                        Image(systemName: "magnifyingglass")
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                        TextField("搜索条目...", text: $session.searchQuery)
                            .textFieldStyle(.plain)
                            .font(.system(size: 12))
                            .frame(width: 128)
                        Button {
                            session.searchQuery = ""
                            isSearching = false
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .font(.system(size: 11.5))
                                .foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(.horizontal, 7)
                    .frame(height: 24)
                    .background(Color(NSColor.textBackgroundColor))
                    .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .stroke(Color(NSColor.separatorColor).opacity(0.65), lineWidth: 0.5)
                    )
                } else {
                    Button {
                        isSearching = true
                    } label: {
                        Image(systemName: "magnifyingglass")
                            .font(.system(size: 12.5, weight: .medium))
                            .foregroundStyle(.primary)
                            .frame(width: 26, height: 26)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .help("搜索条目")
                }

                Divider()
                    .frame(height: 16)
                    .padding(.horizontal, 2)

                // Plan 1: Window Controls (Pin + Collapse to Capsule)
                Button {
                    session.isPinnedOnTop.toggle()
                } label: {
                    Image(systemName: session.isPinnedOnTop ? "pin.fill" : "pin")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(session.isPinnedOnTop ? Color.accentColor : .secondary)
                        .frame(width: 26, height: 26)
                        .background(
                            RoundedRectangle(cornerRadius: 5.5, style: .continuous)
                                .fill(session.isPinnedOnTop ? Color.accentColor.opacity(0.14) : Color.clear)
                        )
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(session.isPinnedOnTop ? "取消窗口置顶" : "置顶当前窗口")

                Button {
                    session.toggleWindowMode()
                } label: {
                    Image(systemName: "arrow.down.right.and.arrow.up.left")
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(.secondary)
                        .frame(width: 26, height: 26)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("收起为 Pure Capsule 胶囊浮窗")
            }
            .padding(.horizontal, 12)
            .frame(height: 44)
            .background(Color(NSColor.windowBackgroundColor))

            Divider()

            // Main 2-Column Body: File Browser + Permanent Right Inspector (No Left Sidebar)
            HStack(spacing: 0) {
                VStack(spacing: 0) {
                    // Navigation Breadcrumb Strip: < > ^ + Breadcrumbs (with nested archive chain)
                    HStack(spacing: 8) {
                        HStack(spacing: 2) {
                            Button {
                                session.navigateUp()
                            } label: {
                                Image(systemName: "chevron.left")
                                    .font(.system(size: 10.5, weight: .semibold))
                                    .foregroundStyle(!session.canNavigateUp ? Color(NSColor.tertiaryLabelColor) : .primary)
                                    .frame(width: 22, height: 20)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .disabled(!session.canNavigateUp)
                            .help("返回上一级目录或外层压缩包")

                            Button {} label: {
                                Image(systemName: "chevron.right")
                                    .font(.system(size: 10.5, weight: .semibold))
                                    .foregroundStyle(Color(NSColor.tertiaryLabelColor))
                                    .frame(width: 22, height: 20)
                            }
                            .buttonStyle(.plain)
                            .disabled(true)

                            Button {
                                session.navigateUp()
                            } label: {
                                Image(systemName: "chevron.up")
                                    .font(.system(size: 10.5, weight: .semibold))
                                    .foregroundStyle(!session.canNavigateUp ? Color(NSColor.tertiaryLabelColor) : .primary)
                                    .frame(width: 22, height: 20)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .disabled(!session.canNavigateUp)
                            .help("向上返回")
                        }
                        .padding(1)
                        .background(
                            RoundedRectangle(cornerRadius: 5, style: .continuous)
                                .fill(Color(NSColor.separatorColor).opacity(0.18))
                        )

                        ScrollViewReader { proxy in
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 5) {
                                    ForEach(Array(session.nestedStack.enumerated()), id: \.element.id) { stackIdx, crumb in
                                        Button {
                                            Task { await session.popToNestedArchive(at: stackIdx, directoryPath: "") }
                                        } label: {
                                            HStack(spacing: 4) {
                                                Image(systemName: "doc.zipper")
                                                    .font(.system(size: 10.5))
                                                    .foregroundStyle(.orange)
                                                Text(crumb.displayName)
                                                    .font(.system(size: 11.5, weight: .medium))
                                                    .foregroundStyle(.secondary)
                                            }
                                        }
                                        .buttonStyle(.plain)
                                        .help("返回外层压缩包「\(crumb.displayName)」根目录")

                                        if !crumb.directoryPath.isEmpty {
                                            let parentSegs = crumb.directoryPath.split(separator: "/").map(String.init)
                                            ForEach(Array(parentSegs.enumerated()), id: \.offset) { pIdx, pSeg in
                                                let pSegPath = parentSegs[0...pIdx].joined(separator: "/")
                                                Image(systemName: "chevron.right")
                                                    .font(.system(size: 8.5, weight: .semibold))
                                                    .foregroundStyle(Color(NSColor.tertiaryLabelColor))

                                                Button {
                                                    Task { await session.popToNestedArchive(at: stackIdx, directoryPath: pSegPath) }
                                                } label: {
                                                    Text(pSeg)
                                                        .font(.system(size: 11.5, weight: .medium))
                                                        .foregroundStyle(.secondary)
                                                }
                                                .buttonStyle(.plain)
                                            }
                                        }

                                        Image(systemName: "chevron.right")
                                            .font(.system(size: 8.5, weight: .semibold))
                                            .foregroundStyle(Color(NSColor.tertiaryLabelColor))
                                    }

                                    Button {
                                        session.navigateToDirectory("")
                                    } label: {
                                        Text(session.currentArchiveURL?.lastPathComponent ?? "归档")
                                            .font(.system(size: 11.5, weight: .semibold))
                                            .foregroundStyle(.primary)
                                    }
                                    .buttonStyle(.plain)
                                    .id("desk-crumb-root")

                                    if !session.currentDirectoryPath.isEmpty {
                                        let segments = session.currentDirectoryPath.split(separator: "/").map(String.init)
                                        ForEach(Array(segments.enumerated()), id: \.offset) { idx, seg in
                                            let segPath = segments[0...idx].joined(separator: "/")

                                            Image(systemName: "chevron.right")
                                                .font(.system(size: 8.5, weight: .semibold))
                                                .foregroundStyle(Color(NSColor.tertiaryLabelColor))

                                            Button {
                                                session.navigateToDirectory(segPath)
                                            } label: {
                                                Text(seg)
                                                    .font(.system(size: 11.5, weight: .medium))
                                                    .foregroundStyle(.primary)
                                            }
                                            .buttonStyle(.plain)
                                            .id("desk-crumb-\(idx)")
                                        }
                                    }

                                    Color.clear
                                        .frame(width: 1, height: 1)
                                        .id("desk-crumb-trailing-anchor")
                                }
                                .padding(.vertical, 2)
                            }
                            .onChange(of: session.currentDirectoryPath) {
                                withAnimation(.easeOut(duration: 0.2)) {
                                    proxy.scrollTo("desk-crumb-trailing-anchor", anchor: .trailing)
                                }
                            }
                            .onChange(of: session.nestedStack.count) {
                                withAnimation(.easeOut(duration: 0.2)) {
                                    proxy.scrollTo("desk-crumb-trailing-anchor", anchor: .trailing)
                                }
                            }
                            .onAppear {
                                proxy.scrollTo("desk-crumb-trailing-anchor", anchor: .trailing)
                            }
                        }

                        Spacer(minLength: 4)
                    }
                    .padding(.horizontal, 12)
                    .frame(height: 32)
                    .background(Color(NSColor.controlBackgroundColor).opacity(0.65))

                    Divider()

                    // Dynamic View Mode Switcher
                    switch session.viewMode {
                    case .columns:
                        if !session.searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                            ColumnSearchResultsView(session: session)
                        } else {
                            EntryColumnBrowserView(session: session)
                        }
                    case .icons:
                        EntryIconGridView(session: session)
                    case .list:
                        HStack {
                            Text("名称")
                                .font(.system(size: 11.5, weight: .semibold))
                                .foregroundStyle(.secondary)
                            Spacer()
                            Text("大小")
                                .font(.system(size: 11.5, weight: .semibold))
                                .foregroundStyle(.secondary)
                                .frame(width: 96, alignment: .leading)
                            Text("修改时间")
                                .font(.system(size: 11.5, weight: .semibold))
                                .foregroundStyle(.secondary)
                                .frame(width: 168, alignment: .leading)
                        }
                        .padding(.horizontal, 18)
                        .padding(.vertical, 6)
                        .background(colorScheme == .dark ? Color(NSColor.windowBackgroundColor) : Color(NSColor.textBackgroundColor))

                        Divider()

                        ScrollViewReader { proxy in
                            ScrollView {
                                LazyVStack(spacing: 1) {
                                    ForEach(session.displayedEntries) { entry in
                                        let isSelected = session.selectedEntryID == entry.id
                                        HStack {
                                            HStack(spacing: 9) {
                                                ArchiveEntryRowIconView(entry: entry)

                                                VStack(alignment: .leading, spacing: 1.5) {
                                                    Text(entry.name)
                                                        .font(.system(size: 12.5, weight: .medium))
                                                        .foregroundStyle(isSelected ? .white : .primary)
                                                        .lineLimit(1)

                                                    if !session.searchQuery.isEmpty {
                                                        let parent = (entry.path as NSString).deletingLastPathComponent
                                                        Text(parent.isEmpty ? "根目录" : parent)
                                                            .font(.system(size: 10.5))
                                                            .foregroundStyle(isSelected ? Color.white.opacity(0.85) : Color.secondary)
                                                            .lineLimit(1)
                                                    }
                                                }
                                            }

                                            Spacer()

                                            Text(entry.type == .directory ? "--" : ByteCountFormatter.string(fromByteCount: entry.uncompressedSize, countStyle: .file))
                                                .font(.system(size: 11.5, design: .monospaced))
                                                .foregroundStyle(isSelected ? .white.opacity(0.9) : .secondary)
                                                .frame(width: 96, alignment: .leading)

                                            Text(entryDateFormatted(entry: entry))
                                                .font(.system(size: 11.5, design: .monospaced))
                                                .foregroundStyle(isSelected ? .white.opacity(0.9) : .secondary)
                                                .frame(width: 168, alignment: .leading)
                                        }
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 6)
                                        .background(
                                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                                .fill(isSelected ? Color.accentColor : Color.clear)
                                        )
                                        .contentShape(Rectangle())
                                        .id(entry.id)
                                        .onHover { isHovered in
                                            HoverPreviewCoordinator.shared.onRowHover(entry: entry, isHovered: isHovered, session: session)
                                        }
                                        .onDrag {
                                            ArchiveDragExportManager.shared.itemProvider(for: entry, session: session)
                                        }
                                        .onTapGesture(count: 2) {
                                            session.handleDoubleClick(on: entry)
                                        }
                                        .onTapGesture(count: 1) {
                                            session.selectEntry(entry)
                                        }
                                        .contextMenu {
                                            if entry.isNestedArchive {
                                                Button {
                                                    Task { await session.openNestedArchive(entry: entry) }
                                                } label: {
                                                    Label("进入内部压缩包浏览", systemImage: "arrow.right.doc.on.clipboard")
                                                }

                                                Button {
                                                    Task { await session.extractNestedArchiveEntryDirectly(entry) }
                                                } label: {
                                                    Label("直接解压内部压缩包到同名文件夹", systemImage: "square.stack.3d.down.right")
                                                }

                                                Divider()
                                            }

                                            Button {
                                                session.selectEntry(entry)
                                                session.toggleQuickLookForSelected()
                                            } label: {
                                                Label("系统快速预览 (空格)", systemImage: "eye")
                                            }

                                            Button {
                                                session.selectEntry(entry)
                                                session.copySelectedEntry()
                                            } label: {
                                                Label("拷贝 (⌘C)", systemImage: "doc.on.doc")
                                            }

                                            Button {
                                                session.selectEntry(entry)
                                                session.duplicateSelectedEntry()
                                            } label: {
                                                Label("创建副本 (⌘D)", systemImage: "plus.square.on.square")
                                            }

                                            Button {
                                                session.pasteFromClipboard()
                                            } label: {
                                                Label("粘贴至此 (⌘V)", systemImage: "doc.on.clipboard")
                                            }

                                            Button {
                                                session.promptRename(for: entry)
                                            } label: {
                                                Label("重命名... (Return)", systemImage: "pencil")
                                            }

                                            Divider()

                                            let actions = PureActionsRouter.resolveActions(for: entry)
                                            ForEach(actions) { act in
                                                Button {
                                                    Task {
                                                        let msg = try? await PureActionsRouter.execute(action: act.kind, for: entry, session: session)
                                                        session.statusMessage = msg ?? "已执行 \(act.title)"
                                                    }
                                                } label: {
                                                    Label(act.title, systemImage: act.systemImage)
                                                }
                                            }

                                            Divider()

                                            Button(role: .destructive) {
                                                session.stageDelete(entries: [entry])
                                            } label: {
                                                Label("从归档中删除", systemImage: "trash")
                                            }
                                        }
                                    }
                                }
                                .padding(.horizontal, 8)
                                .padding(.vertical, 6)
                            }
                            .background(colorScheme == .dark ? Color(NSColor.windowBackgroundColor) : Color(NSColor.textBackgroundColor))
                            .onChange(of: session.selectedEntryID) { _, newID in
                                if let id = newID {
                                    withAnimation(.easeInOut(duration: 0.15)) {
                                        proxy.scrollTo(id, anchor: nil)
                                    }
                                }
                            }
                        }
                    }

                    Divider()

                    // Plan 1 Native Docked Bottom Action Bar
                    HStack(spacing: 10) {
                        if session.currentDescriptor?.format != .dmg,
                           let entry = session.selectedEntryPreview?.entry ?? (session.selectedEntryID.flatMap { selID in session.displayedEntries.first(where: { $0.id == selID }) }),
                           let prime = PureActionsRouter.resolveActions(for: entry).first {
                            Button {
                                Task {
                                    let msg = try? await PureActionsRouter.execute(action: prime.kind, for: entry, session: session)
                                    session.statusMessage = msg ?? "已完成"
                                }
                            } label: {
                                HStack(spacing: 5) {
                                    Image(systemName: prime.systemImage.isEmpty ? "bolt.fill" : prime.systemImage)
                                        .font(.system(size: 11, weight: .semibold))
                                        .foregroundStyle(Color.accentColor)
                                    Text(prime.title)
                                        .font(.system(size: 11.5, weight: .semibold))
                                        .lineLimit(1)
                                }
                                .foregroundStyle(.primary)
                                .padding(.horizontal, 10)
                                .frame(height: 24)
                                .background(
                                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                                        .fill(Color.accentColor.opacity(0.14))
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                                        .stroke(Color.accentColor.opacity(0.45), lineWidth: 0.5)
                                )
                            }
                            .buttonStyle(.plain)
                            .help("智能操作：\(prime.title)")
                        } else {
                            Text("共 \(session.displayedEntries.count) 个项目")
                                .font(.system(size: 11.5))
                                .foregroundStyle(.secondary)
                        }

                        Spacer()

                        if session.currentDescriptor?.format == .dmg {
                            if let app = session.diskImagePresentation?.applicationBundleEntries.first {
                                Button {
                                    Task {
                                        let msg = try? await PureActionsRouter.execute(action: .installApplication, for: app, session: session)
                                        session.statusMessage = msg ?? "已完成安装"
                                    }
                                } label: {
                                    HStack(spacing: 5) {
                                        Image(systemName: "arrow.down.app.fill")
                                            .font(.system(size: 11))
                                        Text("安装应用")
                                            .font(.system(size: 11.5, weight: .semibold))
                                        Text("↩")
                                            .font(.system(size: 9.5, weight: .semibold))
                                            .padding(.horizontal, 4)
                                            .padding(.vertical, 0.5)
                                            .background(Color.white.opacity(0.22))
                                            .clipShape(RoundedRectangle(cornerRadius: 3, style: .continuous))
                                    }
                                }
                                .buttonStyle(.borderedProminent)
                                .controlSize(.small)
                                .keyboardShortcut(.return, modifiers: [])
                            }
                        } else {
                            Button {
                                session.toggleQuickLookForSelected()
                            } label: {
                                HStack(spacing: 4) {
                                    Image(systemName: "eye")
                                        .font(.system(size: 11))
                                    Text("预览")
                                        .font(.system(size: 11.5, weight: .medium))
                                        .fixedSize(horizontal: true, vertical: false)
                                    Text("空格")
                                        .font(.system(size: 9.5, weight: .medium))
                                        .foregroundStyle(.secondary)
                                        .padding(.horizontal, 4)
                                        .padding(.vertical, 0.5)
                                        .background(Color(NSColor.separatorColor).opacity(0.22))
                                        .clipShape(RoundedRectangle(cornerRadius: 3, style: .continuous))
                                }
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                            .help("快速预览 (空格)")
                            .keyboardShortcut(.space, modifiers: [])

                            ExtractAllSplitButton(session: session, showsReturnBadge: true)
                        }
                    }
                    .padding(.horizontal, 14)
                    .frame(height: 40)
                    .background(Color(NSColor.windowBackgroundColor))
                }

                // Permanent Right Inspector (290pt)
                Divider()
                inspectorPane
                    .frame(width: 290)
                    .background(Color(NSColor.windowBackgroundColor))
            }
        }
        .frame(minWidth: 860, maxWidth: .infinity, minHeight: 560, maxHeight: .infinity)
        .sheet(isPresented: $session.isShowingRenameSheet) {
            ArchiveEntryRenameSheet(session: session)
        }
        .background(
            Button("") {
                Task { await session.reloadArchiveInPlace() }
            }
            .keyboardShortcut("r", modifiers: .command)
            .opacity(0)
            .allowsHitTesting(false)
        )
        .background(
            Button("") {
                session.undo()
            }
            .keyboardShortcut("z", modifiers: .command)
            .opacity(0)
            .allowsHitTesting(false)
        )
        .background(
            Button("") {
                session.redo()
            }
            .keyboardShortcut("z", modifiers: [.command, .shift])
            .opacity(0)
            .allowsHitTesting(false)
        )
        .background(
            Button("") {
                if session.hasUnsavedChanges {
                    Task { await session.savePendingChanges() }
                }
            }
            .keyboardShortcut("s", modifiers: .command)
            .opacity(0)
            .allowsHitTesting(false)
        )
        .background(
            Button("") {
                guard !session.isShowingRenameSheet && !session.isShowingPasswordPrompt else { return }
                if let found = session.selectedEntryPreview?.entry ?? (session.selectedEntryID.flatMap { selID in session.displayedEntries.first(where: { $0.id == selID }) }) {
                    session.promptRename(for: found)
                }
            }
            .keyboardShortcut(.return, modifiers: [])
            .opacity(0)
            .allowsHitTesting(false)
        )
        .background(
            Button("") {
                session.copySelectedEntry()
            }
            .keyboardShortcut("c", modifiers: .command)
            .opacity(0)
            .allowsHitTesting(false)
        )
        .background(
            Button("") {
                session.duplicateSelectedEntry()
            }
            .keyboardShortcut("d", modifiers: .command)
            .opacity(0)
            .allowsHitTesting(false)
        )
        .background(
            Button("") {
                session.pasteFromClipboard()
            }
            .keyboardShortcut("v", modifiers: .command)
            .opacity(0)
            .allowsHitTesting(false)
        )
        .background(
            Button("") {
                guard !session.isShowingRenameSheet && !session.isShowingPasswordPrompt else { return }
                session.stageDeleteSelected()
            }
            .keyboardShortcut(.delete, modifiers: [])
            .opacity(0)
            .allowsHitTesting(false)
        )
    }

    private var pureActionLabel: String {
        if let entry = session.selectedEntryPreview?.entry ?? (session.selectedEntryID.flatMap { selID in session.displayedEntries.first(where: { $0.id == selID }) }) {
            let actions = PureActionsRouter.resolveActions(for: entry)
            return actions.first?.title ?? "打开文件"
        }
        return "打开文件"
    }

    private func displaySize(for entry: ArchiveEntry) -> String {
        if entry.type == .directory {
            if let descendants = try? session.entryIndex?.descendants(of: entry.path) {
                let size = descendants.filter { $0.type != .directory }.reduce(0) { $0 + $1.uncompressedSize }
                return ByteCountFormatter.string(fromByteCount: size, countStyle: .file)
            }
            return "--"
        }
        return ByteCountFormatter.string(fromByteCount: entry.uncompressedSize, countStyle: .file)
    }

    private func compactActionTitle(_ title: String) -> String {
        if title.contains("解压") { return "解压" }
        if title.contains("安装") { return "安装" }
        if title.contains("打开") { return "打开" }
        return title
    }

    private func fileIconName(for entry: ArchiveEntry) -> String {
        let ext = (entry.name as NSString).pathExtension.lowercased()
        if ext == "pdf" { return "doc.richtext" }
        if ["png", "jpg", "jpeg", "webp"].contains(ext) { return "photo" }
        return "doc.text"
    }

    private func entryDateFormatted(entry: ArchiveEntry) -> String {
        guard let date = entry.modifiedAt else { return "--" }
        return PureZipDateFormatter.entryListFormatter.string(from: date)
    }

    private func promptAddFiles() {
        NSApp.activate(ignoringOtherApps: true)
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = true
        panel.prompt = "添加至归档"
        if panel.runModal() == .OK, !panel.urls.isEmpty {
            Task { await session.addFilesToCurrentArchive(panel.urls) }
        }
    }

    // MARK: Right Inspector

    private var inspectorPane: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("项目详情")
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(.primary)
                .padding(.top, 24)
                .padding(.horizontal, 20)

            if let preview = session.selectedEntryPreview {
                if let nestedSummary = preview.nestedArchiveSummary {
                    // Nested Archive Live Inspection Card in Inspector
                    VStack(alignment: .leading, spacing: 10) {
                        HStack(spacing: 8) {
                            Image(systemName: "doc.zipper")
                                .font(.system(size: 16, weight: .bold))
                                .foregroundStyle(.orange)
                            VStack(alignment: .leading, spacing: 2) {
                                Text("内部压缩包透视")
                                    .font(.system(size: 12, weight: .bold))
                                    .foregroundStyle(.primary)
                                Text("\(nestedSummary.formatDisplayName) · 共 \(nestedSummary.totalEntryCount) 项 · \(ByteCountFormatter.string(fromByteCount: nestedSummary.totalUncompressedBytes, countStyle: .file))")
                                    .font(.system(size: 10.5))
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                        }

                        Divider()

                        if nestedSummary.topEntries.isEmpty {
                            Text("该嵌套压缩包为空或需要密码访问")
                                .font(.system(size: 11.5))
                                .foregroundStyle(.secondary)
                                .frame(maxWidth: .infinity, maxHeight: .infinity)
                        } else {
                            ScrollView {
                                VStack(alignment: .leading, spacing: 5) {
                                    ForEach(nestedSummary.topEntries) { item in
                                        HStack(spacing: 6) {
                                            Image(systemName: fileSystemIconName(for: item))
                                                .font(.system(size: 11))
                                                .foregroundStyle(fileSystemIconColor(for: item))
                                                .frame(width: 14)
                                            Text(item.path)
                                                .font(.system(size: 11))
                                                .foregroundStyle(.primary)
                                                .lineLimit(1)
                                                .truncationMode(.middle)
                                            Spacer()
                                            if item.type != .directory {
                                                Text(ByteCountFormatter.string(fromByteCount: item.uncompressedSize, countStyle: .file))
                                                    .font(.system(size: 10, design: .monospaced))
                                                    .foregroundStyle(.secondary)
                                            }
                                        }
                                    }
                                    if nestedSummary.totalEntryCount > nestedSummary.topEntries.count {
                                        Text("... 其余 \(nestedSummary.totalEntryCount - nestedSummary.topEntries.count) 个项目")
                                            .font(.system(size: 10.5))
                                            .foregroundStyle(.secondary)
                                            .padding(.top, 2)
                                    }
                                }
                            }
                        }

                        HStack(spacing: 8) {
                            Button("进入内部浏览") {
                                Task { await session.openNestedArchive(entry: preview.entry) }
                            }
                            .buttonStyle(.borderedProminent)
                            .controlSize(.small)
                            .frame(maxWidth: .infinity)

                            Button("直接解压") {
                                Task { await session.extractNestedArchiveEntryDirectly(preview.entry) }
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                            .help("直接将此内部压缩包解压到外部同名文件夹")
                        }
                    }
                    .padding(12)
                    .frame(height: 255)
                    .background(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(colorScheme == .dark ? Color(NSColor.controlBackgroundColor) : Color(NSColor.textBackgroundColor))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .stroke(Color(NSColor.separatorColor).opacity(0.45), lineWidth: 0.5)
                    )
                    .padding(.horizontal, 16)
                } else if let mediaURL = preview.mediaFileURL, let vData = preview.videoMetadata {
                    // Video Interactive Player in Inspector
                    InspectorVideoPlayerView(url: mediaURL, metadata: vData, entryName: preview.entry.name, session: session)
                        .id(mediaURL)
                        .padding(.horizontal, 16)
                } else if let mediaURL = preview.mediaFileURL, let aData = preview.audioMetadata {
                    // Audio Interactive Waveform Player in Inspector
                    InspectorAudioPlayerView(url: mediaURL, metadata: aData, entryName: preview.entry.name, session: session)
                        .id(mediaURL)
                } else {
                    // Large Card with Rendered Thumbnail Preview (Images, 3D, PDF, Text, Folders)
                    ZStack {
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(colorScheme == .dark ? Color(NSColor.controlBackgroundColor) : Color(NSColor.textBackgroundColor))
                            .overlay(
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .stroke(Color(NSColor.separatorColor).opacity(0.45), lineWidth: 0.5)
                            )

                        if let img = preview.image {
                            Image(nsImage: img)
                                .resizable()
                                .scaledToFit()
                                .padding(8)
                                .cornerRadius(6)
                        } else if let modelURL = preview.model3DURL {
                            Model3DPreviewView(fileURL: modelURL)
                                .cornerRadius(6)
                                .padding(4)
                        } else if preview.entry.type == .directory {
                            Image(nsImage: nativeFinderIcon(for: preview.entry, size: 84))
                                .resizable()
                                .scaledToFit()
                                .frame(width: 84, height: 84)
                        } else if let text = preview.textContent, !text.isEmpty {
                            MarkdownTextPreviewView(text: text)
                                .padding(10)
                                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                        } else {
                            VStack(spacing: 8) {
                                Image(nsImage: nativeFinderIcon(for: preview.entry, size: 68))
                                    .resizable()
                                    .scaledToFit()
                                    .frame(width: 68, height: 68)
                                Text(preview.entry.name)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                    .frame(height: 220)
                    .padding(.horizontal, 16)
                    .contentShape(Rectangle())
                    .onTapGesture {
                        session.toggleQuickLookForSelected()
                    }
                    .help("点击打开系统快速预览 (QuickLook)")
                }

                // Entry Info Details Below Card
                VStack(alignment: .leading, spacing: 6) {
                    if preview.audioMetadata == nil {
                        Text(preview.entry.name)
                            .font(.system(size: 15, weight: .bold))
                            .foregroundStyle(.primary)
                            .lineLimit(2)
                    }

                    Text(systemKind(for: preview.entry))
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                        .padding(.bottom, 12)

                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text("原始大小")
                                .font(.system(size: 13))
                                .foregroundStyle(.secondary)
                            Spacer()
                            Text(displaySize(for: preview.entry))
                                .font(.system(size: 13, weight: .medium, design: .monospaced))
                                .foregroundStyle(.primary)
                        }

                        if let vData = preview.videoMetadata {
                            HStack {
                                Text("视频规格")
                                    .font(.system(size: 13))
                                    .foregroundStyle(.secondary)
                                Spacer()
                                Text("\(vData.resolutionFormatted) · \(vData.codecName)")
                                    .font(.system(size: 13, weight: .medium))
                                    .foregroundStyle(.primary)
                            }
                        }

                        if let aData = preview.audioMetadata {
                            HStack {
                                Text("音频规格")
                                    .font(.system(size: 13))
                                    .foregroundStyle(.secondary)
                                Spacer()
                                Text(aData.specBadge)
                                    .font(.system(size: 13, weight: .medium))
                                    .foregroundStyle(.primary)
                            }
                        }

                        HStack {
                            Text("加密")
                                .font(.system(size: 13))
                                .foregroundStyle(.secondary)
                            Spacer()
                            Text(preview.entry.encrypted ? "是" : "否")
                                .font(.system(size: 13, weight: .medium))
                                .foregroundStyle(.primary)
                        }

                        HStack {
                            Text("修改日期")
                                .font(.system(size: 13))
                                .foregroundStyle(.secondary)
                            Spacer()
                            Text(entryDateFormatted(entry: preview.entry))
                                .font(.system(size: 13, design: .monospaced))
                                .foregroundStyle(.primary)
                        }
                    }
                }
                .padding(.horizontal, 20)
            } else if session.isLoadingEntryPreview {
                VStack(spacing: 12) {
                    Spacer()
                    ProgressView()
                        .controlSize(.regular)
                    Text("正在快速准备预览...")
                        .font(.system(size: 13))
                        .foregroundStyle(.secondary)
                    Spacer()
                }
                .frame(maxWidth: .infinity)
            } else {
                VStack(spacing: 14) {
                    Spacer()
                    Image(systemName: "archivebox")
                        .font(.system(size: 34))
                        .foregroundStyle(Color.accentColor.opacity(0.8))

                    if let archURL = session.currentArchiveURL {
                        VStack(spacing: 4) {
                            Text(archURL.lastPathComponent)
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(.primary)
                                .lineLimit(2)
                                .multilineTextAlignment(.center)
                            Text("共 \(session.totalIndexedCount) 项")
                                .font(.system(size: 11.5))
                                .foregroundStyle(.secondary)
                        }
                        .padding(.horizontal, 16)

                        Button {
                            Task { await session.testCurrentArchiveIntegrity() }
                        } label: {
                            Label("测试归档完整性", systemImage: "checkmark.shield")
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                        .padding(.top, 4)
                    } else {
                        Text("选中条目以查看项目详情")
                            .font(.system(size: 13))
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                }
                .frame(maxWidth: .infinity)
            }

            Spacer()
        }
    }

    private func typeDescription(for entry: ArchiveEntry) -> String {
        if entry.type == .directory { return "文件夹" }
        let ext = (entry.name as NSString).pathExtension.uppercased()
        if ext.isEmpty { return "文件" }
        return "\(ext) 文档"
    }
}

// MARK: - Column View Native Search Results

public struct ColumnSearchResultsView: View {
    @ObservedObject var session: ArchiveBrowsingSession
    @Environment(\.colorScheme) private var colorScheme

    public init(session: ArchiveBrowsingSession) {
        self.session = session
    }

    public var body: some View {
        VStack(spacing: 0) {
            // Search Header Indicator
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Color(red: 0.05, green: 0.48, blue: 0.98))

                Text("搜索结果: “\(session.searchQuery)”")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.primary)

                Text("共 \(session.displayedEntries.count) 项")
                    .font(.system(size: 11, weight: .medium))
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(colorScheme == .dark ? Color(white: 0.22) : Color(white: 0.88))
                    .cornerRadius(4)
                    .foregroundStyle(.secondary)

                Spacer()

                Text("双击或按回车可在分栏中直接定位")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)

                Button {
                    session.searchQuery = ""
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "xmark.circle.fill")
                        Text("清空搜索")
                    }
                    .font(.system(size: 11, weight: .medium))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3.5)
                    .background(colorScheme == .dark ? Color(white: 0.20) : Color(white: 0.90))
                    .clipShape(Capsule())
                    .foregroundStyle(.primary)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 8)
            .background(colorScheme == .dark ? Color(white: 0.12).opacity(0.7) : Color(white: 0.96))

            Divider()

            // Column Header
            HStack {
                Text("名称")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .frame(minWidth: 160, alignment: .leading)

                Spacer()

                Text("所在位置")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .frame(width: 220, alignment: .leading)

                Text("大小")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .frame(width: 90, alignment: .leading)

                Text("修改时间")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .frame(width: 140, alignment: .leading)

                Text("操作")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .frame(width: 88, alignment: .center)
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 6)

            Divider()

            if session.displayedEntries.isEmpty {
                VStack(spacing: 12) {
                    Spacer()
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 36))
                        .foregroundStyle(.secondary.opacity(0.6))
                    Text("未在归档中找到与 “\(session.searchQuery)” 匹配的条目")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(.secondary)
                    Spacer()
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(spacing: 2) {
                            ForEach(session.displayedEntries) { entry in
                                let isSelected = session.selectedEntryID == entry.id
                                HStack {
                                    HStack(spacing: 10) {
                                        ArchiveEntryRowIconView(entry: entry)

                                        Text(entry.name)
                                            .font(.system(size: 13, weight: .medium))
                                            .foregroundStyle(isSelected ? .white : .primary)
                                            .lineLimit(1)
                                    }
                                    .frame(minWidth: 160, alignment: .leading)

                                    Spacer()

                                    // Location path
                                    let parent = (entry.path as NSString).deletingLastPathComponent
                                    Text(parent.isEmpty ? "根目录" : parent)
                                        .font(.system(size: 11.5))
                                        .foregroundStyle(isSelected ? Color.white.opacity(0.85) : Color.secondary)
                                        .lineLimit(1)
                                        .truncationMode(.middle)
                                        .frame(width: 220, alignment: .leading)

                                    Text(entry.type == .directory ? "--" : ByteCountFormatter.string(fromByteCount: entry.uncompressedSize, countStyle: .file))
                                        .font(.system(size: 12, weight: .medium, design: .monospaced))
                                        .foregroundStyle(isSelected ? .white : .secondary)
                                        .frame(width: 90, alignment: .leading)

                                    Text(entryDateFormatted(entry: entry))
                                        .font(.system(size: 12, design: .monospaced))
                                        .foregroundStyle(isSelected ? .white : .secondary)
                                        .frame(width: 140, alignment: .leading)

                                    Button {
                                        session.revealInColumnBrowser(entry: entry)
                                    } label: {
                                        HStack(spacing: 3) {
                                            Image(systemName: "arrow.forward.to.line")
                                                .font(.system(size: 9.5))
                                            Text("分栏定位")
                                                .font(.system(size: 11, weight: .medium))
                                        }
                                        .padding(.horizontal, 7)
                                        .padding(.vertical, 3.5)
                                        .background(isSelected ? Color.white.opacity(0.25) : (colorScheme == .dark ? Color(white: 0.25) : Color(white: 0.90)))
                                        .cornerRadius(4)
                                        .foregroundStyle(isSelected ? .white : .primary)
                                    }
                                    .buttonStyle(.plain)
                                    .frame(width: 88, alignment: .center)
                                }
                                .padding(.horizontal, 14)
                                .padding(.vertical, 7)
                                .background(
                                    RoundedRectangle(cornerRadius: 6)
                                        .fill(isSelected ? Color.accentColor : Color.clear)
                                )
                                .contentShape(Rectangle())
                                .id(entry.id)
                                .onTapGesture(count: 2) {
                                    session.revealInColumnBrowser(entry: entry)
                                }
                                .onTapGesture(count: 1) {
                                    session.selectEntry(entry)
                                }
                                .onHover { isHovered in
                                    HoverPreviewCoordinator.shared.onRowHover(entry: entry, isHovered: isHovered, session: session)
                                }
                                .onDrag {
                                    ArchiveDragExportManager.shared.itemProvider(for: entry, session: session)
                                }
                                .contextMenu {
                                    Button {
                                        session.revealInColumnBrowser(entry: entry)
                                    } label: {
                                        Label("在分栏视图中定位", systemImage: "arrow.forward.to.line")
                                    }

                                    Divider()

                                    if entry.isNestedArchive {
                                        Button {
                                            Task { await session.openNestedArchive(entry: entry) }
                                        } label: {
                                            Label("进入内部压缩包浏览", systemImage: "arrow.right.doc.on.clipboard")
                                        }

                                        Button {
                                            Task { await session.extractNestedArchiveEntryDirectly(entry) }
                                        } label: {
                                            Label("直接解压内部压缩包到同名文件夹", systemImage: "square.stack.3d.down.right")
                                        }

                                        Divider()
                                    }

                                    Button {
                                        session.selectEntry(entry)
                                        session.toggleQuickLookForSelected()
                                    } label: {
                                        Label("系统快速预览 (空格)", systemImage: "eye")
                                    }

                                    Button {
                                        session.selectEntry(entry)
                                        session.copySelectedEntry()
                                    } label: {
                                        Label("拷贝 (⌘C)", systemImage: "doc.on.doc")
                                    }
                                }
                            }
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 6)
                    }
                }
            }
        }
    }

    private func entryDateFormatted(entry: ArchiveEntry) -> String {
        guard let date = entry.modifiedAt else { return "--" }
        return PureZipDateFormatter.entryListFormatter.string(from: date)
    }
}

// MARK: - Menu Bar Shelf View ("Pure Shelf Bar")

public struct MenuBarShelfView: View {
    @ObservedObject var session: ArchiveBrowsingSession
    @ObservedObject var prefs = PureZipPreferences.shared
    @Environment(\.colorScheme) private var colorScheme
    @State private var isTargeted: Bool = false
    @State private var isPinned: Bool = false

    public init(session: ArchiveBrowsingSession) {
        self.session = session
        _isPinned = State(initialValue: PureZipPreferences.shared.pureShelfKeepWindowPinned)
    }

    private var totalShelfSizeString: String {
        var total: Int64 = 0
        for url in session.shelfItems {
            if let attrs = try? FileManager.default.attributesOfItem(atPath: url.path),
               let sz = attrs[.size] as? Int64 {
                total += sz
            }
        }
        return ByteCountFormatter.string(fromByteCount: total, countStyle: .file)
    }

    public var body: some View {
        VStack(spacing: 0) {
            // Native Popover Top Header: Pure Shelf title + 4 borderless macOS icon controls
            HStack(spacing: 6) {
                Button {
                    session.openMainWindow()
                } label: {
                    Text("Pure Shelf")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.primary)
                }
                .buttonStyle(.plain)
                .help("点击打开主窗口")

                Spacer(minLength: 8)

                HStack(spacing: 2) {
                    Button {
                        session.openMainWindow()
                    } label: {
                        Image(systemName: "macwindow")
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundStyle(.secondary)
                            .frame(width: 24, height: 24)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .help("打开主窗口")

                    Button {
                        isPinned.toggle()
                        prefs.pureShelfKeepWindowPinned = isPinned
                        PureZipStatusItemController.shared?.setPinned(isPinned)
                    } label: {
                        Image(systemName: isPinned ? "pin.fill" : "pin")
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundStyle(isPinned ? Color.accentColor : .secondary)
                            .frame(width: 24, height: 24)
                            .background(
                                RoundedRectangle(cornerRadius: 5.5, style: .continuous)
                                    .fill(isPinned ? Color.accentColor.opacity(0.14) : Color.clear)
                            )
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .help(isPinned ? "取消浮窗固定" : "固定 Pure Shelf 浮窗")

                    Button {
                        session.openSettings(tab: .shelfActions)
                    } label: {
                        Image(systemName: "gearshape")
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundStyle(.secondary)
                            .frame(width: 24, height: 24)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .help("Pure Shelf 偏好设置...")

                    Button {
                        PureZipStatusItemController.shared?.closePopover()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(.secondary)
                            .frame(width: 24, height: 24)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .help("关闭浮窗")
                }
            }
            .padding(.horizontal, 12)
            .frame(height: 38)

            Divider()

            // Main Content / Drop Area
            Group {
                if session.shelfItems.isEmpty {
                    VStack(spacing: 8) {
                        Spacer()
                        Image(systemName: "tray.and.arrow.down")
                            .font(.system(size: 36, weight: .light))
                            .foregroundStyle(isTargeted ? Color.accentColor : .secondary)

                        Text(isTargeted ? "松手添加至 Pure Shelf" : "可从访达拖入文件，或点击添加")
                            .font(.system(size: 11.5, weight: isTargeted ? .semibold : .regular))
                            .foregroundStyle(isTargeted ? Color.accentColor : .secondary)
                        Spacer()
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(colorScheme == .dark ? Color.white.opacity(0.03) : Color.black.opacity(0.02))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .strokeBorder(
                                isTargeted ? Color.accentColor : Color(NSColor.separatorColor).opacity(0.65),
                                style: StrokeStyle(lineWidth: isTargeted ? 2 : 1, dash: isTargeted ? [] : [5, 4])
                            )
                    )
                    .padding(12)
                    .contentShape(Rectangle())
                    .onTapGesture {
                        promptAddFiles()
                    }
                } else {
                    ScrollView {
                        LazyVStack(spacing: 2) {
                            ForEach(session.shelfItems, id: \.self) { url in
                                HStack(spacing: 9) {
                                    Image(nsImage: NSWorkspace.shared.icon(forFile: url.path))
                                        .resizable()
                                        .frame(width: 20, height: 20)

                                    VStack(alignment: .leading, spacing: 1) {
                                        Text(url.lastPathComponent)
                                            .font(.system(size: 12, weight: .medium))
                                            .foregroundStyle(.primary)
                                            .lineLimit(1)

                                        Text(fileSizeString(for: url))
                                            .font(.system(size: 10.5))
                                            .foregroundStyle(.secondary)
                                    }

                                    Spacer()

                                    Button {
                                        session.removeFromShelf(url)
                                    } label: {
                                        Image(systemName: "xmark")
                                            .font(.system(size: 10, weight: .medium))
                                            .foregroundStyle(.secondary)
                                            .frame(width: 20, height: 20)
                                            .contentShape(Rectangle())
                                    }
                                    .buttonStyle(.plain)
                                }
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(
                                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                                        .fill(colorScheme == .dark ? Color.white.opacity(0.04) : Color.black.opacity(0.025))
                                )
                                .onDrag {
                                    makeShelfItemProvider(for: url)
                                }
                                .contextMenu {
                                    Button("在访达中显示") {
                                        NSWorkspace.shared.activateFileViewerSelecting([url])
                                    }
                                    Button("从暂存盒移出") {
                                        session.removeFromShelf(url)
                                    }
                                }
                            }
                        }
                        .padding(8)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .overlay(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .stroke(isTargeted ? Color.accentColor : Color.clear, lineWidth: 2)
                            .padding(4)
                    )
                }
            }
            .onDrop(of: [.fileURL], isTargeted: $isTargeted) { providers in
                handleDrop(providers: providers)
            }

            if !session.shelfItems.isEmpty {
                Divider()

                HStack(spacing: 8) {
                    Text("共 \(session.shelfItems.count) 项 (\(totalShelfSizeString))")
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(.secondary)

                    Spacer()

                    if session.isBusy {
                        HStack(spacing: 6) {
                            ProgressView()
                                .controlSize(.small)
                            if let frac = session.progressFraction, frac > 0 {
                                Text("\(Int(frac * 100))%")
                                    .font(.system(size: 11, weight: .medium, design: .monospaced))
                                    .foregroundStyle(.secondary)
                            } else {
                                Text("处理中...")
                                    .font(.system(size: 11))
                                    .foregroundStyle(.secondary)
                            }
                        }
                    } else {
                        Button("清空") {
                            session.clearShelf()
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)

                        Button("打包") {
                            session.quickPackageShelf()
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.small)
                    }
                }
                .padding(.horizontal, 12)
                .frame(height: 40)
                .background(Color(NSColor.windowBackgroundColor).opacity(0.5))
            }
        }
        .frame(width: 350, height: 350)
        .contextMenu {
            Button("偏好设置...") {
                session.openSettings(tab: .shelfActions)
            }
            if !session.shelfItems.isEmpty {
                Divider()
                Button("清空 Pure Shelf") {
                    session.clearShelf()
                }
            }
            Divider()
            Button("退出 PureZip") {
                NSApp.terminate(nil)
            }
        }
        .preferredColorScheme(prefs.preferredColorScheme)
        .onAppear {
            isPinned = prefs.pureShelfKeepWindowPinned
            PureZipStatusItemController.shared?.applyPinningState()
        }
    }

    private func fileSizeString(for url: URL) -> String {
        guard let attrs = try? FileManager.default.attributesOfItem(atPath: url.path),
              let sz = attrs[.size] as? Int64 else {
            return "--"
        }
        return ByteCountFormatter.string(fromByteCount: sz, countStyle: .file)
    }

    private func promptAddFiles() {
        NSApp.activate(ignoringOtherApps: true)
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = true
        panel.prompt = "添加至 Pure Shelf"
        if panel.runModal() == .OK {
            session.addToShelf(panel.urls)
        }
    }

    private func handleDrop(providers: [NSItemProvider]) -> Bool {
        var urls: [URL] = []
        let group = DispatchGroup()
        for p in providers {
            group.enter()
            if p.canLoadObject(ofClass: URL.self) {
                _ = p.loadObject(ofClass: URL.self) { url, _ in
                    DispatchQueue.main.async {
                        if let url = url {
                            urls.append(url)
                        }
                        group.leave()
                    }
                }
            } else {
                p.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { item, _ in
                    let res: URL?
                    if let u = item as? URL { res = u }
                    else if let d = item as? Data { res = URL(dataRepresentation: d, relativeTo: nil) }
                    else if let s = item as? String { res = URL(string: s)?.isFileURL == true ? URL(string: s) : URL(fileURLWithPath: s) }
                    else { res = nil }
                    DispatchQueue.main.async {
                        if let res {
                            urls.append(res)
                        }
                        group.leave()
                    }
                }
            }
        }
        group.notify(queue: .main) {
            if !urls.isEmpty {
                session.addToShelf(urls)
            }
        }
        return true
    }

    private func makeShelfItemProvider(for url: URL) -> NSItemProvider {
        let provider = NSItemProvider(object: url as NSURL)
        provider.suggestedName = url.lastPathComponent

        let isDir = (try? url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) ?? false
        let ext = url.pathExtension.lowercased()
        let typeID: String
        if isDir {
            typeID = UTType.folder.identifier
        } else if let ut = UTType(filenameExtension: ext) {
            typeID = ut.identifier
        } else {
            typeID = UTType.data.identifier
        }

        provider.registerFileRepresentation(
            forTypeIdentifier: typeID,
            fileOptions: [],
            visibility: .all
        ) { completion in
            completion(url, false, nil)
            DispatchQueue.main.async {
                if PureZipPreferences.shared.pureShelfRemoveOnDragOut {
                    session.removeFromShelf(url)
                }
            }
            return Progress(totalUnitCount: 1)
        }

        return provider
    }
}
