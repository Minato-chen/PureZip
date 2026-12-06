import AppKit
import SwiftUI
import ArchiveCore
import ArchiveEngines
import PureZipFinderSupport

/// Observable model managing archive creation configuration state.
@MainActor
public final class ArchiveCreationViewModel: ObservableObject {
    public let sources: [URL]
    @Published public var selectedFormat: ArchiveFormat = .zip
    @Published public var compressionStrength: ArchiveCompressionStrength = .standard
    @Published public var sliderStep: Int = 2 // 0: 仅存储, 2: 标准, 4: 极限
    @Published public var preserveMacMetadata: Bool = false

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
        let prefs = PureZipPreferences.shared
        switch prefs.defaultCompressionFormat {
        case "sevenZip", "7z": self.selectedFormat = .sevenZip
        case "tar": self.selectedFormat = .tar
        default: self.selectedFormat = .zip
        }
        self.preserveMacMetadata = prefs.preserveMacMetadataOnCompress
        if prefs.defaultCreateSplitVolumes {
            self.selectedVolumeSize = .mb100
        }
        detectMediaContent()
        if !isMediaDominated {
            let level = prefs.compressionLevel
            let normalized = level <= 0 ? 0 : (level >= 3 ? 4 : 2)
            updateStrengthFromStep(normalized)
        }
        syncFilenameExtension()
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

    public var effectiveFileExtension: String {
        switch selectedFormat {
        case .sevenZip:
            return "7z"
        case .tar:
            return sliderStep == 0 ? "tar" : "tar.gz"
        default:
            return selectedFormat.rawValue
        }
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
        if selectedFormat == .tar {
            syncFilenameExtension()
        }
    }

    public func syncFilenameExtension() {
        let (rawStem, _) = ArchiveOutputFamily.splitArchiveStemAndCompoundExtension(archiveStem)
        archiveStem = "\(rawStem).\(effectiveFileExtension)"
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
        case 0: return "仅存储"
        case 1, 2: return "标准"
        case 3, 4: return "极限"
        default: return "标准"
        }
    }

    public var formatSummaryHint: String {
        switch selectedFormat {
        case .zip:
            return preserveMacMetadata
                ? "保留资源分叉与扩展属性（Apple 原生格式）"
                : "UTF-8 防乱码 · 自动清理系统隐藏文件"
        case .sevenZip:
            return "LZMA2 高压缩比 · 支持加密文件名"
        case .tar:
            return "保留 POSIX 权限 · 适合 Linux 与服务器"
        default:
            return "标准跨平台压缩包"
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
        .frame(width: 520)
        .fixedSize(horizontal: false, vertical: true)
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

                Text("共 \(model.sources.count) 项")
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 13)
            .background(Color(NSColor.windowBackgroundColor))

            Divider()

            // Content Body (auto-sized so expanding options never scrolls top fields away)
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

                    // Compact Compression Card: Format + Strength + Encoding Hint
                    VStack(alignment: .leading, spacing: 12) {
                        HStack(spacing: 14) {
                            VStack(alignment: .leading, spacing: 5) {
                                Text("格式")
                                    .font(.system(size: 11.5, weight: .medium))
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
                                    FormatPill(title: "TAR.GZ", isSelected: model.selectedFormat == .tar) {
                                        model.selectedFormat = .tar
                                        model.enableEncryption = false
                                        model.password = ""
                                        model.selectedVolumeSize = .none
                                        model.syncFilenameExtension()
                                    }
                                }
                                .padding(2)
                                .background(Color(NSColor.separatorColor).opacity(0.18))
                                .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                            }
                            .frame(maxWidth: .infinity)

                            VStack(alignment: .leading, spacing: 5) {
                                Text("压缩强度")
                                    .font(.system(size: 11.5, weight: .medium))
                                    .foregroundStyle(.secondary)

                                HStack(spacing: 3) {
                                    FormatPill(title: "仅存储", isSelected: model.sliderStep == 0) {
                                        model.updateStrengthFromStep(0)
                                    }
                                    FormatPill(title: "标准", isSelected: model.sliderStep == 1 || model.sliderStep == 2) {
                                        model.updateStrengthFromStep(2)
                                    }
                                    FormatPill(title: "极限", isSelected: model.sliderStep >= 3) {
                                        model.updateStrengthFromStep(4)
                                    }
                                }
                                .padding(2)
                                .background(Color(NSColor.separatorColor).opacity(0.18))
                                .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                            }
                            .frame(maxWidth: .infinity)
                        }

                        HStack(spacing: 6) {
                            Image(systemName: "checkmark.seal.fill")
                                .font(.system(size: 11))
                                .foregroundStyle(Color.accentColor)
                            Text(model.formatSummaryHint)
                                .font(.system(size: 11))
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                    }
                    .padding(14)
                    .background(Color(NSColor.controlBackgroundColor))
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .stroke(Color(NSColor.separatorColor).opacity(0.45), lineWidth: 0.5)
                    )

                    // Unified Collapsible Security & Split Volumes Card (only for formats supporting encryption/splits)
                    if model.selectedFormat != .tar {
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
                                    VStack(alignment: .leading, spacing: 10) {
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

                                        if model.selectedFormat == .zip {
                                            Toggle("保留 macOS 元数据", isOn: $model.preserveMacMetadata)
                                                .toggleStyle(.checkbox)
                                                .font(.system(size: 11.5))
                                        }
                                    }
                                    .padding(.top, 4)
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
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 16)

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
                    if model.selectedFormat == .zip && !model.preserveMacMetadata {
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

    private func startCreation(pathRemappings: [String: String] = [:]) {
        let (rawStem, _) = ArchiveOutputFamily.splitArchiveStemAndCompoundExtension(model.archiveStem)
        let finalExt = model.effectiveFileExtension
        try? FileManager.default.createDirectory(at: model.destinationDirectory, withIntermediateDirectories: true)
        let finalURL = model.destinationDirectory.appendingPathComponent("\(rawStem).\(finalExt)")

        let supportsEncryptionAndSplit = model.selectedFormat != .tar
        let profile = CompressionProfile(
            format: model.selectedFormat,
            level: model.compressionStrength.rawValue,
            volumeSize: supportsEncryptionAndSplit ? model.selectedVolumeSize.byteCount : nil,
            encryptHeaders: supportsEncryptionAndSplit && model.enableEncryption && model.encryptHeaders && model.selectedFormat == .sevenZip,
            password: supportsEncryptionAndSplit && model.enableEncryption && !model.password.isEmpty ? model.password : nil,
            preserveMacMetadata: model.selectedFormat == .zip && model.preserveMacMetadata,
            pathRemappings: pathRemappings
        )

        let sources = model.sources
        let formatLabel = finalExt.uppercased()

        model.isCreating = true
        model.creationProgress = 0.0
        model.currentProcessingFile = "正在准备压缩..."
        model.creationStartTime = Date()
        model.creationError = nil

        model.creationTask = Task {
            session.isBusy = true
            session.statusMessage = "正在创建 \(formatLabel) 压缩包..."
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
