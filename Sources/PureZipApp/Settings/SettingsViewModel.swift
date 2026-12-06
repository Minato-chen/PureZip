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
    public var defaultCompressionFormat: String {
        get { prefs.defaultCompressionFormat }
        set { prefs.defaultCompressionFormat = newValue; objectWillChange.send() }
    }
    public var preserveMacMetadataOnCompress: Bool {
        get { prefs.preserveMacMetadataOnCompress }
        set { prefs.preserveMacMetadataOnCompress = newValue; objectWillChange.send() }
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
    public var extractionConflictPolicy: String {
        get { prefs.extractionConflictPolicy }
        set { prefs.extractionConflictPolicy = newValue; objectWillChange.send() }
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
        defaultCompressionFormat = "zip"
        preserveMacMetadataOnCompress = false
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

