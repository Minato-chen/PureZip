import AppKit
import SwiftUI
import Combine
import ArchiveCore
import ArchiveEngines

// MARK: - Settings View Model

@MainActor
public final class SettingsViewModel: ObservableObject {
    public let prefs = PureZipPreferences.shared
    @Published public var selectedTab: SettingsView.SettingsTab = .general

    // 1. 通用 (General)
    public var autoLaunchAtLogin: Bool {
        get { prefs.autoLaunchAtLogin }
        set { prefs.autoLaunchAtLogin = newValue; objectWillChange.send() }
    }
    public var appearanceMode: String {
        get { prefs.appearanceMode }
        set { prefs.appearanceMode = newValue; objectWillChange.send() }
    }
    @Published public var showLanguageRestartNotice: Bool = false

    public var appLanguage: String {
        get { prefs.appLanguage }
        set {
            prefs.appLanguage = newValue
            PureZipLocalization.shared.setLanguage(newValue)
            showLanguageRestartNotice = true
            objectWillChange.send()
        }
    }
    public var dockIconVisibilityMode: String {
        get { prefs.dockIconVisibilityMode }
        set { prefs.dockIconVisibilityMode = newValue; objectWillChange.send() }
    }
    public var selectedDefaultViewMode: DeskViewMode {
        get {
            switch prefs.defaultViewMode.lowercased() {
            case "icons", "图标": return .icons
            case "columns", "分栏": return .columns
            default: return .list
            }
        }
        set {
            prefs.defaultViewMode = newValue.rawValue
            objectWillChange.send()
        }
    }
    public var defaultViewMode: String {
        get { prefs.defaultViewMode }
        set { prefs.defaultViewMode = newValue; objectWillChange.send() }
    }
    public var includeAuxiliary: Bool {
        get { prefs.includeAuxiliary }
        set { prefs.includeAuxiliary = newValue; objectWillChange.send() }
    }
    public var hoverPreviewEnabled: Bool {
        get { prefs.hoverPreviewEnabled }
        set { prefs.hoverPreviewEnabled = newValue; objectWillChange.send() }
    }
    public var hoverPreviewFrameless: Bool {
        get { prefs.hoverPreviewFrameless }
        set { prefs.hoverPreviewFrameless = newValue; objectWillChange.send() }
    }

    // 2. 压缩 (Compression)
    public var compressionPurpose: ArchiveCreationPurpose {
        get { prefs.compressionPurpose }
        set { prefs.compressionPurpose = newValue; objectWillChange.send() }
    }
    public var compressionLevel: Int {
        get { prefs.compressionLevel }
        set { prefs.compressionLevel = newValue; objectWillChange.send() }
    }
    public var defaultCreateSplitVolumes: Bool {
        get { prefs.defaultCreateSplitVolumes }
        set { prefs.defaultCreateSplitVolumes = newValue; objectWillChange.send() }
    }

    // 3. 解压 (Extraction)
    public var quickExtractOnDoubleClick: Bool {
        get { prefs.quickExtractOnDoubleClick }
        set { prefs.quickExtractOnDoubleClick = newValue; objectWillChange.send() }
    }
    public var extractionPostAction: String {
        get { prefs.extractionPostAction }
        set { prefs.extractionPostAction = newValue; objectWillChange.send() }
    }
    public var autoCloseAfterExtraction: Bool {
        get { prefs.autoCloseAfterExtraction }
        set { prefs.autoCloseAfterExtraction = newValue; objectWillChange.send() }
    }
    public var autoExcludeSystemAuxiliary: Bool {
        get { prefs.autoExcludeSystemAuxiliary }
        set { prefs.autoExcludeSystemAuxiliary = newValue; objectWillChange.send() }
    }
    public var autoFilterDMGAuxiliary: Bool {
        get { prefs.autoFilterDMGAuxiliary }
        set { prefs.autoFilterDMGAuxiliary = newValue; objectWillChange.send() }
    }

    // 4. Pure Actions
    public var pureActionsQuickInstall: Bool {
        get { prefs.pureActionsQuickInstall }
        set { prefs.pureActionsQuickInstall = newValue; objectWillChange.send() }
    }
    public var pureActionsPostAction: String {
        get { prefs.pureActionsPostAction }
        set { prefs.pureActionsPostAction = newValue; objectWillChange.send() }
    }
    public var pureActionsAutoClose: Bool {
        get { prefs.pureActionsAutoClose }
        set { prefs.pureActionsAutoClose = newValue; objectWillChange.send() }
    }

    public static let allPureActionsFormats: [String] = [
        "PDF", "纯文本", "Markdown", "RTF", "CSV", "Word", "Excel", "PowerPoint", "EPUB",
        "JPEG", "PNG", "GIF", "WebP", "HEIF / HEIC", "TIFF", "BMP", "SVG",
        "MP3", "M4A / AAC", "WAV", "FLAC", "OGG",
        "MP4 / M4V", "MOV", "MKV", "WebM", "AVI",
        "HTML", "XML", "JSON", "YAML", "Plist"
    ]
    public var pureActionsAllowedFormats: Set<String> {
        get { prefs.pureActionsAllowedFormats }
        set { prefs.pureActionsAllowedFormats = newValue; objectWillChange.send() }
    }

