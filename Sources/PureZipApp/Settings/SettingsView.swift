import AppKit
import SwiftUI
import Combine
import ArchiveCore
import ArchiveEngines


// MARK: - Main Settings View

public struct SettingsView: View {
    @ObservedObject var session: ArchiveBrowsingSession
    @StateObject private var model = SettingsViewModel()
    @ObservedObject private var extensionManager = FinderSyncExtensionManager.shared
    @Environment(\.colorScheme) private var colorScheme

    public enum SettingsTab: String, CaseIterable, Identifiable {
        case general    = "通用"
        case archive    = "压缩与解压"
        case browsing   = "浏览与操作"
        case extensions = "扩展与关联"
        case about      = "关于"

        public static let workspace: SettingsTab = .browsing
        public static let shelfActions: SettingsTab = .browsing
        public static let pureShelf: SettingsTab = .browsing

        public var id: String { rawValue }
    }

    public init(session: ArchiveBrowsingSession) {
        self.session = session
    }

    public var body: some View {
        ZStack(alignment: .top) {
            // Outer clean macOS surface matching native grouped settings window
            (colorScheme == .dark ? Color(NSColor.windowBackgroundColor) : Color(NSColor.textBackgroundColor))
                .ignoresSafeArea()

            ZStack(alignment: .top) {
                // Framed content box sitting beneath the straddling top segmented tab bar
                VStack(spacing: 0) {
                    Rectangle()
                        .fill(colorScheme == .dark ? Color.white.opacity(0.03) : Color.black.opacity(0.025))
                        .frame(height: 18)

                    Divider()
                        .opacity(0.5)

                    ScrollView(.vertical, showsIndicators: true) {
                        VStack(alignment: .leading, spacing: 20) {
                            switch model.selectedTab {
                            case .general:
                                generalTabContent
                            case .archive:
                                archiveTabContent
                            case .browsing:
                                browsingTabContent
                            case .extensions:
                                extensionsTabContent
                            case .about:
                                aboutTabContent
                            }
                        }
                        .padding(.horizontal, 26)
                        .padding(.top, 20)
                        .padding(.bottom, 26)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                .background(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(colorScheme == .dark ? Color(NSColor.windowBackgroundColor) : Color(NSColor.textBackgroundColor))
                )
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .stroke(Color(NSColor.separatorColor).opacity(colorScheme == .dark ? 0.55 : 0.45), lineWidth: 1)
                )
                .padding(.top, 14)

                // Centered straddling segmented tab bar (ChestDock native macOS style)
                HStack(spacing: 2) {
                    ForEach(SettingsTab.allCases) { tab in
                        let isSelected = model.selectedTab == tab
                        Button {
                            model.selectedTab = tab
                            session.selectedSettingsTab = tab
                        } label: {
                            Text(L10n.t(tab.rawValue))
                                .font(.system(size: 12.5, weight: isSelected ? .semibold : .regular))
                                .foregroundStyle(.primary)
                                .padding(.horizontal, 13)
                                .padding(.vertical, 5)
                                .background(
                                    RoundedRectangle(cornerRadius: 6.5, style: .continuous)
                                        .fill(isSelected
                                              ? (colorScheme == .dark ? Color(white: 0.28) : Color.white)
                                              : Color.clear)
                                        .shadow(color: isSelected ? Color.black.opacity(colorScheme == .dark ? 0.35 : 0.08) : .clear, radius: 1.5, y: 0.5)
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: 6.5, style: .continuous)
                                        .stroke(isSelected ? Color.accentColor.opacity(0.60) : Color.clear, lineWidth: 1.5)
                                )
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(2)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(colorScheme == .dark ? Color(white: 0.17) : Color(white: 0.93))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .stroke(Color(NSColor.separatorColor).opacity(0.4), lineWidth: 0.5)
                )
            }
            .padding(.horizontal, 18)
            .padding(.top, 14)
            .padding(.bottom, 18)
        }
        .frame(width: 660, height: 520)
        .background(
            Button("") {
                session.closeSettings()
            }
            .keyboardShortcut("w", modifiers: .command)
            .keyboardShortcut(.cancelAction)
            .opacity(0)
        )
        .onAppear {
            model.selectedTab = session.selectedSettingsTab
        }
        .onChange(of: session.selectedSettingsTab) { _, newTab in
            model.selectedTab = newTab
        }
        .preferredColorScheme(model.prefs.preferredColorScheme)
    }

    // MARK: - Tab 1: 通用 (General)

    private var generalTabContent: some View {
        VStack(alignment: .leading, spacing: 18) {
            NativeSettingsGroup(title: L10n.t("启动与暂存台")) {
                NativeSettingsCard {
                    NativeSettingsRow(
                        title: L10n.t("开机自动启动 PureZip"),
                        subtitle: L10n.t("登录 Mac 后在后台静默待命，随时响应访达右键菜单与菜单暂存台。")
                    ) {
                        Toggle("", isOn: $model.autoLaunchAtLogin)
                            .labelsHidden()
                            .toggleStyle(.switch)
                    }

                    Divider().opacity(0.55)

                    NativeSettingsRow(
                        title: L10n.t("启用菜单暂存台"),
                        subtitle: L10n.t("在右上角菜单栏常驻图标，随时拖入暂存、中转或一键打包。")
                    ) {
                        Toggle("", isOn: $model.enablePureShelf)
                            .labelsHidden()
                            .toggleStyle(.switch)
                    }
                }
            }

            NativeSettingsGroup(title: L10n.t("外观与语言")) {
                NativeSettingsCard {
                    NativeSettingsRow(title: L10n.t("外观")) {
                        Picker("", selection: $model.appearanceMode) {
                            Text(L10n.t("浅色")).tag("light")
                            Text(L10n.t("深色")).tag("dark")
                            Text(L10n.t("自动")).tag("auto")
                        }
                        .labelsHidden()
                        .pickerStyle(.segmented)
                        .frame(width: 196)
                    }

                    Divider().opacity(0.55)

                    NativeSettingsRow(title: L10n.t("程序坞（Dock）图标")) {
                        Picker("", selection: $model.dockIconVisibilityMode) {
                            Text(L10n.t("始终隐藏（默认）")).tag("never")
                            Text(L10n.t("仅在有窗口时显示")).tag("activeWindows")
                            Text(L10n.t("始终显示")).tag("always")
                        }
                        .labelsHidden()
                        .frame(width: 170)
                    }

                    Divider().opacity(0.55)

                    NativeSettingsRow(title: L10n.t("应用语言")) {
                        Picker("", selection: $model.appLanguage) {
                            Text(L10n.t("跟随系统")).tag("system")
                            Text("简体中文").tag("zh-Hans")
                            Text("English").tag("en")
                        }
                        .labelsHidden()
                        .frame(width: 140)
                    }

                    if model.showLanguageRestartNotice {
                        Divider().opacity(0.55)
                        HStack(spacing: 8) {
                            Image(systemName: "info.circle.fill")
                                .foregroundStyle(Color.accentColor)
                            Text(L10n.t("提示：重启应用以完全应用新语言"))
                                .font(.system(size: 12))
                                .foregroundStyle(.secondary)
                            Spacer()
                            Button(L10n.t("立即重启")) {
                                L10n.restartApplication()
                            }
                            .buttonStyle(.borderedProminent)
                            .controlSize(.small)
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                        .background(Color.accentColor.opacity(0.08))
                    }
                }
            }

            NativeSettingsGroup(title: L10n.t("维护")) {
                NativeSettingsCard {
                    NativeSettingsRow(
                        title: L10n.t("可清理的临时文件"),
                        subtitle: model.tempFileSizeString
                    ) {
                        Button(L10n.t("清理")) {
                            model.cleanTemporaryFiles()
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.regular)
                    }

                    Divider().opacity(0.55)

                    NativeSettingsRow(
                        title: L10n.t("恢复所有设置"),
                        subtitle: L10n.t("将所有偏好恢复为出厂默认值")
                    ) {
                        Button(L10n.t("恢复默认值"), role: .destructive) {
                            model.resetAllSettings()
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.regular)
                    }
                }
            }
        }
    }

    // MARK: - Tab 2: 压缩与解压 (Archive)

    private var normalizedCompressionTier: Int {
        if model.compressionLevel <= 0 { return 0 }
        if model.compressionLevel >= 3 { return 4 }
        return 2
    }

    private var archiveTabContent: some View {
        VStack(alignment: .leading, spacing: 18) {
            NativeSettingsGroup(title: L10n.t("默认压缩")) {
                Button(L10n.t("恢复默认")) {
                    model.resetCompressionDefaults()
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            } content: {
                NativeSettingsCard {
                    NativeSettingsRow(
                        title: L10n.t("默认格式"),
                        subtitle: L10n.t("ZIP 默认采用 UTF-8 跨平台规范，Windows 与 macOS 均不乱码")
                    ) {
                        Picker("", selection: $model.defaultCompressionFormat) {
                            Text("ZIP").tag("zip")
                            Text("7Z").tag("sevenZip")
                            Text("TAR.GZ").tag("tar")
                        }
                        .labelsHidden()
                        .pickerStyle(.segmented)
                        .frame(width: 210)
                    }

                    Divider().opacity(0.55)

                    NativeSettingsRow(
                        title: L10n.t("压缩强度"),
                        subtitle: normalizedCompressionTier == 0
                            ? L10n.t("极速仅存储，适合照片、视频等已压缩文件")
                            : (normalizedCompressionTier == 4 ? L10n.t("极限压缩比，体积最小但耗时较长") : L10n.t("标准均衡压缩，兼顾速度与体积（推荐）"))
                    ) {
                        Picker("", selection: Binding(
                            get: { normalizedCompressionTier },
                            set: { model.compressionLevel = $0 }
                        )) {
                            Text(L10n.t("仅存储")).tag(0)
                            Text(L10n.t("标准")).tag(2)
                            Text(L10n.t("极限")).tag(4)
                        }
                        .labelsHidden()
                        .pickerStyle(.segmented)
                        .frame(width: 196)
                    }

                    Divider().opacity(0.55)

                    NativeSettingsRow(
                        title: L10n.t("ZIP 保留 macOS 元数据"),
                        subtitle: L10n.t("关闭时自动清理 .DS_Store 与 __MACOSX（推荐）")
                    ) {
                        Toggle("", isOn: $model.preserveMacMetadataOnCompress)
                            .labelsHidden()
                            .toggleStyle(.switch)
                    }
                }
            }

            NativeSettingsGroup(title: L10n.t("默认解压")) {
                NativeSettingsCard {
                    NativeSettingsRow(
                        title: L10n.t("同名文件冲突处理"),
                        subtitle: L10n.t("目标位置已存在同名文件或文件夹时的处理方式")
                    ) {
                        Picker("", selection: $model.extractionConflictPolicy) {
                            Text(L10n.t("自动重命名（默认）")).tag("rename")
                            Text(L10n.t("每次询问")).tag("ask")
                            Text(L10n.t("覆盖替换")).tag("replace")
                            Text(L10n.t("跳过已存在")).tag("skip")
                        }
                        .labelsHidden()
                        .frame(width: 165)
                    }

                    Divider().opacity(0.55)

                    NativeSettingsRow(
                        title: L10n.t("双击压缩包直接解压"),
                        subtitle: L10n.t("单文件/单文件夹直接释放，多文件解压到同名文件夹；右键可选浏览归档")
                    ) {
                        Toggle("", isOn: $model.quickExtractOnDoubleClick)
                            .labelsHidden()
                            .toggleStyle(.switch)
                    }

                    Divider().opacity(0.55)

                    NativeSettingsRow(
                        title: L10n.t("全部解压后处理原压缩包")
                    ) {
                        Picker("", selection: $model.extractionPostAction) {
                            Text(L10n.t("每次均询问")).tag("每次均询问")
                            Text(L10n.t("保留压缩包")).tag("保留压缩包")
                            Text(L10n.t("移入废纸篓")).tag("移入废纸篓")
                        }
                        .labelsHidden()
                        .frame(width: 135)
                    }

                    Divider().opacity(0.55)

                    NativeSettingsRow(
                        title: L10n.t("全部解压后自动关闭窗口")
                    ) {
                        Toggle("", isOn: $model.autoCloseAfterExtraction)
                            .labelsHidden()
                            .toggleStyle(.switch)
                    }

                    Divider().opacity(0.55)

                    NativeSettingsRow(
                        title: L10n.t("自动过滤系统垃圾与安装辅助文件"),
                        subtitle: L10n.t("自动清理 __MACOSX、.DS_Store 与 DMG 隐藏布局文件")
                    ) {
                        Toggle("", isOn: Binding(
                            get: { model.autoExcludeSystemAuxiliary },
                            set: { newVal in
                                model.autoExcludeSystemAuxiliary = newVal
                                model.autoFilterDMGAuxiliary = newVal
                            }
                        ))
                        .labelsHidden()
                        .toggleStyle(.switch)
                    }
                }
            }
        }
    }

    // MARK: - Tab 3: 浏览与操作 (Browsing & Actions)

    private var browsingTabContent: some View {
        VStack(alignment: .leading, spacing: 18) {
            NativeSettingsGroup(title: L10n.t("浏览与预览")) {
                NativeSettingsCard {
                    NativeSettingsRow(
                        title: L10n.t("默认打开方式"),
                        subtitle: L10n.t("双击压缩包时优先以迷你工作区或完整工作区打开")
                    ) {
                        Picker("", selection: $model.openWithCapsuleByDefault) {
                            Text(L10n.t("迷你工作区")).tag(true)
                            Text(L10n.t("完整工作区")).tag(false)
                        }
                        .labelsHidden()
                        .pickerStyle(.segmented)
                        .frame(width: 210)
                    }

                    Divider().opacity(0.55)

                    NativeSettingsRow(title: L10n.t("默认浏览视图")) {
                        Picker("", selection: Binding(
                            get: { model.selectedDefaultViewMode },
                            set: { mode in
                                model.selectedDefaultViewMode = mode
                                session.viewMode = mode
                            }
                        )) {
                            ForEach(DeskViewMode.allCases) { mode in
                                Text(L10n.t(mode.rawValue)).tag(mode)
                            }
                        }
                        .labelsHidden()
                        .pickerStyle(.segmented)
                        .frame(width: 184)
                    }

                    Divider().opacity(0.55)

                    NativeSettingsRow(
                        title: L10n.t("悬停预览"),
                        subtitle: L10n.t("鼠标停留 1 秒快速预览图片、文档与视频封面")
                    ) {
                        Toggle("", isOn: $model.hoverPreviewEnabled)
                            .labelsHidden()
                            .toggleStyle(.switch)
                    }

                    Divider().opacity(0.55)

                    NativeSettingsRow(
                        title: L10n.t("预览音视频时自动静音播放"),
                        subtitle: L10n.t("关闭后选中视频/音频时仅显示封面，点击后手动播放")
                    ) {
                        Toggle("", isOn: Binding(
                            get: { model.deskVideoAutoPlay },
                            set: { newVal in
                                model.deskVideoAutoPlay = newVal
                                model.deskAudioAutoPlay = newVal
                                if newVal {
                                    model.deskMediaAlwaysMute = true
                                }
                            }
                        ))
                        .labelsHidden()
                        .toggleStyle(.switch)
                    }
                }
            }

            NativeSettingsGroup(title: L10n.t("编辑与快捷动作")) {
                NativeSettingsCard {
                    NativeSettingsRow(
                        title: L10n.t("允许在迷你工作区中修改归档"),
                        subtitle: L10n.t("开启后支持拖入添加、重命名和删除并自动保存；关闭时保持只读")
                    ) {
                        Toggle("", isOn: $model.capsuleWindowAllowEditing)
                            .labelsHidden()
                            .toggleStyle(.switch)
                    }

                    Divider().opacity(0.55)

                    NativeSettingsRow(
                        title: L10n.t("关闭窗口时存在未保存修改")
                    ) {
                        Picker("", selection: $model.deskUnsavedChangesAction) {
                            Text(L10n.t("每次均询问")).tag("ask")
                            Text(L10n.t("自动保存并退出")).tag("autoSave")
                            Text(L10n.t("放弃修改")).tag("discard")
                        }
                        .labelsHidden()
                        .frame(width: 150)
                    }

                    Divider().opacity(0.55)

                    NativeSettingsRow(
                        title: L10n.t("快捷安装应用时移除隔离标记"),
                        subtitle: L10n.t("通过快捷动作安装 DMG/归档内应用时自动清理下载来源标记，减少重复安全提示")
                    ) {
                        Toggle("", isOn: $model.pureActionsQuickInstall)
                            .labelsHidden()
                            .toggleStyle(.switch)
                    }
                }
            }

            NativeSettingsGroup(title: L10n.t("菜单暂存台")) {
                NativeSettingsCard {
                    NativeSettingsRow(
                        title: L10n.t("一键打包默认格式")
                    ) {
                        Picker("", selection: $model.pureShelfDefaultFormat) {
                            Text("ZIP (.zip)").tag("zip")
                            Text("7-Zip (.7z)").tag("7z")
                            Text("TAR.GZ (.tar.gz)").tag("tar.gz")
                        }
                        .labelsHidden()
                        .frame(width: 150)
                    }

                    Divider().opacity(0.55)

                    NativeSettingsRow(
                        title: L10n.t("打包或拖出后自动清空"),
                        subtitle: L10n.t("文件打包完成或拖出至其他应用后自动从菜单暂存台移除")
                    ) {
                        Toggle("", isOn: Binding(
                            get: { model.pureShelfAutoClearAfterPackaging },
                            set: { newVal in
                                model.pureShelfAutoClearAfterPackaging = newVal
                                model.pureShelfRemoveOnDragOut = newVal
                            }
                        ))
                        .labelsHidden()
                        .toggleStyle(.switch)
                    }
                }
            }
        }
    }

    // MARK: - Tab 4: 扩展与关联 (Extensions & Associations)

    private var extensionsTabContent: some View {
        VStack(alignment: .leading, spacing: 20) {
            NativeSettingsGroup(title: L10n.t("访达（Finder）右键扩展")) {
                if extensionManager.isChecking {
                    ProgressView().controlSize(.small)
                } else {
                    HStack(spacing: 5) {
                        Circle()
                            .fill(extensionManager.isRegistered ? Color.green : Color.orange)
                            .frame(width: 7, height: 7)
                        Text(extensionManager.isRegistered ? "已就绪" : "未生效")
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundStyle(extensionManager.isRegistered ? .green : .orange)
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 2.5)
                    .background(Capsule().fill((extensionManager.isRegistered ? Color.green : Color.orange).opacity(0.12)))
                }
            } content: {
                NativeSettingsCard {
                    NativeSettingsRow(
                        title: L10n.t("在访达中显示 PureZip 右键菜单"),
                        subtitle: extensionManager.statusMessage.isEmpty
                            ? L10n.t("提供一键压缩、解压到同名文件夹等快捷动作。")
                            : extensionManager.statusMessage
                    ) {
                        HStack(spacing: 8) {
                            Button("系统设置…") {
                                extensionManager.openSystemSettingsExtensions()
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.small)

                            Button("一键修复与注册") {
                                Task { await extensionManager.repairAndRegister() }
                            }
                            .buttonStyle(.borderedProminent)
                            .controlSize(.small)
                        }
                    }
                }
            }

            NativeSettingsGroup(title: "格式关联") {
                HStack(spacing: 8) {
                    HStack(spacing: 5) {
                        Circle()
                            .fill(associationStatusColor)
                            .frame(width: 7, height: 7)
                        Text(associationStatusTitle)
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundStyle(.secondary)
                    }

                    Button {
                        model.refreshAssociations()
                    } label: {
                        Image(systemName: "arrow.clockwise")
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .help("刷新格式关联状态")

                    Button("一键应用常用推荐") {
                        model.applyRecommendedAssociations()
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
                }
            } content: {
                VStack(spacing: 10) {
                    ForEach(ArchiveAssociationSection.allCases) { section in
                        associationSectionCard(section)
                    }

                    HStack(alignment: .top, spacing: 6) {
                        Image(systemName: "info.circle")
                            .font(.system(size: 11.5))
                            .foregroundStyle(.secondary)
                            .padding(.top, 1)
                        Text("提示：macOS 系统对更改默认应用程序有安全保护机制。单项点击“设为默认”时仅触发该格式的一次确认；未修改的格式不会重复弹窗。")
                            .font(.system(size: 11.5))
                            .foregroundStyle(.secondary)
                    }
                    .padding(.horizontal, 4)
                }
            }
        }
    }

    private func associationSectionCard(_ section: ArchiveAssociationSection) -> some View {
        let isExpanded = model.associationStore.expandedSections.contains(section.rawValue)
        let stats = model.associationStore.sectionStats(for: section)
        let sectionItems = model.associationStore.items(for: section)

        return NativeSettingsCard {
            Button {
                withAnimation(.easeInOut(duration: 0.18)) {
                    model.associationStore.toggleSectionExpansion(section)
                }
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .rotationEffect(isExpanded ? .degrees(90) : .zero)
                        .frame(width: 12)

                    Image(systemName: section.icon)
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(Color.accentColor)
                        .frame(width: 20)

                    VStack(alignment: .leading, spacing: 1.5) {
                        Text(section.title)
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(.primary)
                        Text(section.subtitle)
                            .font(.system(size: 11.5))
                            .foregroundStyle(.secondary)
                    }

                    Spacer()

                    Text("\(stats.associated) / \(stats.total)")
                        .font(.system(size: 11, weight: .medium, design: .monospaced))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 2.5)
                        .background(Capsule().fill(stats.associated == stats.total ? Color.green.opacity(0.14) : Color(NSColor.separatorColor).opacity(0.22)))
                        .foregroundStyle(stats.associated == stats.total ? Color.green : .secondary)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if isExpanded {
                Divider().opacity(0.55)
                VStack(spacing: 0) {
                    ForEach(Array(sectionItems.enumerated()), id: \.element.id) { index, item in
                        if index > 0 {
                            Divider().opacity(0.45).padding(.leading, 64)
                        }
                        extensionItemRow(item)
                    }
                }
            }
        }
    }

    private func extensionItemRow(_ item: ArchiveExtensionItem) -> some View {
        let isPureZip = model.associationStore.isAssociated(for: item.id)
        let appName = model.associationStore.defaultAppName(for: item.id)
        let isUpdating = model.associationStore.isUpdating(for: item.id)

        return HStack(spacing: 10) {
            Text("." + item.ext)
                .font(.system(size: 11, weight: .semibold, design: .monospaced))
                .foregroundStyle(isPureZip ? Color.accentColor : .secondary)
                .frame(width: 44, height: 24)
                .background(isPureZip ? Color.accentColor.opacity(0.12) : Color(NSColor.separatorColor).opacity(0.18))
                .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(item.title)
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundStyle(.primary)
                    Text(item.displayExt)
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }
                HStack(spacing: 5) {
                    Circle()
                        .fill(isPureZip ? Color.green : Color.secondary.opacity(0.5))
                        .frame(width: 5.5, height: 5.5)
                    Text("当前默认：\(appName)")
                        .font(.system(size: 11))
                        .foregroundStyle(isPureZip ? .green : .secondary)
                }
            }

            Spacer()

            if isUpdating {
                ProgressView()
                    .controlSize(.small)
                    .frame(width: 60)
            } else if isPureZip {
                Button("恢复默认") {
                    model.associationStore.restoreDefault(for: item)
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            } else {
                Button("设为默认") {
                    model.associationStore.setAsDefault(for: item)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8.5)
    }

    // MARK: - Tab 5: 关于 (About)

    private var aboutTabContent: some View {
        VStack(spacing: 18) {
            VStack(spacing: 8) {
                PureZipLogoSymbolView(size: 64)

                Text("PureZip")
                    .font(.system(size: 20, weight: .bold))
                    .foregroundStyle(.primary)

                Text("\(model.updateManager.versionDisplayString) · \(model.updateManager.systemArchString)")
                    .font(.system(size: 12, design: .monospaced))
                    .foregroundStyle(.secondary)

                Text("轻量 · 极速 · 优雅的 macOS 原生全能归档管理工具")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity)
            .padding(.top, 4)

            if model.updateManager.hasNewVersion, let release = model.updateManager.latestRelease {
                NativeSettingsCard {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack(spacing: 8) {
                            Image(systemName: "arrow.up.circle.fill")
                                .font(.system(size: 16))
                                .foregroundStyle(Color.accentColor)
                            Text("发现新版本 \(release.tagName)")
                                .font(.system(size: 13.5, weight: .semibold))
                            if !release.name.isEmpty && release.name != release.tagName {
                                Text(release.name)
                                    .font(.system(size: 11.5))
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                        }

                        if !release.body.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                            Text(release.body.trimmingCharacters(in: .whitespacesAndNewlines))
                                .font(.system(size: 11.5))
                                .foregroundStyle(.secondary)
                                .lineLimit(4)
                        }

                        if model.updateManager.isDownloading {
                            VStack(alignment: .leading, spacing: 6) {
                                HStack {
                                    Text(model.updateManager.updatePhaseText.isEmpty ? "正在下载更新包..." : model.updateManager.updatePhaseText)
                                        .font(.system(size: 12, weight: .medium))
                                    Spacer()
                                    if model.updateManager.downloadSpeedMBs > 0.05 {
                                        Text(String(format: "%.1f MB/s", model.updateManager.downloadSpeedMBs))
                                            .font(.system(size: 11.5, design: .monospaced))
                                            .foregroundStyle(.secondary)
                                    }
                                }
                                ProgressView(value: model.updateManager.downloadProgress, total: 1.0)
                                    .progressViewStyle(.linear)
                                HStack {
                                    Text(String(format: "已完成 %.0f%%", model.updateManager.downloadProgress * 100))
                                        .font(.system(size: 11))
                                        .foregroundStyle(.secondary)
                                    Spacer()
                                    Button("取消更新", role: .destructive) {
                                        model.updateManager.cancelDownload()
                                    }
                                    .buttonStyle(.bordered)
                                    .controlSize(.small)
                                }
                            }
                        } else {
                            HStack(spacing: 8) {
                                Button("立即在应用内更新") {
                                    model.updateManager.startInAppUpdate(release: release)
                                }
                                .buttonStyle(.borderedProminent)
                                .controlSize(.small)

                                Button("发布说明") {
                                    NSWorkspace.shared.open(release.htmlURL)
                                }
                                .buttonStyle(.bordered)
                                .controlSize(.small)

                                Button("网页下载") {
                                    NSWorkspace.shared.open(release.downloadURL ?? release.htmlURL)
                                }
                                .buttonStyle(.bordered)
                                .controlSize(.small)
                            }

                            if let errMsg = model.updateManager.updateErrorMessage {
                                Label(errMsg, systemImage: "exclamationmark.triangle.fill")
                                    .font(.system(size: 11.5))
                                    .foregroundStyle(.red)
                            }
                        }
                    }
                    .padding(14)
                }
            }

            NativeSettingsGroup(title: "软件更新") {
                NativeSettingsCard {
                    NativeSettingsRow(
                        title: "检查更新",
                        subtitle: model.updateManager.isDownloading ? model.updateManager.updatePhaseText : model.updateStatusText
                    ) {
                        Button(model.isCheckingUpdates ? "正在检查…" : "检查更新") {
                            model.checkForUpdates()
                        }
                        .buttonStyle(.bordered)
                        .disabled(model.isCheckingUpdates)
                    }

                    Divider().opacity(0.55)

                    NativeSettingsRow(
                        title: "自动检查更新",
                        subtitle: "在应用启动时自动检测 GitHub Releases 是否有新版本。"
                    ) {
                        Toggle("", isOn: $model.autoCheckUpdates)
                            .labelsHidden()
                            .toggleStyle(.switch)
                    }
                }
            }

            NativeSettingsGroup(title: "开源社区与许可") {
                NativeSettingsCard {
                    NativeSettingsRow(
                        title: "GitHub 开源项目",
                        subtitle: "PureZip 为免费开源工具，欢迎 Star 支持或提交 Issue 反馈。"
                    ) {
                        HStack(spacing: 6) {
                            Button("GitHub 仓库") {
                                NSWorkspace.shared.open(PureZipUpdateManager.repoWebURL)
                            }
                            .buttonStyle(.borderedProminent)
                            .controlSize(.small)

                            Button("反馈") {
                                NSWorkspace.shared.open(PureZipUpdateManager.issuesWebURL)
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.small)

                            Button("Releases") {
                                NSWorkspace.shared.open(PureZipUpdateManager.releasesWebURL)
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.small)

                            Button("组件许可") {
                                presentLicensesAlert()
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                        }
                    }

                    Divider().opacity(0.55)

                    NativeSettingsNote("核心引擎：7-Zip (LZMA2) · SQLite 3 (WAL) · SwiftUI 原生架构")
                }
            }
        }
    }

    // MARK: - Helpers

    private var associationStatusTitle: String {
        let count = model.associationStore.associatedExtensionCount
        let total = model.associationStore.items.count
        if count == 0 {
            return "未关联"
        } else if count >= total {
            return "已关联全部 \(total) 个格式"
        } else {
            return "已关联 \(count) / \(total) 个格式"
        }
    }

    private var associationStatusColor: Color {
        let count = model.associationStore.associatedExtensionCount
        let total = model.associationStore.items.count
        if count == 0 {
            return .secondary
        } else if count < total / 2 {
            return .orange
        } else {
            return .green
        }
    }

    private func presentLicensesAlert() {
        let alert = NSAlert()
        alert.messageText = "开源组件许可说明"
        alert.informativeText = """
        PureZip 基于以下优秀的开源技术构建：

        • 7-Zip & LZMA SDK (7zz)
          许可协议：GNU LGPL 2.1 与 unRAR 授权说明
          Copyright (C) 1999-2024 Igor Pavlov.

        • SQLite 3
          许可协议：Public Domain (公有领域)
          用于实现毫秒级 SQLite WAL 目录树虚拟索引。

        • Apple Swift & SwiftUI
          许可协议：Apache License 2.0 with Runtime Library Exception.

        • libz & libarchive / BSDTar
          许可协议：zlib license / Simplified BSD License.
        """
        alert.addButton(withTitle: "确定")
        alert.runModal()
    }
}

