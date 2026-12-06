import AppKit
import SwiftUI
import ArchiveCore
import ArchiveEngines
import PureZipFinderSupport

/// Observable model managing archive creation configuration state.
@MainActor
public final class ArchiveCreationViewModel: ObservableObject {
    public let sources: [URL]
    @Published public var selectedPurpose: ArchiveCreationPurpose = .windows
    @Published public var selectedFormat: ArchiveFormat = .zip
    @Published public var compressionStrength: ArchiveCompressionStrength = .standard
    @Published public var sliderStep: Int = 2 // 0: 更快, 1: 偏快, 2: 均衡, 3: 偏小, 4: 更小

    // Split Volume & Advanced
    @Published public var isAdvancedExpanded: Bool = false
    @Published public var selectedVolumeSize: ArchiveCreationVolumeSize = .none
    @Published public var customVolumeMB: String = "100"

    // Encryption
    @Published public var enableEncryption: Bool = false
    @Published public var password: String = ""
    @Published public var encryptHeaders: Bool = true
    @Published public var isShowingPasswordPlain: Bool = false

    // Destination & Naming
    @Published public var destinationDirectory: URL
    @Published public var archiveStem: String
    @Published public var compatibilityIssues: [ArchiveCreationPurpose.WindowsCompatibilityIssue] = []
    @Published public var customizedFilenames: [UUID: String] = [:]
    @Published public var isShowingCompatibilitySheet: Bool = false

    // Smart Media Detection
    @Published public var isMediaDominated: Bool = false
    @Published public var detectedMediaCount: Int = 0
    @Published public var detectedTotalCount: Int = 0

    // Creation In-Progress State
    @Published public var isCreating: Bool = false
    @Published public var creationProgress: Double = 0.0
    @Published public var currentProcessingFile: String = ""
    @Published public var processedBytes: Int64 = 0
    @Published public var totalBytes: Int64 = 0
    @Published public var transferSpeedMBs: Double = 0.0
    @Published public var estimatedRemainingSeconds: Double? = nil
    @Published public var creationError: String? = nil

    public var creationStartTime: Date? = nil
    public var creationTask: Task<Void, Never>? = nil

    public init(sources: [URL]) {
        self.sources = sources
        self.destinationDirectory = sources.first?.deletingLastPathComponent() ?? FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first ?? FileManager.default.homeDirectoryForCurrentUser
        let baseStem = FinderArchiveNaming.suggestedStem(for: sources)
        self.archiveStem = baseStem.isEmpty ? "未命名压缩包.zip" : (baseStem.hasSuffix(".zip") ? baseStem : "\(baseStem).zip")
        let defaultPurpose = PureZipPreferences.shared.compressionPurpose
        self.selectedPurpose = defaultPurpose
        self.selectedFormat = defaultPurpose.defaultFormat
        if PureZipPreferences.shared.defaultCreateSplitVolumes {
            self.selectedVolumeSize = .mb100
        }
        detectMediaContent()
        applyPurposePreset(defaultPurpose)
        runCompatibilityCheck()
    }