    // 5. Pure Capsule
    public var openWithCapsuleByDefault: Bool {
        get { prefs.openWithCapsuleByDefault }
        set { prefs.openWithCapsuleByDefault = newValue; objectWillChange.send() }
    }
    public var useLiquidGlass: Bool {
        get { prefs.useLiquidGlass }
        set { prefs.useLiquidGlass = newValue; objectWillChange.send() }
    }
    public var useColorWindowButtons: Bool {
        get { prefs.useColorWindowButtons }
        set { prefs.useColorWindowButtons = newValue; objectWillChange.send() }
    }
    public var capsuleWindowAllowEditing: Bool {
        get { prefs.capsuleWindowAllowEditing }
        set { prefs.capsuleWindowAllowEditing = newValue; objectWillChange.send() }
    }

    // 5.5. Pure Desk
    public var deskVideoAutoPlay: Bool {
        get { prefs.deskVideoAutoPlay }
        set { prefs.deskVideoAutoPlay = newValue; objectWillChange.send() }
    }
    public var deskAudioAutoPlay: Bool {
        get { prefs.deskAudioAutoPlay }
        set { prefs.deskAudioAutoPlay = newValue; objectWillChange.send() }
    }
    public var deskMediaAlwaysMute: Bool {
        get { prefs.deskMediaAlwaysMute }
        set { prefs.deskMediaAlwaysMute = newValue; objectWillChange.send() }
    }
    public var deskUnsavedChangesAction: String {
        get { prefs.deskUnsavedChangesAction }
        set { prefs.deskUnsavedChangesAction = newValue; objectWillChange.send() }
    }
    public var deskDuplicateNamingAction: String {
        get { prefs.deskDuplicateNamingAction }
        set { prefs.deskDuplicateNamingAction = newValue; objectWillChange.send() }
    }
    public var deskConfirmLargeBatchOperations: Bool {
        get { prefs.deskConfirmLargeBatchOperations }
        set { prefs.deskConfirmLargeBatchOperations = newValue; objectWillChange.send() }
    }

    // 6. Pure Shelf
    public var pureShelfMainWindowEnabled: Bool {
        get { prefs.pureShelfMainWindowEnabled }
        set { prefs.pureShelfMainWindowEnabled = newValue; objectWillChange.send() }
    }
    public var pureShelfMainWindowDropAction: String {
        get { prefs.pureShelfMainWindowDropAction }
        set { prefs.pureShelfMainWindowDropAction = newValue; objectWillChange.send() }
    }
    public var enablePureShelf: Bool {
        get { prefs.enablePureShelf }
        set { prefs.enablePureShelf = newValue; objectWillChange.send() }
    }
    public var pureShelfColorIndex: Int {
        get { prefs.pureShelfColorIndex }
        set { prefs.pureShelfColorIndex = newValue; objectWillChange.send() }
    }
    public var pureShelfColorIntensity: Double {
        get { prefs.pureShelfColorIntensity }
        set { prefs.pureShelfColorIntensity = newValue; objectWillChange.send() }
    }
    public var pureShelfAutoClearAfterPackaging: Bool {
        get { prefs.pureShelfAutoClearAfterPackaging }
        set { prefs.pureShelfAutoClearAfterPackaging = newValue; objectWillChange.send() }
    }
    public var pureShelfRemoveOnDragOut: Bool {
        get { prefs.pureShelfRemoveOnDragOut }
        set { prefs.pureShelfRemoveOnDragOut = newValue; objectWillChange.send() }
    }
    public var pureShelfDefaultFormat: String {
        get { prefs.pureShelfDefaultFormat }
        set { prefs.pureShelfDefaultFormat = newValue; objectWillChange.send() }
    }
    public var pureShelfKeepWindowPinned: Bool {
        get { prefs.pureShelfKeepWindowPinned }
        set { prefs.pureShelfKeepWindowPinned = newValue; objectWillChange.send() }
    }
    public var pureShelfShowCountBadge: Bool {
        get { prefs.pureShelfShowCountBadge }
        set { prefs.pureShelfShowCountBadge = newValue; objectWillChange.send() }
    }

    // 7. 格式关联 (Associations)
    private var cancellables = Set<AnyCancellable>()
    public var associationStore: ArchiveAssociationStore {
        ArchiveAssociationStore.shared
    }
    public var totalAssociatedCount: Int {
        associationStore.associatedExtensionCount
    }
    public var associationState: [String: Bool] {
        get {
            var map: [String: Bool] = [:]
            for d in associationStore.descriptors {
                map[d.id] = (associationStore.coverage(for: d.id) == .associated)
            }
            return map
        }
        set {
            objectWillChange.send()
        }
    }

