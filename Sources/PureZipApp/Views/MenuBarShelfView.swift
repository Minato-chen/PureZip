import AppKit
import SwiftUI
import QuickLook
import UniformTypeIdentifiers
import ArchiveCore
import ArchiveEngines
import PureZipFinderSupport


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
                    Text(L10n.t("菜单暂存台"))
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.primary)
                }
                .buttonStyle(.plain)
                .help(L10n.t("点击打开主界面"))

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
                    .help(L10n.t("打开主界面"))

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
                    .help(isPinned ? L10n.t("取消固定") : L10n.t("固定菜单暂存台"))

                    Button {
                        session.openSettings(tab: .browsing)
                    } label: {
                        Image(systemName: "gearshape")
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundStyle(.secondary)
                            .frame(width: 24, height: 24)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .help(L10n.t("菜单暂存台偏好设置..."))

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
                    .help(L10n.t("关闭"))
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

                        Text(isTargeted ? L10n.t("松手添加至菜单暂存台") : L10n.t("可从访达拖入文件，或点击添加"))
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
                                    Button(L10n.t("在访达中显示")) {
                                        NSWorkspace.shared.activateFileViewerSelecting([url])
                                    }
                                    Button(L10n.t("从菜单暂存台移出")) {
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
                        Button(L10n.t("清空")) {
                            session.clearShelf()
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)

                        Button(L10n.t("打包")) {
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
            Button(L10n.t("偏好设置...")) {
                session.openSettings(tab: .browsing)
            }
            if !session.shelfItems.isEmpty {
                Divider()
                Button(L10n.t("清空菜单暂存台")) {
                    session.clearShelf()
                }
            }
            Divider()
            Button(L10n.t("退出 PureZip")) {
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
        panel.prompt = L10n.t("添加至菜单暂存台")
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