    private func detectMediaContent() {
        let mediaExtensions: Set<String> = [
            "jpg", "jpeg", "png", "heic", "heif", "gif", "webp", "bmp", "tiff", "tif",
            "cr2", "cr3", "arw", "nef", "dng", "raw", "raf", "orf", "rw2", "pef",
            "mp4", "mov", "m4v", "avi", "mkv", "wmv", "flv", "webm",
            "mp3", "flac", "wav", "aac", "m4a", "ogg", "wma", "aiff"
        ]
        var mediaCount = 0
        var totalCount = 0
        var totalSize: Int64 = 0
        let fm = FileManager.default

        for url in sources {
            var isDir: ObjCBool = false
            if fm.fileExists(atPath: url.path, isDirectory: &isDir) {
                if isDir.boolValue {
                    if let enumerator = fm.enumerator(
                        at: url,
                        includingPropertiesForKeys: [.isRegularFileKey, .fileSizeKey],
                        options: [.skipsHiddenFiles]
                    ) {
                        for case let fileURL as URL in enumerator {
                            guard let vals = try? fileURL.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey]),
                                  vals.isRegularFile == true else { continue }
                            totalCount += 1
                            let sz = Int64(vals.fileSize ?? 0)
                            totalSize += sz
                            if mediaExtensions.contains(fileURL.pathExtension.lowercased()) {
                                mediaCount += 1
                            }
                            if totalCount >= 800 { break }
                        }
                    }
                } else {
                    totalCount += 1
                    if let vals = try? url.resourceValues(forKeys: [.fileSizeKey]) {
                        totalSize += Int64(vals.fileSize ?? 0)
                    }
                    if mediaExtensions.contains(url.pathExtension.lowercased()) {
                        mediaCount += 1
                    }
                }
            }
        }

        self.detectedMediaCount = mediaCount
        self.detectedTotalCount = totalCount
        self.totalBytes = totalSize
        if totalCount > 0 && Double(mediaCount) / Double(totalCount) >= 0.6 {
            self.isMediaDominated = true
            self.sliderStep = 0
            self.compressionStrength = .store
        }
    }

    public func cancelCreation() {
        creationTask?.cancel()
        creationTask = nil
        isCreating = false
        currentProcessingFile = ""
        creationError = nil
    }

    public func applyPurposePreset(_ purpose: ArchiveCreationPurpose) {
        selectedPurpose = purpose
        selectedFormat = purpose.defaultFormat
        let defaultLevel = isMediaDominated ? 0 : PureZipPreferences.shared.compressionLevel
        switch purpose {
        case .general:
            selectedFormat = .zip
            updateStrengthFromStep(defaultLevel)
        case .windows:
            selectedFormat = .zip
            updateStrengthFromStep(defaultLevel)
            runCompatibilityCheck()
        case .mac:
            selectedFormat = .zip
            updateStrengthFromStep(defaultLevel)
        case .linux:
            selectedFormat = .tar
            updateStrengthFromStep(defaultLevel)
        case .smallest:
            selectedFormat = .sevenZip
            compressionStrength = .maximum
            sliderStep = 4
        case .custom:
            updateStrengthFromStep(defaultLevel)
        }
        syncFilenameExtension()
    }

    public func updateStrengthFromStep(_ step: Int) {
        sliderStep = step
        switch step {
        case 0:
            compressionStrength = .store
        case 1:
            compressionStrength = .fastest
        case 2:
            compressionStrength = .standard
        case 3, 4:
            compressionStrength = .maximum
        default:
            compressionStrength = .standard
        }
    }

    public func syncFilenameExtension() {
        let (rawStem, _) = ArchiveOutputFamily.splitArchiveStemAndCompoundExtension(archiveStem)
        let ext = selectedFormat == .sevenZip ? "7z" : selectedFormat.rawValue
        archiveStem = "\(rawStem).\(ext)"
    }

    public func runCompatibilityCheck() {
        let paths = ArchiveCreationPurpose.enumerateRelativePaths(for: sources)
        compatibilityIssues = ArchiveCreationPurpose.validateWindowsCompatibility(paths: paths)
        for issue in compatibilityIssues {
            if customizedFilenames[issue.id] == nil {
                customizedFilenames[issue.id] = issue.suggestedFilename
            }
        }
    }

    public func restoreAllSuggestions() {
        for issue in compatibilityIssues {
            customizedFilenames[issue.id] = issue.suggestedFilename
        }
    }

    public func buildPathRemappings() -> [String: String] {
        var map: [String: String] = [:]
        for issue in compatibilityIssues {
            let orig = issue.originalPath
            let newFilename = customizedFilenames[issue.id]?.trimmingCharacters(in: .whitespaces) ?? issue.suggestedFilename
            guard !newFilename.isEmpty else { continue }
            let parent = (orig as NSString).deletingLastPathComponent
            let newPath = parent.isEmpty ? newFilename : "\(parent)/\(newFilename)"
            if newPath != orig {
                map[orig] = newPath
            }
        }
        return map
    }

    public func chooseDestinationFolder() {
        NSApp.activate(ignoringOtherApps: true)
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = true
        panel.prompt = "选择存储位置"
        if panel.runModal() == .OK, let url = panel.url {
            destinationDirectory = url
        }
    }

    public var strengthDisplayName: String {
        switch sliderStep {
        case 0: return "极速仅存储 (推荐照片/视频)"
        case 1: return "快速压缩"
        case 2: return "均衡压缩"
        case 3: return "高压缩"
        case 4: return "极限压缩"
        default: return "均衡压缩"
        }
    }
}

