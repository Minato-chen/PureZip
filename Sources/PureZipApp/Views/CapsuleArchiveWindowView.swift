import AppKit
import SwiftUI
import QuickLook
import UniformTypeIdentifiers
import ArchiveCore
import ArchiveEngines
import PureZipFinderSupport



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
        .overlay(ArchiveEntryInteractionOverlay(entry: entry, session: session))
        .id(entry.id)
        .onHover { isHovered in
            HoverPreviewCoordinator.shared.onRowHover(entry: entry, isHovered: isHovered, session: session)
        }
        .contextMenu {
            let actionEntries = session.entriesForAction(triggeredOn: entry)
            let isMulti = actionEntries.count > 1

            if isMulti {
                Button {
                    if let archiveURL = session.currentArchiveURL {
                        Task { await session.extractEntries(actionEntries, to: archiveURL.deletingLastPathComponent()) }
                    }
                } label: {
                    Label("解压所选 \(actionEntries.count) 项至当前位置", systemImage: "arrow.down.doc")
                }

                Button {
                    let panel = NSOpenPanel()
                    panel.canChooseFiles = false
                    panel.canChooseDirectories = true
                    panel.canCreateDirectories = true
                    panel.prompt = "解压至此处"
                    if panel.runModal() == .OK, let dest = panel.url {
                        Task { await session.extractEntries(actionEntries, to: dest) }
                    }
                } label: {
                    Label("解压所选 \(actionEntries.count) 项到其他位置...", systemImage: "folder.badge.plus")
                }

                if allowsEditing && (session.currentDescriptor?.capabilities.contains(.update) == true) {
                    Divider()

                    Button(role: .destructive) {
                        session.stageDelete(entries: actionEntries)
                    } label: {
                        Label("从归档中删除所选 \(actionEntries.count) 项", systemImage: "trash")
                    }
                }
            } else {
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

                Button {
                    if let archiveURL = session.currentArchiveURL {
                        Task { await session.extractEntries([entry], to: archiveURL.deletingLastPathComponent()) }
                    }
                } label: {
                    Label("解压此项", systemImage: "arrow.down.doc")
                }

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
                // Plan 1: Native unified top header (flush-left aligned with navigation strip below)
                HStack(spacing: 8) {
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

                    // Window-level controls: Hover Preview toggle, Pin, Switch mode & Settings
                    HStack(spacing: 3) {
                        let useColor = prefs.useColorWindowButtons
                        let isDMG = (session.currentDescriptor?.format == .dmg)

                        if !isDMG || session.dmgViewMode == .list {
                            Button {
                                prefs.hoverPreviewEnabled.toggle()
                                if !prefs.hoverPreviewEnabled {
                                    HoverPreviewCoordinator.shared.hideAll()
                                }
                            } label: {
                                Image(systemName: prefs.hoverPreviewEnabled ? "eye" : "eye.slash")
                                    .font(.system(size: 11.5, weight: .medium))
                                    .foregroundStyle(prefs.hoverPreviewEnabled ? Color.accentColor : .secondary)
                                    .frame(width: 24, height: 24)
                                    .background(
                                        RoundedRectangle(cornerRadius: 5.5, style: .continuous)
                                            .fill(prefs.hoverPreviewEnabled ? Color.accentColor.opacity(0.14) : Color.clear)
                                    )
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .focusEffectDisabled()
                            .help(prefs.hoverPreviewEnabled ? L10n.t("悬停预览：已开启（点击关闭）") : L10n.t("悬停预览：已关闭（点击开启）"))
                        }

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
                        .help(session.isPinnedOnTop ? L10n.t("取消窗口置顶") : L10n.t("置顶迷你工作区"))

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
                        .focusEffectDisabled()
                        .help(isDMG
                            ? (session.isDMGCapsuleExpanded ? L10n.t("还原迷你工作区尺寸") : L10n.t("扩大迷你工作区尺寸"))
                            : L10n.t("切换至完整工作区")
                        )

                        Button {
                            session.openSettings(tab: .general)
                        } label: {
                            Image(systemName: "gearshape")
                                .font(.system(size: 12, weight: .medium))
                                .foregroundStyle(.secondary)
                                .frame(width: 24, height: 24)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .focusEffectDisabled()
                        .keyboardShortcut(",", modifiers: .command)
                        .help(L10n.t("偏好设置 (⌘,)"))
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
                                session.navigateToOutermostRoot()
                            } label: {
                                Image(systemName: "chevron.up")
                                    .font(.system(size: 10.5, weight: .semibold))
                                    .foregroundStyle(!session.canNavigateUp ? Color(NSColor.tertiaryLabelColor) : .primary)
                                    .frame(width: 22, height: 20)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .disabled(!session.canNavigateUp)
                            .help("返回最外层根目录")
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
                                        isSelected: session.isEntrySelected(entry),
                                        allowsEditing: prefs.capsuleWindowAllowEditing
                                    )
                                }
                            }
                            .padding(.horizontal, 8)
                            .padding(.vertical, 6)
                        }
                        .id("capsule-entries-\(session.currentArchiveURL?.path ?? "")-\(session.indexRevision)-\(session.currentDirectoryPath)-\(session.sortOrder.field.rawValue)-\(session.sortOrder.ascending)-\(prefs.capsuleWindowAllowEditing)")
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

                if let err = session.activeErrorMessage {
                    Divider()
                    HStack(spacing: 6) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(.system(size: 11))
                            .foregroundStyle(.orange)
                        Text(err)
                            .font(.system(size: 11))
                            .foregroundStyle(.primary)
                            .lineLimit(1)
                            .truncationMode(.tail)
                        Spacer(minLength: 4)
                        Button {
                            session.dismissError()
                        } label: {
                            Image(systemName: "xmark")
                                .font(.system(size: 9.5, weight: .semibold))
                                .foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(.horizontal, 12)
                    .frame(height: 28)
                    .background(Color.orange.opacity(0.12))
                } else if session.isBusy, let frac = session.progressFraction {
                    Divider()
                    HStack(spacing: 8) {
                        ProgressView(value: max(0, min(1, frac)))
                            .progressViewStyle(.linear)
                        Text("\(Int(max(0, min(1, frac)) * 100))%")
                            .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                            .foregroundStyle(.secondary)
                            .frame(width: 32, alignment: .trailing)
                        Button("取消") {
                            session.cancelActiveExtraction()
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.mini)
                    }
                    .padding(.horizontal, 12)
                    .frame(height: 30)
                    .background(Color(NSColor.controlBackgroundColor).opacity(0.85))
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
                                .foregroundStyle(.white)
                                .padding(.horizontal, 10)
                                .frame(height: 26)
                                .background(Color.accentColor)
                                .clipShape(RoundedRectangle(cornerRadius: 6.5, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 6.5, style: .continuous)
                                        .stroke(Color.black.opacity(0.10), lineWidth: 0.5)
                                )
                            }
                            .buttonStyle(.plain)
                            .keyboardShortcut(.return, modifiers: [])
                        }
                    } else {
                        // Left slot dedicated exclusively to Pure Actions (or multi-select / quiet item count fallback)
                        if session.selectedEntryIDs.count > 1 {
                            Button {
                                if let archiveURL = session.currentArchiveURL {
                                    let items = session.selectedEntries
                                    Task { await session.extractEntries(items, to: archiveURL.deletingLastPathComponent()) }
                                }
                            } label: {
                                HStack(spacing: 4) {
                                    Image(systemName: "arrow.down.doc")
                                        .font(.system(size: 10.5, weight: .semibold))
                                        .foregroundStyle(Color.accentColor)
                                    Text("解压所选 \(session.selectedEntryIDs.count) 项")
                                        .font(.system(size: 11.5, weight: .semibold))
                                        .lineLimit(1)
                                }
                                .foregroundStyle(.primary)
                                .padding(.horizontal, 10)
                                .frame(height: 26)
                                .background(
                                    RoundedRectangle(cornerRadius: 6.5, style: .continuous)
                                        .fill(Color.accentColor.opacity(0.14))
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: 6.5, style: .continuous)
                                        .stroke(Color.accentColor.opacity(0.45), lineWidth: 0.5)
                                )
                            }
                            .buttonStyle(.plain)
                            .help("批量解压当前选中的 \(session.selectedEntryIDs.count) 个项目")
                        } else if let entry = session.selectedEntryPreview?.entry ?? (session.selectedEntryID.flatMap { selID in session.displayedEntries.first(where: { $0.id == selID }) }),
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
                                .padding(.horizontal, 10)
                                .frame(height: 26)
                                .background(
                                    RoundedRectangle(cornerRadius: 6.5, style: .continuous)
                                        .fill(Color.accentColor.opacity(0.14))
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: 6.5, style: .continuous)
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
                                    .font(.system(size: 11, weight: .medium))
                                Text("预览")
                                    .font(.system(size: 11.5, weight: .medium))
                                    .fixedSize(horizontal: true, vertical: false)
                            }
                            .foregroundStyle(.primary)
                            .padding(.horizontal, 10)
                            .frame(height: 26)
                            .background(
                                RoundedRectangle(cornerRadius: 6.5, style: .continuous)
                                    .fill(Color(NSColor.controlBackgroundColor))
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 6.5, style: .continuous)
                                    .stroke(Color(NSColor.separatorColor).opacity(0.75), lineWidth: 0.75)
                            )
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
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