    // 8. 维护与存储 (Maintenance)
    public var tempFileSizeString: String {
        prefs.tempFileSizeString
    }
    public var isCleaningTemp: Bool = false
    public var xpcIsolationEnabled: Bool {
        get { prefs.xpcIsolationEnabled }
        set { prefs.xpcIsolationEnabled = newValue; objectWillChange.send() }
    }
    public var sqliteWALCacheSizeMB: Int {
        get { prefs.sqliteWALCacheSizeMB }
        set { prefs.sqliteWALCacheSizeMB = newValue; objectWillChange.send() }
    }
    public var maxWorkerThreads: Int = ProcessInfo.processInfo.activeProcessorCount

    // 9. 关于 (About)
    public var updateManager: PureZipUpdateManager {
        PureZipUpdateManager.shared
    }
    public var autoCheckUpdates: Bool {
        get { prefs.autoCheckUpdates }
        set { prefs.autoCheckUpdates = newValue; objectWillChange.send() }
    }
    public var updateStatusText: String {
        get { updateManager.statusMessage }
        set { updateManager.statusMessage = newValue; objectWillChange.send() }
    }
    public var isCheckingUpdates: Bool {
        updateManager.isChecking
    }
    @Published public var showOpenSourceLicenses: Bool = false

    public static let pureShelfPalette: [Color] = [
        Color(red: 0.05, green: 0.48, blue: 0.98),
        Color(red: 0.18, green: 0.65, blue: 0.95),
        Color(red: 0.91, green: 0.20, blue: 0.48),
        Color(red: 0.92, green: 0.34, blue: 0.34),
        Color(red: 0.95, green: 0.60, blue: 0.29),
        Color(red: 0.95, green: 0.79, blue: 0.30),
        Color(red: 0.25, green: 0.68, blue: 0.38),
        Color(red: 0.55, green: 0.55, blue: 0.58)
    ]

    public init() {
        ArchiveAssociationStore.shared.objectWillChange
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                self?.objectWillChange.send()
            }
            .store(in: &cancellables)

        PureZipUpdateManager.shared.objectWillChange
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                self?.objectWillChange.send()
            }
            .store(in: &cancellables)

        PureZipLocalization.shared.objectWillChange
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                self?.objectWillChange.send()
            }
            .store(in: &cancellables)
    }

    public func selectAllPureActionsFormats() {
        pureActionsAllowedFormats = Set(Self.allPureActionsFormats)
    }

    public func deselectAllPureActionsFormats() {
        pureActionsAllowedFormats = []
    }

    public func togglePureActionsFormat(_ format: String) {
        var set = pureActionsAllowedFormats
        if set.contains(format) {
            set.remove(format)
        } else {
            set.insert(format)
        }
        pureActionsAllowedFormats = set
    }

    public func resetCompressionDefaults() {
        compressionPurpose = .general
        compressionLevel = 2
        defaultCreateSplitVolumes = false
    }

    public func toggleAssociation(_ key: String) {
        associationStore.toggleAssociation(for: key)
    }

    public func selectAllAssociations() {
        associationStore.selectAllAssociations()
    }

    public func deselectAllAssociations() {
        associationStore.deselectAllAssociations()
    }

    public func applyRecommendedAssociations() {
        associationStore.applyRecommendedAssociations()
    }

    public func refreshAssociations() {
        associationStore.refresh()
    }

    public func cleanTemporaryFiles() {
        prefs.cleanTemporaryFiles()
        objectWillChange.send()
    }

    public func checkForUpdates() {
        updateManager.checkForUpdates(userInitiated: true)
    }

    public func resetAllSettings() {
        prefs.resetAllSettings()
        objectWillChange.send()
    }
}

// MARK: - Main Settings View

public struct SettingsView: View {
    @ObservedObject var session: ArchiveBrowsingSession
    @StateObject private var model = SettingsViewModel()
    @ObservedObject private var extensionManager = FinderSyncExtensionManager.shared
    @Environment(\.colorScheme) private var colorScheme

    public enum SettingsTab: String, CaseIterable, Identifiable {
        case general       = "通用"
        case archive       = "压缩与解压"
        case workspace     = "浏览与浮窗"
        case shelfActions  = "托盘与动作"
        case extensions    = "扩展与关联"
        case about         = "关于"