/// Interactive archive creation configuration dialog.
public struct ArchiveCreationDialogView: View {
    @StateObject private var model: ArchiveCreationViewModel
    @ObservedObject var session: ArchiveBrowsingSession

    public init(sources: [URL], session: ArchiveBrowsingSession) {
        _model = StateObject(wrappedValue: ArchiveCreationViewModel(sources: sources))
        self.session = session
    }

    public var body: some View {
        Group {
            if model.isCreating {
                ArchiveCreationProgressView(model: model, session: session)
            } else {
                dialogContent
            }
        }
        .frame(minWidth: 620, idealWidth: 660, maxWidth: 680, minHeight: 480, idealHeight: 560, maxHeight: 620)
        .background(Color(NSColor.windowBackgroundColor))
        .sheet(isPresented: $model.isShowingCompatibilitySheet) {
            WindowsCompatibilityFixSheetView(
                model: model,
                onCancel: {
                    model.isShowingCompatibilitySheet = false
                },
                onConfirm: {
                    model.isShowingCompatibilitySheet = false
                    let remappings = model.buildPathRemappings()
                    startCreation(pathRemappings: remappings)
                }
            )
        }
    }

    private var dialogContent: some View {
        VStack(spacing: 0) {
            // Native Sheet Header
            HStack(spacing: 8) {
                Text("创建压缩包")
                    .font(.system(size: 14.5, weight: .bold))
                    .foregroundStyle(.primary)

                Spacer()
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 13)
            .background(Color(NSColor.windowBackgroundColor))

            Divider()

            // Scrollable Content Body
            ScrollView(.vertical, showsIndicators: true) {
                VStack(spacing: 14) {
                    if model.isMediaDominated {
                        HStack(spacing: 8) {
                            Image(systemName: "bolt.fill")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(.orange)

                            Text("检测到含 \(model.detectedMediaCount) 个多媒体文件（本身已高度压缩），已推荐「极速仅存储」以实现秒级快速打包。")
                                .font(.system(size: 11.5))
                                .foregroundStyle(.primary)

                            Spacer()
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(Color.orange.opacity(0.11))
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .stroke(Color.orange.opacity(0.30), lineWidth: 0.5)
                        )
                    }

                    // Top Inputs Row: [名称] & [存储位置]
                    HStack(spacing: 14) {
                        VStack(alignment: .leading, spacing: 5) {
                            Text("名称")
                                .font(.system(size: 11.5, weight: .medium))
                                .foregroundStyle(.secondary)

                            TextField("", text: $model.archiveStem)
                                .textFieldStyle(.roundedBorder)
                                .font(.system(size: 12.5))
                        }
                        .frame(maxWidth: .infinity)

                        VStack(alignment: .leading, spacing: 5) {
                            Text("存储位置")
                                .font(.system(size: 11.5, weight: .medium))
                                .foregroundStyle(.secondary)

                            Button {
                                model.chooseDestinationFolder()
                            } label: {
                                HStack(spacing: 6) {
                                    Image(systemName: "folder")
                                        .font(.system(size: 12, weight: .medium))
                                        .foregroundStyle(Color.accentColor)

                                    Text(model.destinationDirectory.lastPathComponent)
                                        .font(.system(size: 12.5))
                                        .foregroundStyle(.primary)
                                        .lineLimit(1)

                                    Spacer()

                                    Image(systemName: "chevron.up.chevron.down")
                                        .font(.system(size: 9.5, weight: .medium))
                                        .foregroundStyle(.secondary)
                                }
                                .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(.bordered)
                        }
                        .frame(maxWidth: .infinity)
                    }

                    // Purpose Section: "这个压缩包将用于什么？"
                    VStack(alignment: .leading, spacing: 8) {
                        Text("这个压缩包将用于什么？")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(.secondary)

                        HStack(spacing: 8) {
                            ForEach([
                                ArchiveCreationPurpose.general,
                                ArchiveCreationPurpose.windows,
                                ArchiveCreationPurpose.mac,
                                ArchiveCreationPurpose.linux,
                                ArchiveCreationPurpose.smallest
                            ]) { purpose in
                                PurposeTile(
                                    purpose: purpose,
                                    isSelected: model.selectedPurpose == purpose
                                ) {
                                    model.applyPurposePreset(purpose)
                                }
                            }
                        }
                    }

                    // Middle 2-Column Card: [压缩设置] | [压缩包概览]
                    HStack(alignment: .top, spacing: 0) {
                        // Left Column: 压缩设置
                        VStack(alignment: .leading, spacing: 12) {
                            Text("压缩设置")
                                .font(.system(size: 12.5, weight: .semibold))
                                .foregroundStyle(.primary)

                            VStack(alignment: .leading, spacing: 5) {
                                Text("压缩格式")
                                    .font(.system(size: 11.5))
                                    .foregroundStyle(.secondary)

                                HStack(spacing: 3) {
                                    FormatPill(title: "ZIP", isSelected: model.selectedFormat == .zip) {
                                        model.selectedFormat = .zip
                                        model.syncFilenameExtension()
                                    }
                                    FormatPill(title: "7Z", isSelected: model.selectedFormat == .sevenZip) {
                                        model.selectedFormat = .sevenZip
                                        model.syncFilenameExtension()
                                    }
                                    FormatPill(title: "TAR", isSelected: model.selectedFormat == .tar) {
                                        model.selectedFormat = .tar
                                        model.syncFilenameExtension()
                                    }
                                }
                                .padding(2)
                                .background(Color(NSColor.separatorColor).opacity(0.18))
                                .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                            }

                            VStack(alignment: .leading, spacing: 5) {
                                HStack {
                                    Text("压缩强度")
                                        .font(.system(size: 11.5))
                                        .foregroundStyle(.secondary)
                                    Spacer()
                                    Text(model.strengthDisplayName)
                                        .font(.system(size: 11.5, weight: .semibold))
                                        .foregroundStyle(.primary)
                                }

                                Slider(
                                    value: Binding(
                                        get: { Double(model.sliderStep) },
                                        set: { model.updateStrengthFromStep(Int($0)) }
                                    ),
                                    in: 0...4,
                                    step: 1
                                )

                                HStack {
                                    Text("更快")
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                    Spacer()
                                    Text("兼顾速度和大小")
                                        .font(.system(size: 10))
                                        .foregroundStyle(.secondary)
                                    Spacer()
                                    Text("更小")
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                }
                            }
                        }
                        .padding(14)
                        .frame(maxWidth: .infinity, alignment: .leading)

                        Divider()

                        // Right Column: 压缩包概览
                        VStack(alignment: .leading, spacing: 10) {
                            Text("压缩包概览")
                                .font(.system(size: 12.5, weight: .semibold))
                                .foregroundStyle(.primary)

                            VStack(alignment: .leading, spacing: 5) {
                                OverviewRow(label: "格式", value: model.selectedFormat == .sevenZip ? "7Z" : model.selectedFormat.rawValue.uppercased())
                                OverviewRow(label: "压缩强度", value: model.strengthDisplayName)
                                OverviewRow(label: "用途", value: model.selectedPurpose.title)
                            }

                            Divider().opacity(0.5)

                            VStack(alignment: .leading, spacing: 5) {
                                ForEach(purposeOverviewChecklist(for: model.selectedPurpose), id: \.self) { item in
                                    HStack(alignment: .top, spacing: 6) {
                                        Image(systemName: "checkmark")
                                            .font(.system(size: 10, weight: .semibold))
                                            .foregroundStyle(Color.accentColor)
                                            .padding(.top, 2)

                                        Text(item)
                                            .font(.system(size: 11))
                                            .foregroundStyle(.secondary)
                                    }
                                }
                            }
                        }
                        .padding(14)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .background(Color(NSColor.controlBackgroundColor))
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .stroke(Color(NSColor.separatorColor).opacity(0.45), lineWidth: 0.5)
                    )

                    // Unified Collapsible Security & Split Volumes Card
                    VStack(spacing: 0) {
                        VStack(spacing: 8) {
                            HStack {
                                Label("使用密码保护", systemImage: "lock")
                                    .font(.system(size: 12.5, weight: .medium))
                                    .foregroundStyle(.primary)
                                Spacer()
                                Toggle("", isOn: $model.enableEncryption)
                                    .labelsHidden()
                                    .toggleStyle(.switch)
                                    .controlSize(.small)
                            }

                            if model.enableEncryption {
                                HStack(spacing: 8) {
                                    if model.isShowingPasswordPlain {
                                        TextField("输入解压密码", text: $model.password)
                                            .textFieldStyle(.roundedBorder)
                                    } else {
                                        SecureField("输入解压密码", text: $model.password)
                                            .textFieldStyle(.roundedBorder)
                                    }

                                    Button {
                                        model.isShowingPasswordPlain.toggle()
                                    } label: {
                                        Image(systemName: model.isShowingPasswordPlain ? "eye.slash" : "eye")
                                            .foregroundStyle(.secondary)
                                    }
                                    .buttonStyle(.bordered)
                                    .controlSize(.small)

                                    if model.selectedFormat == .sevenZip {
                                        Toggle("加密文件名", isOn: $model.encryptHeaders)
                                            .toggleStyle(.checkbox)
                                            .font(.caption)
                                    }
                                }
                                .padding(.top, 2)
                            }
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)

                        Divider().opacity(0.55)

                        VStack(spacing: 8) {
                            Button {
                                withAnimation(.easeInOut(duration: 0.15)) {
                                    model.isAdvancedExpanded.toggle()
                                }
                            } label: {
                                HStack {
                                    Label("高级选项", systemImage: "slider.horizontal.3")
                                        .font(.system(size: 12.5, weight: .medium))
                                        .foregroundStyle(.primary)
                                    Spacer()
                                    Image(systemName: model.isAdvancedExpanded ? "chevron.up" : "chevron.down")
                                        .font(.system(size: 10, weight: .semibold))
                                        .foregroundStyle(.secondary)
                                }
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)

                            if model.isAdvancedExpanded {
                                HStack(spacing: 10) {
                                    Text("分卷大小")
                                        .font(.system(size: 12))
                                        .foregroundStyle(.secondary)

                                    Picker("", selection: $model.selectedVolumeSize) {
                                        Text(ArchiveCreationVolumeSize.none.displayName).tag(ArchiveCreationVolumeSize.none)
                                        Text(ArchiveCreationVolumeSize.mb10.displayName).tag(ArchiveCreationVolumeSize.mb10)
                                        Text(ArchiveCreationVolumeSize.mb100.displayName).tag(ArchiveCreationVolumeSize.mb100)
                                        Text(ArchiveCreationVolumeSize.cd700.displayName).tag(ArchiveCreationVolumeSize.cd700)
                                        Text(ArchiveCreationVolumeSize.dvd4700.displayName).tag(ArchiveCreationVolumeSize.dvd4700)
                                    }
                                    .labelsHidden()
                                    .frame(maxWidth: 190)

                                    Spacer()
                                }
                                .padding(.top, 2)
                            }
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                    }
                    .background(Color(NSColor.controlBackgroundColor))
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .stroke(Color(NSColor.separatorColor).opacity(0.45), lineWidth: 0.5)
                    )
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 16)
            }

            Divider()

            // Native macOS Sheet Footer Buttons
            HStack(spacing: 10) {
                Spacer()

                Button("取消") {
                    session.creationSources = nil
                }
                .buttonStyle(.bordered)
                .keyboardShortcut(.cancelAction)

                Button("创建压缩包") {
                    if model.selectedPurpose == .windows {
                        model.runCompatibilityCheck()
                        if !model.compatibilityIssues.isEmpty {
                            model.isShowingCompatibilitySheet = true
                            return
                        }
                    }
                    startCreation()
                }
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(.defaultAction)
                .disabled(model.archiveStem.trimmingCharacters(in: .whitespaces).isEmpty)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
            .background(Color(NSColor.windowBackgroundColor))
        }
    }

    private func purposeOverviewChecklist(for purpose: ArchiveCreationPurpose) -> [String] {
        switch purpose {
        case .windows:
            return [
                "规范文件编码 (强制 UTF-8 编码防乱码)",
                "检查 Windows 文件名兼容性",
                "给出文件名修改建议 (仅修改包内名称，不改动源文件)",
                "清理 macOS 辅助文件 (.DS_Store / ._* / .AppleDouble)"
            ]
        case .mac:
            return [
                "保留 macOS 辅助文件与元数据",
                "保留 Resource Fork 与扩展属性",
                "完美适配 Apple 归档实用工具"
            ]
        case .linux:
            return [
                "清理 macOS 辅助文件",
                "保留 POSIX 权限与属主",
                "适合 Unix 目录归档与服务器部署"
            ]
        case .smallest:
            return [
                "启用 7-Zip LZMA2 最大压缩算法",
                "清理冗余辅助文件与元数据",
                "优先减小压缩包体积"
            ]
        case .general, .custom:
            return [
                "全球通用标准 ZIP 规范",
                "默认清理 macOS 噪音辅助文件",
                "兼顾兼容性与解压速度"
            ]
        }
    }

    private func startCreation(pathRemappings: [String: String] = [:]) {
        let (rawStem, _) = ArchiveOutputFamily.splitArchiveStemAndCompoundExtension(model.archiveStem)
        let finalExt = model.selectedFormat == .sevenZip ? "7z" : model.selectedFormat.rawValue
        try? FileManager.default.createDirectory(at: model.destinationDirectory, withIntermediateDirectories: true)
        let finalURL = model.destinationDirectory.appendingPathComponent("\(rawStem).\(finalExt)")

        let profile = CompressionProfile(
            format: model.selectedFormat,
            level: model.compressionStrength.rawValue,
            volumeSize: model.selectedVolumeSize.byteCount,
            encryptHeaders: model.enableEncryption && model.encryptHeaders && model.selectedFormat == .sevenZip,
            password: model.enableEncryption && !model.password.isEmpty ? model.password : nil,
            preserveMacMetadata: model.selectedPurpose.preservesMacMetadata,
            pathRemappings: pathRemappings
        )

        let sources = model.sources
        let purposeTitle = model.selectedPurpose.title

        model.isCreating = true
        model.creationProgress = 0.0
        model.currentProcessingFile = "正在准备压缩..."
        model.creationStartTime = Date()
        model.creationError = nil

        model.creationTask = Task {
            session.isBusy = true
            session.statusMessage = "正在按照「\(purposeTitle)」规范创建归档..."
            do {
                let registry = try ManagedTemporaryArtifactRegistry()
                let lease = try await registry.reserveArchivePublication(finalURL: finalURL)
                do {
                    try await session.broker.create(
                        sources: sources,
                        at: lease.stagedPrimaryURL,
                        profile: profile
                    ) { prog in
                        Task { @MainActor in
                            let pct = (prog.total != nil && prog.total! > 0) ? Double(prog.completed) / Double(prog.total!) : 0.0
                            model.creationProgress = max(0.0, min(1.0, pct))
                            if !prog.message.isEmpty {
                                model.currentProcessingFile = prog.message
                            }
                            if let startTime = model.creationStartTime {
                                let elapsed = Date().timeIntervalSince(startTime)
                                if elapsed > 0.3 && pct > 0 {
                                    let currentBytes = Int64(Double(model.totalBytes) * pct)
                                    model.processedBytes = currentBytes
                                    let speed = Double(currentBytes) / elapsed
                                    model.transferSpeedMBs = max(0.1, speed / (1024 * 1024))
                                    let remainingBytes = Double(max(0, model.totalBytes - currentBytes))
                                    if speed > 0 {
                                        model.estimatedRemainingSeconds = remainingBytes / speed
                                    }
                                }
                            }
                        }
                    }
                    let res = try await lease.commit()
                    await MainActor.run {
                        model.creationProgress = 1.0
                        model.currentProcessingFile = "压缩完成！"
                    }
                    try? await Task.sleep(nanoseconds: 350_000_000)
                    await MainActor.run {
                        session.creationSources = nil
                        session.statusMessage = "归档创建成功: \(res.primaryURL.lastPathComponent)"
                    }
                    await session.openArchive(at: res.primaryURL)
                } catch {
                    await lease.rollbackAndWait()
                    throw error
                }
            } catch is CancellationError {
                await MainActor.run {
                    model.isCreating = false
                    session.creationSources = nil
                    session.statusMessage = "已取消压缩"
                }
            } catch {
                await MainActor.run {
                    model.creationError = error.localizedDescription
                    session.statusMessage = "创建归档失败: \(error.localizedDescription)"
                }
            }
            session.isBusy = false
            session.progressFraction = nil
        }
    }
}

// MARK: - Archive Creation Progress View

public struct ArchiveCreationProgressView: View {
    @ObservedObject var model: ArchiveCreationViewModel
    @ObservedObject var session: ArchiveBrowsingSession

    public var body: some View {
        VStack(spacing: 0) {
            // Native Header
            HStack(spacing: 10) {
                Image(systemName: model.creationProgress >= 1.0 ? "checkmark.circle.fill" : "archivebox.fill")
                    .font(.system(size: 18, weight: .medium))
                    .foregroundStyle(model.creationProgress >= 1.0 ? Color.green : Color.accentColor)

                VStack(alignment: .leading, spacing: 1.5) {
                    Text(model.creationProgress >= 1.0 ? "压缩完成" : "正在创建压缩包")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(.primary)

                    Text(model.archiveStem)
                        .font(.system(size: 11.5))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                Spacer()
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 14)

            Divider()

            Spacer()

            VStack(spacing: 18) {
                ZStack {
                    Circle()
                        .stroke(Color(NSColor.separatorColor).opacity(0.25), lineWidth: 7)
                        .frame(width: 96, height: 96)

                    Circle()
                        .trim(from: 0.0, to: CGFloat(max(0.01, min(1.0, model.creationProgress))))
                        .stroke(Color.accentColor, style: StrokeStyle(lineWidth: 7, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                        .frame(width: 96, height: 96)
                        .animation(.linear(duration: 0.2), value: model.creationProgress)

                    VStack(spacing: 2) {
                        Text("\(Int(model.creationProgress * 100))%")
                            .font(.system(size: 22, weight: .bold, design: .rounded))
                            .foregroundStyle(.primary)

                        if model.transferSpeedMBs > 0 {
                            Text(String(format: "%.1f MB/s", model.transferSpeedMBs))
                                .font(.system(size: 10, weight: .medium, design: .monospaced))
                                .foregroundStyle(.secondary)
                        }
                    }
                }

                ProgressView(value: model.creationProgress, total: 1.0)
                    .progressViewStyle(.linear)
                    .frame(maxWidth: 420)

                HStack(spacing: 6) {
                    Image(systemName: "doc")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)

                    Text(model.currentProcessingFile.isEmpty ? "正在准备数据..." : model.currentProcessingFile)
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
                .frame(maxWidth: 440)

                HStack(spacing: 28) {
                    VStack(spacing: 3) {
                        Text("已处理大小")
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                        Text(formatProcessedSize())
                            .font(.system(size: 12, weight: .semibold, design: .monospaced))
                            .foregroundStyle(.primary)
                    }

                    Divider().frame(height: 24)

                    VStack(spacing: 3) {
                        Text("传输速度")
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                        Text(model.transferSpeedMBs > 0 ? String(format: "%.1f MB/s", model.transferSpeedMBs) : "--")
                            .font(.system(size: 12, weight: .semibold, design: .monospaced))
                            .foregroundStyle(.primary)
                    }

                    Divider().frame(height: 24)

                    VStack(spacing: 3) {
                        Text("预估剩余时间")
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                        Text(formatRemainingTime())
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(.primary)
                    }
                }
                .padding(.horizontal, 22)
                .padding(.vertical, 11)
                .background(Color(NSColor.controlBackgroundColor))
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .stroke(Color(NSColor.separatorColor).opacity(0.4), lineWidth: 0.5)
                )

                if let errorMsg = model.creationError {
                    HStack(spacing: 8) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .foregroundStyle(.red)
                        Text("创建失败: \(errorMsg)")
                            .font(.system(size: 12))
                            .foregroundStyle(.red)
                    }
                    .padding(10)
                    .background(Color.red.opacity(0.1))
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                }
            }

            Spacer()

            Divider()

            HStack {
                Spacer()

                if model.creationError != nil {
                    Button("关闭") {
                        model.isCreating = false
                        session.creationSources = nil
                    }
                    .buttonStyle(.borderedProminent)
                } else if model.creationProgress < 1.0 {
                    Button("取消创建", role: .destructive) {
                        model.cancelCreation()
                    }
                    .buttonStyle(.bordered)
                } else {
                    Text("即将完成...")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
            .background(Color(NSColor.windowBackgroundColor))
        }
    }

    private func formatProcessedSize() -> String {
        let processed = ByteCountFormatter.string(fromByteCount: model.processedBytes, countStyle: .file)
        if model.totalBytes > 0 {
            let total = ByteCountFormatter.string(fromByteCount: model.totalBytes, countStyle: .file)
            return "\(processed) / \(total)"
        }
        return processed
    }

    private func formatRemainingTime() -> String {
        guard let remaining = model.estimatedRemainingSeconds, remaining.isFinite, remaining > 0 else {
            return "计算中..."
        }
        if remaining < 60 {
            return "约 \(max(1, Int(remaining))) 秒"
        } else {
            let mins = Int(remaining) / 60
            let secs = Int(remaining) % 60
            return "约 \(mins) 分 \(secs) 秒"
        }
    }
}

// MARK: - Purpose Tile

private struct PurposeTile: View {
    let purpose: ArchiveCreationPurpose
    let isSelected: Bool
    let onSelect: () -> Void
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        Button {
            onSelect()
        } label: {
            VStack(spacing: 6) {
                Image(systemName: tileIconName(for: purpose))
                    .font(.system(size: 18, weight: .medium))
                    .foregroundStyle(isSelected ? Color.accentColor : .secondary)
                    .frame(height: 22)

                VStack(spacing: 1.5) {
                    Text(purpose.title)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.primary)
                        .lineLimit(1)

                    Text(purpose.subtitle)
                        .font(.system(size: 10))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            .padding(.horizontal, 6)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity, minHeight: 74)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(isSelected
                          ? Color.accentColor.opacity(colorScheme == .dark ? 0.18 : 0.12)
                          : Color(NSColor.controlBackgroundColor))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .stroke(isSelected ? Color.accentColor : Color(NSColor.separatorColor).opacity(0.45), lineWidth: isSelected ? 1.5 : 0.5)
            )
        }
        .buttonStyle(.plain)
    }

    private func tileIconName(for purpose: ArchiveCreationPurpose) -> String {
        switch purpose {
        case .general:  return "person.2"
        case .windows:  return "square.grid.2x2.fill"
        case .mac:      return "display"
        case .linux:    return "terminal"
        case .smallest: return "leaf"
        case .custom:   return "slider.horizontal.3"
        }
    }
}

// MARK: - Format Pill

private struct FormatPill: View {
    let title: String
    let isSelected: Bool
    let onSelect: () -> Void
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        Button {
            onSelect()
        } label: {
            Text(title)
                .font(.system(size: 11.5, weight: isSelected ? .semibold : .medium))
                .foregroundStyle(isSelected ? .primary : .secondary)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 4.5)
                .background(
                    RoundedRectangle(cornerRadius: 5.5, style: .continuous)
                        .fill(isSelected
                              ? (colorScheme == .dark ? Color(white: 0.30) : Color.white)
                              : Color.clear)
                        .shadow(color: isSelected ? .black.opacity(colorScheme == .dark ? 0.25 : 0.08) : .clear, radius: 1.5, y: 0.5)
                )
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Overview Row

private struct OverviewRow: View {
    let label: String
    let value: String

    var body: some View {
        HStack {
            Text(label)
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
            Spacer()
            Text(value)
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(.primary)
        }
    }
}
