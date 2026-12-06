import Foundation
import ArchiveCore

/// Unified archive router centered on `7zz` CLI with minimal macOS system helpers
/// (`BSDTarEngine` for `.tar.*`/`.lzip`/`.pkg`, `DiskImageEngine` for `.dmg`, and `CompressedStreamEngine` for raw single-file streams).
public actor ArchiveEngineBroker {
    public let engines: [any ArchiveEngine]
    private var confirmedProbeDescriptors: [URL: (fingerprint: ArchiveSourceFingerprint, descriptor: ArchiveFormatDescriptor)] = [:]

    public init(engines: [any ArchiveEngine]? = nil) {
        self.engines = engines ?? [
            SevenZipEngine(),
            BSDTarEngine(),
            CompressedStreamEngine(),
            DiskImageEngine()
        ]
    }

    private var sevenZipEngine: SevenZipEngine? {
        engines.first(where: { $0.id == "sevenZip" }) as? SevenZipEngine
    }

    public func descriptor(for url: URL) async throws -> ArchiveFormatDescriptor {
        let primary = ArchiveVolumeFamily.primaryURL(for: url)
        if let fp = try? ArchiveSourceFingerprint.capture(at: primary),
           let cached = confirmedProbeDescriptors[primary],
           cached.fingerprint == fp {
            return cached.descriptor
        }

        for eng in engines {
            if let probed = try await eng.probe(primary), probed.format != .unknown {
                if let fp = try? ArchiveSourceFingerprint.capture(at: primary) {
                    confirmedProbeDescriptors[primary] = (fp, probed)
                }
                return probed
            }
        }

        let fallback = ArchiveFormatDescriptor.detect(at: primary)
        if fallback.format == .unknown {
            throw ArchiveEngineError.unsupportedFormat(primary.path)
        }
        return fallback
    }

    public func engine(
        for url: URL,
        requiring capabilities: ArchiveCapabilitySet = [.list]
    ) async throws -> any ArchiveEngine {
        let primary = ArchiveVolumeFamily.primaryURL(for: url)
        let desc = try await descriptor(for: primary)
        let isSplit = ArchiveVolumeFamily.isSplitArchive(at: url)
        let required = isSplit ? capabilities.union([.splitVolumes]) : capabilities

        // 1. macOS Disk Images (.dmg) always route to DiskImageEngine (7zz + hdiutil fallback)
        if desc.format == .dmg,
           let dmgEng = engines.first(where: { $0.id == "diskImage" }),
           dmgEng.capabilities(for: .dmg).isSuperset(of: required) {
            return dmgEng
        }

        // 2. Single-volume TAR / LZIP / PKG route to system bsdtar for single-pass POSIX support
        if (desc.format == .tar || desc.format == .lzip || desc.format == .pkg) && !isSplit,
           let tarEng = engines.first(where: { $0.id == "bsdtar" }),
           tarEng.capabilities(for: desc.format).isSuperset(of: required) {
            return tarEng
        }

        // 3. Raw single-file compressed streams (.gz, .bz2) prefer CompressedStreamEngine
        if (desc.format == .gzip || desc.format == .bzip2) && !isSplit,
           let streamEng = engines.first(where: { $0.id == "compressedStream" }),
           (try? await streamEng.probe(primary)) != nil,
           streamEng.capabilities(for: desc.format).isSuperset(of: required) {
            return streamEng
        }

        // 4. Primary universal core: 7zz CLI handles ZIP, 7Z, RAR, JAR, APK, ISO, CAB, split volumes, encryption, etc.
        if let sz = sevenZipEngine, sz.isAvailable,
           sz.supportedFormats.contains(desc.format),
           sz.capabilities(for: desc.format).isSuperset(of: required) {
            return sz
        }

        // 5. Fallback scan across remaining registered engines
        for eng in engines where eng.supportedFormats.contains(desc.format) {
            if eng.id == "sevenZip", let sz = eng as? SevenZipEngine, !sz.isAvailable {
                continue
            }
            if eng.capabilities(for: desc.format).isSuperset(of: required) {
                return eng
            }
        }

        throw ArchiveEngineError.unsupportedCapability(desc.format, required)
    }

    public func initialRootEntries(
        _ url: URL,
        format: ArchiveFormat? = nil,
        limit: Int = 200
    ) async throws -> [ArchiveEntry] {
        let primary = ArchiveVolumeFamily.primaryURL(for: url)
        let eng = try await engine(for: primary, requiring: [.list])
        var all: [ArchiveEntry] = []
        for try await batch in eng.list(primary, password: nil) {
            all.append(contentsOf: batch)
            if all.count >= (limit * 4) { break }
        }
        let roots = ArchiveBrowserProjection.directChildren(of: all, in: "", includeAuxiliary: false)
        return Array(roots.prefix(limit))
    }

    public func list(
        _ url: URL,
        password: String? = nil,
        catalogID: UUID? = nil,
        commentHandler: (@Sendable (String) -> Void)? = nil
    ) async throws -> AsyncThrowingStream<[ArchiveEntry], Error> {
        let primary = ArchiveVolumeFamily.primaryURL(for: url)
        let desc = try await descriptor(for: primary)
        let primaryEng = try await engine(for: primary, requiring: [.list])
        let fallbackEng = (primaryEng.id != "sevenZip") ? sevenZipEngine : nil

        if let commentHandler,
           let sz = sevenZipEngine, sz.isAvailable,
           sz.supportedFormats.contains(desc.format) {
            if let comment = await sz.archiveComment(primary, password: password) {
                commentHandler(comment)
            }
        }

        return AsyncThrowingStream { continuation in
            Task {
                do {
                    for try await batch in primaryEng.list(primary, password: password) {
                        continuation.yield(batch)
                    }
                    continuation.finish()
                } catch {
                    if let sz = fallbackEng, sz.isAvailable, sz.capabilities(for: desc.format).contains(.list) {
                        do {
                            for try await batch in sz.list(primary, password: password) {
                                continuation.yield(batch)
                            }
                            continuation.finish()
                            return
                        } catch {
                            continuation.finish(throwing: error)
                            return
                        }
                    }
                    continuation.finish(throwing: error)
                }
            }
        }
    }

    public func extract(
        _ url: URL,
        entries: [ArchiveEntry],
        to destination: URL,
        password: String? = nil,
        catalogID: UUID? = nil,
        validatesDestination: Bool = true,
        selectionRoots: Bool = false,
        progress: (@Sendable (ArchiveTaskProgress) -> Void)? = nil
    ) async throws {
        let primary = ArchiveVolumeFamily.primaryURL(for: url)
        let primaryEng = try await engine(for: primary, requiring: [.extract])
        do {
            try await primaryEng.extract(primary, entries: entries, to: destination, password: password, progress: progress)
        } catch {
            let desc = try await descriptor(for: primary)
            if primaryEng.id != "sevenZip",
               let sz = sevenZipEngine,
               sz.isAvailable,
               sz.capabilities(for: desc.format).contains(.extract) {
                try await sz.extract(primary, entries: entries, to: destination, password: password, progress: progress)
                return
            }
            throw error
        }
    }

    public func quickExtractAll(
        _ url: URL,
        to destination: URL,
        password: String? = nil,
        progress: (@Sendable (ArchiveTaskProgress) -> Void)? = nil
    ) async throws {
        try await extract(url, entries: [], to: destination, password: password, progress: progress)
    }

    public func create(
        sources: [URL],
        at destination: URL,
        profile: CompressionProfile = CompressionProfile(format: .zip),
        sourceMode: ArchiveCreationSourceMode = .preparedDirect,
        executionPolicy: CompressionExecutionPolicy = .allAvailable,
        progress: (@Sendable (ArchiveTaskProgress) -> Void)? = nil
    ) async throws {
        var required: ArchiveCapabilitySet = [.create]
        if let pw = profile.password, !pw.isEmpty {
            required.insert(.encrypt)
        }
        if profile.volumeSize != nil {
            required.insert(.splitVolumes)
        }

        // Single-pass TAR / LZIP creation uses system bsdtar
        if (profile.format == .tar || profile.format == .lzip),
           let tarEng = engines.first(where: { $0.id == "bsdtar" }),
           tarEng.capabilities(for: profile.format).isSuperset(of: required) {
            try await tarEng.create(
                sources: sources,
                at: destination,
                profile: profile,
                sourceMode: sourceMode,
                progress: progress
            )
            return
        }

        // Primary creation path: SevenZipEngine (handles ZIP, 7Z, passwords, split volumes, and ditto Mac-metadata ZIP)
        if let sz = sevenZipEngine,
           sz.isAvailable,
           sz.supportedFormats.contains(profile.format),
           sz.capabilities(for: profile.format).isSuperset(of: required) {
            try await sz.create(
                sources: sources,
                at: destination,
                profile: profile,
                sourceMode: sourceMode,
                progress: progress
            )
            return
        }

        for eng in engines where eng.supportedFormats.contains(profile.format) {
            if eng.id == "sevenZip", let sz = eng as? SevenZipEngine, !sz.isAvailable {
                continue
            }
            if eng.capabilities(for: profile.format).isSuperset(of: required) {
                try await eng.create(
                    sources: sources,
                    at: destination,
                    profile: profile,
                    sourceMode: sourceMode,
                    progress: progress
                )
                return
            }
        }
        throw ArchiveEngineError.unsupportedCapability(profile.format, required)
    }

    public func apply(
        _ changes: ChangeSet,
        to archiveURL: URL,
        profile: CompressionProfile,
        executionPolicy: CompressionExecutionPolicy = .allAvailable,
        progress: (@Sendable (ArchiveTaskProgress) -> Void)? = nil
    ) async throws {
        let eng = try await engine(for: archiveURL, requiring: [.update])
        try await eng.apply(changes, to: archiveURL, profile: profile, progress: progress)
    }

    public func test(_ url: URL, password: String? = nil) async throws {
        let primary = ArchiveVolumeFamily.primaryURL(for: url)
        let eng = try await engine(for: primary, requiring: [.test])
        try await eng.test(primary, password: password)
    }
}