        public static let pureShelf: SettingsTab = .shelfActions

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
                            case .workspace:
                                workspaceTabContent
                            case .shelfActions:
                                shelfActionsTabContent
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
        .frame(width: 720, height: 580)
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
        VStack(alignment: .leading, spacing: 20) {
            NativeSettingsGroup(title: L10n.t("系统启动")) {
                NativeSettingsCard {
                    NativeSettingsRow(title: L10n.t("开机自动启动 PureZip")) {
                        Toggle("", isOn: $model.autoLaunchAtLogin)
                            .labelsHidden()
                            .toggleStyle(.switch)
                    }

                    Divider().opacity(0.55)

                    NativeSettingsNote("启用后，Mac 开机登录时 PureZip 会在后台静默待命，随时响应访达右键与菜单栏托盘。")
                }
            }

            NativeSettingsGroup(title: L10n.t("外观、程序坞与语言")) {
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

                    NativeSettingsRow(
                        title: L10n.t("程序坞（Dock）图标"),
                        subtitle: L10n.t("选择 PureZip 在程序坞中的常驻行为。")
                    ) {
                        Picker("", selection: $model.dockIconVisibilityMode) {
                            Text(L10n.t("始终隐藏（默认）")).tag("never")
                            Text(L10n.t("仅在有窗口时显示")).tag("activeWindows")
                            Text(L10n.t("始终显示")).tag("always")
                        }
                        .labelsHidden()
                        .frame(width: 170)
                    }

                    Divider().opacity(0.55)

                    NativeSettingsRow(
                        title: L10n.t("应用语言"),
                        subtitle: L10n.t("跟随系统语言，或为 PureZip 单独指定语言。")
                    ) {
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

            NativeSettingsGroup(title: L10n.t("临时文件与维护")) {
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
                        subtitle: L10n.t("语言、通用、压缩、解压、Pure Actions 和 Pure Shelf 将恢复默认值")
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

    private var archiveTabContent: some View {
        VStack(alignment: .leading, spacing: 20) {
            NativeSettingsGroup(title: "默认用途与压缩强度") {
                Button("恢复默认压缩设置") {
                    model.resetCompressionDefaults()
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            } content: {
                NativeSettingsCard {
                    // 5 Native Purpose Tiles
                    HStack(spacing: 8) {
                        let purposes: [ArchiveCreationPurpose] = [.general, .windows, .mac, .linux, .smallest]
                        ForEach(purposes) { purpose in
                            let isSelected = model.compressionPurpose == purpose
                            Button {
                                model.compressionPurpose = purpose
                            } label: {
                                VStack(spacing: 5) {
                                    Image(systemName: purpose.systemImage)
                                        .font(.system(size: 18, weight: .medium))
                                        .foregroundStyle(isSelected ? Color.accentColor : .secondary)
                                        .frame(height: 22)

                                    Text(purpose.title)
                                        .font(.system(size: 12, weight: .semibold))
                                        .foregroundStyle(.primary)
                                        .lineLimit(1)

                                    Text(purpose.subtitle)
                                        .font(.system(size: 10))
                                        .foregroundStyle(.secondary)
                                        .lineLimit(1)
                                }
                                .padding(.horizontal, 6)
                                .padding(.vertical, 10)
                                .frame(maxWidth: .infinity)
                                .background(
                                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                                        .fill(isSelected
                                              ? Color.accentColor.opacity(colorScheme == .dark ? 0.18 : 0.12)
                                              : (colorScheme == .dark ? Color.white.opacity(0.04) : Color.white))
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                                        .stroke(isSelected ? Color.accentColor : Color(NSColor.separatorColor).opacity(0.45), lineWidth: isSelected ? 1.5 : 0.5)
                                )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(14)

                    Divider().opacity(0.55)

                    // Mode Details Summary
                    VStack(alignment: .leading, spacing: 10) {
                        HStack(spacing: 8) {
                            Image(systemName: model.compressionPurpose.systemImage)
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(Color.accentColor)

                            Text("\(model.compressionPurpose.title) · 模式说明")
                                .font(.system(size: 12.5, weight: .semibold))
                                .foregroundStyle(.primary)

                            Spacer()

                            Text(model.compressionPurpose.formatBadge)
                                .font(.system(size: 10.5, weight: .semibold))
                                .padding(.horizontal, 8)
                                .padding(.vertical, 2.5)
                                .background(Color.accentColor.opacity(0.14))
                                .foregroundStyle(Color.accentColor)
                                .clipShape(Capsule())
                        }

                        VStack(alignment: .leading, spacing: 7) {
                            ForEach(model.compressionPurpose.advantagesList) { item in
                                HStack(alignment: .top, spacing: 7) {
                                    Circle()
                                        .fill(Color.accentColor)
                                        .frame(width: 5, height: 5)
                                        .padding(.top, 5)
                                    VStack(alignment: .leading, spacing: 1.5) {
                                        Text(item.title)
                                            .font(.system(size: 12, weight: .medium))
                                            .foregroundStyle(.primary)
                                        Text(item.detail)
                                            .font(.system(size: 11))
                                            .foregroundStyle(.secondary)
                                            .fixedSize(horizontal: false, vertical: true)
                                    }
                                }
                            }
                        }
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 11)

                    Divider().opacity(0.55)

                    // Native Compression Strength Slider
                    NativeSettingsRow(
                        title: "默认压缩强度（\(levelName(for: model.compressionLevel))）",
                        subtitle: "\(levelDescription(for: model.compressionLevel)) · 修改仅应用于当前选中的用途"
                    ) {
                        HStack(spacing: 8) {
                            Text("更快")
                                .font(.system(size: 11))
                                .foregroundStyle(.secondary)
                            Slider(
                                value: Binding(
                                    get: { Double(model.compressionLevel) },
                                    set: { model.compressionLevel = Int($0.rounded()) }
                                ),
                                in: 0...4,
                                step: 1
                            )
                            .frame(width: 150)
                            Text("更小")
                                .font(.system(size: 11))
                                .foregroundStyle(.secondary)
                        }
                    }

                    Divider().opacity(0.55)

                    NativeSettingsRow(
                        title: "默认创建分卷压缩包",
                        subtitle: "新建压缩包时自动启用分卷"
                    ) {
                        Toggle("", isOn: $model.defaultCreateSplitVolumes)
                            .labelsHidden()
                            .toggleStyle(.switch)
                    }
                }
            }

            NativeSettingsGroup(title: "解压与内容过滤") {
                NativeSettingsCard {
                    NativeSettingsRow(
                        title: "双击时快速解压",
                        subtitle: "开启后双击压缩包立刻解压到所在文件夹，跳过浏览步骤。"
                    ) {
                        Toggle("", isOn: $model.quickExtractOnDoubleClick)
                            .labelsHidden()
                            .toggleStyle(.switch)
                    }

                    Divider().opacity(0.55)

                    NativeSettingsRow(
                        title: "全部解压后如何处理压缩包",
                        subtitle: "全部解压完成后，选择保留或移入废纸篓"
                    ) {
                        Picker("", selection: $model.extractionPostAction) {
                            Text("每次均询问").tag("每次均询问")
                            Text("保留压缩包").tag("保留压缩包")
                            Text("移入废纸篓").tag("移入废纸篓")
                        }
                        .labelsHidden()
                        .frame(width: 135)
                    }

                    Divider().opacity(0.55)

                    NativeSettingsRow(
                        title: "自动关闭压缩包",
                        subtitle: "全部解压完成并保留压缩包后，自动关闭窗口"
                    ) {
                        Toggle("", isOn: $model.autoCloseAfterExtraction)
                            .labelsHidden()
                            .toggleStyle(.switch)
                    }

                    Divider().opacity(0.55)

                    NativeSettingsRow(
                        title: "自动排除系统辅助文件",
                        subtitle: "过滤 macOS、Windows 生成的辅助文件"
                    ) {
                        Toggle("", isOn: $model.autoExcludeSystemAuxiliary)
                            .labelsHidden()
                            .toggleStyle(.switch)
                    }

                    Divider().opacity(0.55)

                    NativeSettingsRow(
                        title: "自动过滤 DMG 安装辅助文件",
                        subtitle: "过滤隐藏布局文件与 Applications 替身"
                    ) {
                        Toggle("", isOn: $model.autoFilterDMGAuxiliary)
                            .labelsHidden()
                            .toggleStyle(.switch)
                    }

                    Divider().opacity(0.55)

                    NativeSettingsNote("明确选中的项目、用户隐藏文件和应用包内容都会保留。")
                }
            }
        }
    }

    // MARK: - Tab 3: 浏览与浮窗 (Workspace & Capsule)

    private var workspaceTabContent: some View {
        VStack(alignment: .leading, spacing: 20) {
            NativeSettingsGroup(title: "浏览与悬浮预览") {
                NativeSettingsCard {
                    NativeSettingsRow(
                        title: L10n.t("默认浏览视图"),
                        subtitle: L10n.t("打开归档时默认采用的浏览视图布局。")
                    ) {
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
                        .frame(width: 196)
                    }

                    Divider().opacity(0.55)

                    NativeSettingsRow(
                        title: "显示辅助项目",
                        subtitle: "显示通常隐藏的系统辅助文件"
                    ) {
                        Toggle("", isOn: Binding(
                            get: { model.includeAuxiliary },
                            set: { newVal in
                                model.includeAuxiliary = newVal
                                session.includeAuxiliary = newVal
                                try? session.refreshDisplayedEntries()
                            }
                        ))
                        .labelsHidden()
                        .toggleStyle(.switch)
                    }

                    Divider().opacity(0.55)

                    NativeSettingsRow(
                        title: "悬浮预览",
                        subtitle: "停留 1 秒，预览图片与文档"
                    ) {
                        Toggle("", isOn: $model.hoverPreviewEnabled)
                            .labelsHidden()
                            .toggleStyle(.switch)
                    }

                    if model.hoverPreviewEnabled {
                        Divider().opacity(0.55)

                        NativeSettingsRow(
                            title: "无外框预览（纯内容悬浮）",
                            subtitle: "直接贴合图片与文档外形展示，去除四周卡片与多余边框"
                        ) {
                            Toggle("", isOn: $model.hoverPreviewFrameless)
                                .labelsHidden()
                                .toggleStyle(.switch)
                        }
                    }
                }
            }

            NativeSettingsGroup(title: "Pure Desk 媒体播放与编辑安全") {
                NativeSettingsCard {
                    NativeSettingsRow(
                        title: "视频预览播放行为",
                        subtitle: "在右侧属性栏选中视频文件时的初始行为。"
                    ) {
                        Picker("", selection: $model.deskVideoAutoPlay) {
                            Text("默认静音自动开始播放").tag(true)
                            Text("仅展示封面等待手动点击").tag(false)
                        }
                        .labelsHidden()
                        .frame(width: 195)
                    }

                    Divider().opacity(0.55)

                    NativeSettingsRow(
                        title: "音频自动播放行为",
                        subtitle: "在右侧属性栏选中音频文件时的初始行为。"
                    ) {
                        Picker("", selection: $model.deskAudioAutoPlay) {
                            Text("默认自动开始播放").tag(true)
                            Text("等待手动点击播放 (推荐)").tag(false)
                        }
                        .labelsHidden()
                        .frame(width: 195)
                    }

                    Divider().opacity(0.55)

                    NativeSettingsRow(
                        title: "音视频是否默认静音",
                        subtitle: "预览音视频文件时是否始终以静音状态启动。"
                    ) {
                        Picker("", selection: $model.deskMediaAlwaysMute) {
                            Text("始终静音 (推荐)").tag(true)
                            Text("不静音 (开启声音)").tag(false)
                        }
                        .labelsHidden()
                        .frame(width: 165)
                    }

                    Divider().opacity(0.55)

                    NativeSettingsRow(
                        title: "关闭窗口时存在未保存修改",
                        subtitle: "在工作区进行了增删改但未按 ⌘S 时关闭窗口的动作。"
                    ) {
                        Picker("", selection: $model.deskUnsavedChangesAction) {
                            Text("每次均询问 (默认)").tag("ask")
                            Text("自动保存并退出").tag("autoSave")
                            Text("放弃修改").tag("discard")
                        }
                        .labelsHidden()
                        .frame(width: 165)
                    }

                    Divider().opacity(0.55)

                    NativeSettingsRow(
                        title: "同名文件拖入处理",
                        subtitle: "向工作区拖入与现有条目同名文件时的默认处理方式。"
                    ) {
                        Picker("", selection: $model.deskDuplicateNamingAction) {
                            Text("自动重命名为副本").tag("autoRename")
                            Text("询问覆盖或保留双方").tag("ask")
                        }
                        .labelsHidden()
                        .frame(width: 175)
                    }

                    Divider().opacity(0.55)

                    NativeSettingsRow(
                        title: "大批量增删保存时二次确认",
                        subtitle: "当单次保存的修改项较多时，弹窗提示并确认，防止误操作破坏归档。"
                    ) {
                        Toggle("", isOn: $model.deskConfirmLargeBatchOperations)
                            .labelsHidden()
                            .toggleStyle(.switch)
                    }
                }
            }

            NativeSettingsGroup(title: "Pure Capsule 浮窗") {
                NativeSettingsCard {
                    NativeSettingsRow(
                        title: "默认用 Pure Capsule 打开",
                        subtitle: "从 Finder 打开压缩包时优先使用 Pure Capsule 浮窗"
                    ) {
                        Toggle("", isOn: $model.openWithCapsuleByDefault)
                            .labelsHidden()
                            .toggleStyle(.switch)
                    }

                    Divider().opacity(0.55)

                    NativeSettingsRow(
                        title: "使用 Liquid Glass 材质",
                        subtitle: "关闭后使用经典毛玻璃材质，即时应用于 Pure Capsule 浮窗"
                    ) {
                        Toggle("", isOn: $model.useLiquidGlass)
                            .labelsHidden()
                            .toggleStyle(.switch)
                    }

                    Divider().opacity(0.55)

                    NativeSettingsRow(
                        title: "使用彩色窗口控制按钮",
                        subtitle: "关闭后按钮恢复未着色外观，置顶时仍保留高亮状态"
                    ) {
                        Toggle("", isOn: $model.useColorWindowButtons)
                            .labelsHidden()
                            .toggleStyle(.switch)
                    }

                    Divider().opacity(0.55)

                    NativeSettingsRow(
                        title: L10n.t("允许在 Pure Capsule 浮窗中修改归档"),
                        subtitle: L10n.t("开启后支持拖入添加文件、右键重命名和删除，且变动将立即自动保存；关闭时 Pure Capsule 保持只读安全状态。")
                    ) {
                        Toggle("", isOn: $model.capsuleWindowAllowEditing)
                            .labelsHidden()
                            .toggleStyle(.switch)
                    }
                }
            }
        }
    }

    // MARK: - Tab 4: 托盘与动作 (Pure Shelf & Pure Actions)

    private var shelfActionsTabContent: some View {
        VStack(alignment: .leading, spacing: 20) {
            NativeSettingsGroup(title: "Pure Shelf 菜单栏中转站") {
                NativeSettingsCard {
                    NativeSettingsRow(
                        title: "启用菜单栏托盘",
                        subtitle: "在屏幕右上角常驻图标，支持随时随地向托盘拖入文件。"
                    ) {
                        Toggle("", isOn: $model.enablePureShelf)
                            .labelsHidden()
                            .toggleStyle(.switch)
                    }

                    Divider().opacity(0.55)

                    NativeSettingsRow(
                        title: "从暂存盒向外拖出文件后",
                        subtitle: "长距离拖拽中继时，文件被拖出到目标文件夹或应用后的行为。"
                    ) {
                        Picker("", selection: $model.pureShelfRemoveOnDragOut) {
                            Text("自动从暂存盒移出（推荐）").tag(true)
                            Text("继续保留在盒中").tag(false)
                        }
                        .labelsHidden()
                        .frame(width: 190)
                    }

                    Divider().opacity(0.55)

                    NativeSettingsRow(
                        title: "保持托盘浮窗置顶",
                        subtitle: "打开托盘时默认固定图钉，切换到其他应用时不自动关闭。"
                    ) {
                        Toggle("", isOn: $model.pureShelfKeepWindowPinned)
                            .labelsHidden()
                            .toggleStyle(.switch)
                    }

                    Divider().opacity(0.55)

                    NativeSettingsRow(
                        title: "显示暂存数量角标",
                        subtitle: "在菜单栏图标旁实时标注当前 Pure Shelf 中的文件数量。"
                    ) {
                        Toggle("", isOn: $model.pureShelfShowCountBadge)
                            .labelsHidden()
                            .toggleStyle(.switch)
                    }

                    Divider().opacity(0.55)

                    NativeSettingsRow(
                        title: "默认打包格式",
                        subtitle: "从暂存盒一键打包时所采用的归档格式。"
                    ) {
                        Picker("", selection: $model.pureShelfDefaultFormat) {
                            Text("ZIP 格式 (.zip)").tag("zip")
                            Text("7-Zip 格式 (.7z)").tag("7z")
                            Text("Tarball 格式 (.tar.gz)").tag("tar.gz")
                        }
                        .labelsHidden()
                        .frame(width: 165)
                    }

                    Divider().opacity(0.55)

                    NativeSettingsRow(
                        title: "打包后自动清空",
                        subtitle: "归档文件创建成功后，自动从托盘中清空已暂存的项目。"
                    ) {
                        Toggle("", isOn: $model.pureShelfAutoClearAfterPackaging)
                            .labelsHidden()
                            .toggleStyle(.switch)
                    }
                }
            }

            NativeSettingsGroup(title: "Pure Actions 应用安装") {
                NativeSettingsCard {
                    NativeSettingsRow(
                        title: "快捷安装",
                        subtitle: "安装时移除下载来源标记，可能减少 macOS 的安全提示。仅在信任应用来源时开启。"
                    ) {
                        Toggle("", isOn: $model.pureActionsQuickInstall)
                            .labelsHidden()
                            .toggleStyle(.switch)
                    }

                    Divider().opacity(0.55)

                    NativeSettingsRow(
                        title: "如何处理压缩包",
                        subtitle: "应用安装完成后，选择保留或移入废纸篓"
                    ) {
                        Picker("", selection: $model.pureActionsPostAction) {
                            Text("每次均询问").tag("每次均询问")
                            Text("保留压缩包").tag("保留压缩包")
                            Text("移入废纸篓").tag("移入废纸篓")
                        }
                        .labelsHidden()
                        .frame(width: 135)
                    }

                    Divider().opacity(0.55)

                    NativeSettingsRow(
                        title: "自动关闭压缩包",
                        subtitle: "应用安装完成并保留压缩包后，自动关闭窗口"
                    ) {
                        Toggle("", isOn: $model.pureActionsAutoClose)
                            .labelsHidden()
                            .toggleStyle(.switch)
                    }
                }
            }

            NativeSettingsGroup(title: "允许直接打开的文件格式") {
                HStack(spacing: 8) {
                    Text("\(model.pureActionsAllowedFormats.count) / \(SettingsViewModel.allPureActionsFormats.count)")
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(.secondary)
                    Button("全选") {
                        model.selectAllPureActionsFormats()
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    Button("全不选") {
                        model.deselectAllPureActionsFormats()
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }
            } content: {
                NativeSettingsCard {
                    VStack(alignment: .leading, spacing: 14) {
                        pureActionsFormatCategory(title: "文档", items: ["PDF", "纯文本", "Markdown", "RTF", "CSV", "Word", "Excel", "PowerPoint", "EPUB"])
                        Divider().opacity(0.45)
                        pureActionsFormatCategory(title: "图像", items: ["JPEG", "PNG", "GIF", "WebP", "HEIF / HEIC", "TIFF", "BMP", "SVG"])
                        Divider().opacity(0.45)
                        pureActionsFormatCategory(title: "音频", items: ["MP3", "M4A / AAC", "WAV", "FLAC", "OGG"])
                        Divider().opacity(0.45)
                        pureActionsFormatCategory(title: "视频", items: ["MP4 / M4V", "MOV", "MKV", "WebM", "AVI"])
                        Divider().opacity(0.45)
                        pureActionsFormatCategory(title: "数据与网页", items: ["HTML", "XML", "JSON", "YAML", "Plist"])
                    }
                    .padding(14)
                }
            }
        }
    }

    private func pureActionsFormatCategory(title: String, items: [String]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(.secondary)

            LazyVGrid(columns: [GridItem(.adaptive(minimum: 112), alignment: .leading)], spacing: 8) {
                ForEach(items, id: \.self) { item in
                    Toggle(item, isOn: Binding(
                        get: { model.pureActionsAllowedFormats.contains(item) },
                        set: { _ in model.togglePureActionsFormat(item) }
                    ))
                    .toggleStyle(.checkbox)
                    .font(.system(size: 12))
                }
            }
        }
    }

    // MARK: - Tab 5: 扩展与关联 (Extensions & Associations)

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

    // MARK: - Tab 6: 关于 (About)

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

    private func levelName(for level: Int) -> String {
        switch level {
        case 0: return "最快"
        case 1: return "较快"
        case 2: return "均衡"
        case 3: return "偏小"
        default: return "最小"
        }
    }

    private func levelDescription(for level: Int) -> String {
        switch level {
        case 0: return "以极快速度存储，压缩率较低"
        case 1: return "速度优先，适合大型日志"
        case 2: return "兼顾速度和大小"
        case 3: return "较好压缩比，适合日常传输"
        default: return "最大化压缩比，耗时较长"
        }
    }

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

// MARK: - Native macOS Settings Building Blocks

private struct NativeSettingsGroup<Trailing: View, Content: View>: View {
    let title: String
    @ViewBuilder let trailing: () -> Trailing
    @ViewBuilder let content: () -> Content

    init(title: String, @ViewBuilder content: @escaping () -> Content) where Trailing == EmptyView {
        self.title = title
        self.trailing = { EmptyView() }
        self.content = content
    }

    init(title: String, @ViewBuilder trailing: @escaping () -> Trailing, @ViewBuilder content: @escaping () -> Content) {
        self.title = title
        self.trailing = trailing
        self.content = content
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .center) {
                Text(title)
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(.primary)
                Spacer()
                trailing()
            }
            .padding(.horizontal, 4)

            content()
        }
    }
}

private struct NativeSettingsCard<Content: View>: View {
    @Environment(\.colorScheme) private var colorScheme
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(colorScheme == .dark ? Color(white: 0.16) : Color(white: 0.965))
        )
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(Color(NSColor.separatorColor).opacity(colorScheme == .dark ? 0.45 : 0.35), lineWidth: 0.5)
        )
    }
}

private struct NativeSettingsRow<Control: View>: View {
    let title: String
    var subtitle: String? = nil
    @ViewBuilder let control: () -> Control

    var body: some View {
        HStack(alignment: .center, spacing: 16) {
            VStack(alignment: .leading, spacing: 2.5) {
                Text(title)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(.primary)
                if let subtitle, !subtitle.isEmpty {
                    Text(subtitle)
                        .font(.system(size: 11.5))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 12)
            control()
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 11)
    }
}

private struct NativeSettingsNote: View {
    let text: String

    init(_ text: String) {
        self.text = text
    }

    var body: some View {
        Text(text)
            .font(.system(size: 11.5))
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
    }
}

// MARK: - Brand Logo Views (Preserved Public API)

public struct PureZipLogoSymbolView: View {
    public let size: CGFloat

    public init(size: CGFloat = 28) {
        self.size = size
    }

    public var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.26, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [Color(white: 0.97), Color(white: 0.89)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .overlay(
                    RoundedRectangle(cornerRadius: size * 0.26, style: .continuous)
                        .stroke(Color.black.opacity(0.08), lineWidth: 0.5)
                )
                .shadow(color: Color.black.opacity(0.10), radius: size * 0.08, x: 0, y: size * 0.04)
                .frame(width: size, height: size)

            Image(systemName: "shippingbox.fill")
                .font(.system(size: size * 0.50, weight: .medium))
                .foregroundStyle(Color.accentColor)
        }
    }
}

public struct PureZipBrandBadgeView: View {
    public let sublabel: String
    public let logoSize: CGFloat

    public init(_ sublabel: String, logoSize: CGFloat = 28) {
        self.sublabel = sublabel
        self.logoSize = logoSize
    }

    public var body: some View {
        HStack(spacing: 7) {
            PureZipLogoSymbolView(size: logoSize)

            VStack(alignment: .leading, spacing: 0) {
                Text("Pure")
                    .font(.system(size: logoSize * 0.44, weight: .bold, design: .rounded))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                Text(sublabel)
                    .font(.system(size: logoSize * 0.35, weight: .bold, design: .rounded))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            .frame(height: logoSize, alignment: .center)
        }
    }
}
