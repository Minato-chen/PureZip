import AppKit
import SwiftUI
import QuickLook
import UniformTypeIdentifiers
import ArchiveCore
import ArchiveEngines
import PureZipFinderSupport


// MARK: - 3. Screen 3: 标准工作区窗口 (Full Desk Window)

public struct CompleteDeskView: View {
    @ObservedObject var session: ArchiveBrowsingSession
    @ObservedObject private var prefs = PureZipPreferences.shared
    @Environment(\.colorScheme) private var colorScheme
    @State private var isSearching: Bool = false

    public var body: some View {
        VStack(spacing: 0) {
            // Unified Native macOS Toolbar (flush-left aligned with navigation strip below)
            HStack(spacing: 8) {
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
                        .foregroundStyle(!session.selectedEntries.isEmpty ? Color.red : Color(NSColor.tertiaryLabelColor))
                        .frame(width: 26, height: 26)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(session.selectedEntries.isEmpty)
                .help("从归档中删除选定条目 (⌘⌫，可按 ⌘Z 撤销)")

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

                // Window Controls (Hover Preview + Pin + Collapse + Settings)
                Button {
                    prefs.hoverPreviewEnabled.toggle()
                    if !prefs.hoverPreviewEnabled {
                        HoverPreviewCoordinator.shared.hideAll()
                    }
                } label: {
                    Image(systemName: prefs.hoverPreviewEnabled ? "eye" : "eye.slash")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(prefs.hoverPreviewEnabled ? Color.accentColor : .secondary)
                        .frame(width: 26, height: 26)
                        .background(
                            RoundedRectangle(cornerRadius: 5.5, style: .continuous)
                                .fill(prefs.hoverPreviewEnabled ? Color.accentColor.opacity(0.14) : Color.clear)
                        )
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .focusEffectDisabled()
                .help(prefs.hoverPreviewEnabled ? L10n.t("悬停预览：已开启（点击关闭）") : L10n.t("悬停预览：已关闭（点击开启）"))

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
                .focusEffectDisabled()
                .help(L10n.t("切换至迷你工作区"))

                Button {
                    session.openSettings(tab: .general)
                } label: {
                    Image(systemName: "gearshape")
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundStyle(.secondary)
                        .frame(width: 26, height: 26)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .focusEffectDisabled()
                .keyboardShortcut(",", modifiers: .command)
                .help(L10n.t("偏好设置 (⌘,)"))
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
                            sortableColumnHeader(title: "名称", field: .name)
                            Spacer()
                            sortableColumnHeader(title: "大小", field: .size)
                                .frame(width: 96, alignment: .leading)
                            sortableColumnHeader(title: "修改时间", field: .modifiedDate)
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
                                        let isSelected = session.isEntrySelected(entry)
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

                                                Divider()

                                                Button(role: .destructive) {
                                                    session.stageDelete(entries: actionEntries)
                                                } label: {
                                                    Label("从归档中删除所选 \(actionEntries.count) 项", systemImage: "trash")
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
                                .padding(.horizontal, 8)
                                .padding(.vertical, 6)
                            }
                            .id("desk-list-\(session.currentArchiveURL?.path ?? "")-\(session.currentDirectoryPath)-\(session.indexRevision)-\(session.sortOrder.field.rawValue)-\(session.sortOrder.ascending)-\(session.searchQuery)")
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

                    if let err = session.activeErrorMessage {
                        Divider()
                        HStack(spacing: 6) {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .font(.system(size: 11.5))
                                .foregroundStyle(.orange)
                            Text(err)
                                .font(.system(size: 11.5))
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
                        .padding(.horizontal, 14)
                        .frame(height: 28)
                        .background(Color.orange.opacity(0.12))
                    } else if session.isBusy, let frac = session.progressFraction {
                        Divider()
                        HStack(spacing: 10) {
                            Text(session.statusMessage)
                                .font(.system(size: 11))
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                                .truncationMode(.middle)
                            ProgressView(value: max(0, min(1, frac)))
                                .progressViewStyle(.linear)
                                .frame(maxWidth: 180)
                            Text("\(Int(max(0, min(1, frac)) * 100))%")
                                .font(.system(size: 11, weight: .medium, design: .monospaced))
                                .foregroundStyle(.secondary)
                                .frame(width: 34, alignment: .trailing)
                            Button("取消") {
                                session.cancelActiveExtraction()
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.mini)
                        }
                        .padding(.horizontal, 14)
                        .frame(height: 30)
                        .background(Color(NSColor.controlBackgroundColor).opacity(0.85))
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
                            Button {
                                session.toggleQuickLookForSelected()
                            } label: {
                                HStack(spacing: 4) {
                                    Image(systemName: "eye")
                                        .font(.system(size: 11, weight: .medium))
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

    private func sortableColumnHeader(title: String, field: EntrySortField) -> some View {
        let isActive = session.sortOrder.field == field
        return Button {
            session.toggleSort(by: field)
        } label: {
            HStack(spacing: 4) {
                Text(title)
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(isActive ? .primary : .secondary)
                if isActive {
                    Image(systemName: session.sortOrder.ascending ? "chevron.up" : "chevron.down")
                        .font(.system(size: 8.5, weight: .bold))
                        .foregroundStyle(.secondary)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    // MARK: Right Inspector

    private var inspectorPane: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("项目详情")
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(.primary)
                .padding(.top, 24)
                .padding(.horizontal, 20)

            if session.selectedEntries.count > 1 {
                let items = session.selectedEntries
                let dirCount = items.filter { $0.type == .directory }.count
                let fileCount = items.count - dirCount
                let totalFileBytes = items.filter { $0.type != .directory }.reduce(Int64(0)) { $0 + $1.uncompressedSize }

                VStack(alignment: .leading, spacing: 14) {
                    VStack(spacing: 10) {
                        Image(systemName: "doc.on.doc.fill")
                            .font(.system(size: 36))
                            .foregroundStyle(Color.accentColor)
                        Text("已选中 \(items.count) 个项目")
                            .font(.system(size: 14, weight: .semibold))
                        Text("\(fileCount) 个文件 · \(dirCount) 个文件夹")
                            .font(.system(size: 11.5))
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 18)
                    .background(Color(NSColor.controlBackgroundColor))
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))

                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text("文件总大小")
                                .font(.system(size: 11.5))
                                .foregroundStyle(.secondary)
                            Spacer()
                            Text(ByteCountFormatter.string(fromByteCount: totalFileBytes, countStyle: .file))
                                .font(.system(size: 11.5, weight: .medium, design: .monospaced))
                        }
                        Text("提示：可直接将任意选中项拖出到访达或桌面以批量提取。")
                            .font(.system(size: 10.5))
                            .foregroundStyle(.secondary)
                            .padding(.top, 4)
                    }

                    VStack(spacing: 8) {
                        Button {
                            if let archiveURL = session.currentArchiveURL {
                                Task { await session.extractEntries(items, to: archiveURL.deletingLastPathComponent()) }
                            }
                        } label: {
                            Label("解压所选 \(items.count) 项", systemImage: "arrow.down.doc")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.regular)

                        if session.currentDescriptor?.capabilities.contains(.update) == true {
                            Button(role: .destructive) {
                                session.stageDelete(entries: items)
                            } label: {
                                Label("从归档中删除", systemImage: "trash")
                                    .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.regular)
                        }
                    }

                    Spacer()
                }
                .padding(.horizontal, 20)
            } else if let preview = session.selectedEntryPreview {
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

