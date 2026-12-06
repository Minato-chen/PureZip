import Foundation
import zlib
import ArchiveCore

/// Wrapper for the `7zz` command-line tool and technical catalog reader.
/// Automatically locates `/Applications/PureZip.app/Contents/Resources/7zz`, `/opt/homebrew/bin/7zz`,
/// or `/usr/local/bin/7zz`.
public struct SevenZipEngine: ArchiveEngine {
    public let id: String = "sevenZip"
    public let supportedFormats: Set<ArchiveFormat> = [
        .sevenZip, .rar, .zip, .jar, .apk, .tar, .gzip, .bzip2, .xz, .lzma,
        .iso, .cab, .arj, .cpio, .rpm, .lha, .msi, .exe, .cbr
    ]
    public let executableURL: URL?

    public init(executableURL: URL? = nil) {
        if let provided = executableURL {
            self.executableURL = provided
        } else {
            let candidates: [String?] = [
                Bundle.main.url(forResource: "7zz", withExtension: nil)?.path,
                Bundle.main.bundleURL.appendingPathComponent("Contents/Resources/7zz").path,
                "/Applications/PureZip.app/Contents/Resources/7zz",
                URL(fileURLWithPath: FileManager.default.currentDirectoryPath).appendingPathComponent("Resources/7zz").path,
                "/opt/homebrew/bin/7zz",
                "/usr/local/bin/7zz",
                "/usr/bin/7zz"
            ]
            self.executableURL = candidates
                .compactMap { $0 }
                .map { URL(fileURLWithPath: $0) }
                .first { FileManager.default.isExecutableFile(atPath: $0.path) }
        }
    }

    public var isAvailable: Bool {
        guard let url = executableURL else { return false }
        return FileManager.default.isExecutableFile(atPath: url.path)
    }

    public func capabilities(for format: ArchiveFormat) -> ArchiveCapabilitySet {
        switch format {
        case .sevenZip, .zip, .jar, .apk:
            return [.list, .extract, .create, .update, .encrypt, .test, .splitVolumes]
        case .rar:
            return [.list, .extract, .test, .splitVolumes]
        case .tar, .gzip, .bzip2, .xz:
            return [.list, .extract, .create, .test]
        default:
            return supportedFormats.contains(format) ? [.list, .extract, .test] : []
        }
    }

    public func probe(_ url: URL) async throws -> ArchiveFormatDescriptor? {
        let desc = ArchiveFormatDescriptor.detect(at: url)
        return supportedFormats.contains(desc.format) ? desc : nil
    }

    // MARK: - CatalogReader (`7zz l -slt` Parser)

    /// Technical catalog parser for `7zz` output in `PureZipArchiveService`.
    /// Parses `7zz l -slt` output, including multiline archive comments (`Comment = \n{\n...\n}`),
    /// `----------` separator blocks, and per-entry key-value properties.
    public struct CatalogReader: Sendable {
        public struct ParsedCatalog: Sendable {
            public let entries: [ArchiveEntry]
            public let archiveComment: String?
        }

        public static func parse(sltOutput: String, archiveRootName: String? = nil) -> ParsedCatalog {
            let lines = sltOutput.components(separatedBy: .newlines)
            let hasTenHyphenSeparator = lines.contains { $0.hasPrefix("----------") }
            var inEntriesSection = false
            var inMultilineComment = false
            var commentLines: [String] = []
            var archiveComment: String?

            var currentFields: [String: String] = [:]
            var entries: [ArchiveEntry] = []

            func flushRecord() {
                guard !currentFields.isEmpty else { return }
                defer { currentFields.removeAll(keepingCapacity: true) }
                guard let rawPath = currentFields["Path"], !rawPath.isEmpty else { return }
                if let rootName = archiveRootName, rawPath == rootName {
                    return
                }

                let isFolder = currentFields["Folder"] == "+"
                let attrs = currentFields["Attributes"] ?? ""
                let mode = currentFields["Mode"] ?? ""
                let symTarget = currentFields["Symbolic Link"]
                let isDir = isFolder || attrs.hasPrefix("D") || attrs.contains("d") || mode.hasPrefix("d")
                let isSymlink = (symTarget != nil && !symTarget!.isEmpty) || attrs.hasPrefix("l") || mode.hasPrefix("l")

                let entryType: ArchiveEntryType
                if isSymlink {
                    entryType = .symbolicLink
                } else if isDir {
                    entryType = .directory
                } else {
                    entryType = .file
                }

                let uncomp = Int64(currentFields["Size"] ?? "") ?? 0
                let comp = Int64(currentFields["Packed Size"] ?? "") ?? uncomp
                let encrypted = currentFields["Encrypted"] == "+"
                let crcHex = currentFields["CRC"]
                let crc = crcHex.flatMap { UInt32($0, radix: 16) }
                let modDate = parseTimestamp(currentFields["Modified"])

                let entry = ArchiveEntry(
                    id: ArchiveBrowserProjection.canonicalEntryPath(rawPath, isDirectory: entryType == .directory),
                    path: rawPath,
                    type: entryType,
                    uncompressedSize: uncomp,
                    compressedSize: comp,
                    modifiedAt: modDate,
                    checksum: crc,
                    encrypted: encrypted,
                    linkTarget: symTarget
                )
                if !entry.path.isEmpty {
                    entries.append(entry)
                }
            }

            for line in lines {
                if !inEntriesSection {
                    if line.hasPrefix("----------") {
                        inEntriesSection = true
                        inMultilineComment = false
                        if !commentLines.isEmpty {
                            archiveComment = commentLines.joined(separator: "\n")
                        }
                        continue
                    }
                    if inMultilineComment {
                        if line == "}" {
                            inMultilineComment = false
                            archiveComment = commentLines.joined(separator: "\n")
                        } else if line != "{" {
                            commentLines.append(line)
                        }
                        continue
                    }
                    if line.hasPrefix("Comment =") {
                        let remainder = String(line.dropFirst("Comment =".count)).trimmingCharacters(in: .whitespaces)
                        if remainder == "{" || remainder.isEmpty {
                            inMultilineComment = true
                        } else {
                            archiveComment = remainder
                        }
                        continue
                    }
                    // Fallback only when the entire output has no `----------` banner
                    if !hasTenHyphenSeparator && line.hasPrefix("Path = ") {
                        let candidatePath = String(line.dropFirst("Path = ".count)).trimmingCharacters(in: .whitespaces)
                        if archiveRootName == nil || candidatePath != archiveRootName {
                            inEntriesSection = true
                            inMultilineComment = false
                            if !commentLines.isEmpty {
                                archiveComment = commentLines.joined(separator: "\n")
                            }
                            currentFields["Path"] = candidatePath
                            continue
                        }
                    }
                    continue
                }

                // Inside `----------` entries section
                if line.trimmingCharacters(in: .whitespaces).isEmpty {
                    flushRecord()
                    continue
                }
                if let eqRange = line.range(of: " = ") {
                    let key = String(line[..<eqRange.lowerBound]).trimmingCharacters(in: .whitespaces)
                    let val = String(line[eqRange.upperBound...])
                    currentFields[key] = val
                }
            }
            flushRecord()

            return ParsedCatalog(entries: entries, archiveComment: archiveComment)
        }

        private static func parseTimestamp(_ str: String?) -> Date? {
            guard let s = str, s.count >= 19 else { return nil }
            let bytes = Array(s.utf8.prefix(19))
            guard bytes.count == 19 else { return nil }
            // Expected format: YYYY-MM-DD HH:MM:SS
            guard bytes[4] == 45, bytes[7] == 45, (bytes[10] == 32 || bytes[10] == 84), bytes[13] == 58, bytes[16] == 58 else {
                return nil
            }
            func parse2(_ o: Int) -> Int? {
                let d1 = Int(bytes[o]) - 48
                let d2 = Int(bytes[o + 1]) - 48
                guard d1 >= 0, d1 <= 9, d2 >= 0, d2 <= 9 else { return nil }
                return d1 * 10 + d2
            }
            func parse4(_ o: Int) -> Int? {
                guard let hi = parse2(o), let lo = parse2(o + 2) else { return nil }
                return hi * 100 + lo
            }
            guard let y = parse4(0),
                  let m = parse2(5),
                  let d = parse2(8),
                  let hr = parse2(11),
                  let min = parse2(14),
                  let sec = parse2(17) else {
                return nil
            }
            var comps = DateComponents()
            comps.year = y
            comps.month = m
            comps.day = d
            comps.hour = hr
            comps.minute = min
            comps.second = sec
            comps.timeZone = TimeZone(secondsFromGMT: 0)
            return Calendar(identifier: .gregorian).date(from: comps)
        }
    }

    // MARK: - ArchiveEngine Operations

    public func archiveComment(_ url: URL, password: String? = nil) async -> String? {
        guard let bin = executableURL else { return nil }
        let primary = ArchiveVolumeFamily.primaryURL(for: url)
        var args = ["l", "-slt"]
        if let pw = password, !pw.isEmpty {
            args.append("-p\(pw)")
        } else {
            args.append("-p")
        }
        args.append(primary.path)
        guard let output = try? Self.runProcess(executable: bin, arguments: args) else { return nil }
        return CatalogReader.parse(sltOutput: output, archiveRootName: primary.lastPathComponent).archiveComment
    }

    public func list(_ url: URL, password: String? = nil) -> AsyncThrowingStream<[ArchiveEntry], Error> {
        AsyncThrowingStream { continuation in
            let task = Task.detached(priority: .userInitiated) {
                do {
                    guard let bin = executableURL else {
                        throw ArchiveEngineError.engineFailure(backend: id, detail: "7zz binary not found")
                    }
                    let primary = ArchiveVolumeFamily.primaryURL(for: url)
                    var args = ["l", "-slt"]
                    if let pw = password, !pw.isEmpty {
                        args.append("-p\(pw)")
                    } else {
                        args.append("-p")
                    }
                    args.append(primary.path)

                    let output = try Self.runProcess(executable: bin, arguments: args)
                    var parsed = CatalogReader.parse(sltOutput: output, archiveRootName: primary.lastPathComponent)

                    // Legacy Windows GBK / Shift-JIS ZIP decoding: macOS 7zz ignores `-mcp=936` and emits raw invalid-UTF8 bytes.
                    // Match Central Directory entries by index and decode non-UTF-8 raw bytes with LegacyCJKFilenameDecoder.
                    if primary.pathExtension.lowercased() == "zip",
                       let legacyCatalog = Self.readLegacyZIPCentralDirectory(for: primary),
                       legacyCatalog.hasLegacyNonUTF8Entries,
                       legacyCatalog.entries.count == parsed.entries.count {
                        let remapped: [ArchiveEntry] = zip(parsed.entries, legacyCatalog.entries).map { entry, cdEntry in
                            let decodedPath = cdEntry.decodedPath
                            guard !decodedPath.isEmpty else { return entry }
                            return ArchiveEntry(
                                id: ArchiveBrowserProjection.canonicalEntryPath(decodedPath, isDirectory: entry.type == .directory),
                                path: decodedPath,
                                type: entry.type,
                                uncompressedSize: entry.uncompressedSize,
                                compressedSize: entry.compressedSize,
                                modifiedAt: entry.modifiedAt,
                                permissions: entry.permissions,
                                checksum: entry.checksum,
                                encrypted: entry.encrypted,
                                linkTarget: entry.linkTarget,
                                duplicateRecordCount: entry.duplicateRecordCount
                            )
                        }
                        parsed = CatalogReader.ParsedCatalog(entries: remapped, archiveComment: parsed.archiveComment)
                    }

                    continuation.yield(parsed.entries)
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { @Sendable _ in
                task.cancel()
            }
        }
    }

    private struct LegacyZIPCDEntry: Sendable {
        let decodedPath: String
        let compressionMethod: UInt16
        let compressedSize: UInt32
        let uncompressedSize: UInt32
        let localHeaderOffset: UInt32
        let isEncrypted: Bool
        let isDirectory: Bool
    }

    private struct LegacyZIPCatalog: Sendable {
        let entries: [LegacyZIPCDEntry]
        let hasLegacyNonUTF8Entries: Bool
    }

    private static func readLegacyZIPCentralDirectory(for url: URL) -> LegacyZIPCatalog? {
        guard let fh = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? fh.close() }
        guard let fileSize = try? fh.seekToEnd(), fileSize >= 22 else { return nil }

        let tailLen = min(UInt64(65_557), fileSize)
        try? fh.seek(toOffset: fileSize - tailLen)
        guard let tail = try? fh.read(upToCount: Int(tailLen)), tail.count >= 22 else { return nil }

        var eocdPos: Int? = nil
        for i in stride(from: tail.count - 22, through: 0, by: -1) {
            if tail[i] == 0x50 && tail[i + 1] == 0x4B && tail[i + 2] == 0x05 && tail[i + 3] == 0x06 {
                eocdPos = i
                break
            }
        }
        guard let eocd = eocdPos else { return nil }

        func readU16(_ d: Data, _ o: Int) -> UInt16 {
            UInt16(d[o]) | (UInt16(d[o + 1]) << 8)
        }
        func readU32(_ d: Data, _ o: Int) -> UInt32 {
            UInt32(d[o]) | (UInt32(d[o + 1]) << 8) | (UInt32(d[o + 2]) << 16) | (UInt32(d[o + 3]) << 24)
        }

        let cdSize = UInt64(readU32(tail, eocd + 12))
        let cdOffset = UInt64(readU32(tail, eocd + 16))
        guard cdSize > 0, cdSize <= 64 * 1024 * 1024, cdOffset != 0xFFFF_FFFF, cdOffset + cdSize <= fileSize else {
            return nil
        }

        try? fh.seek(toOffset: cdOffset)
        guard let cd = try? fh.read(upToCount: Int(cdSize)), cd.count == Int(cdSize) else { return nil }

        var entries: [LegacyZIPCDEntry] = []
        var hasLegacy = false
        var cursor = 0
        while cursor + 46 <= cd.count {
            guard cd[cursor] == 0x50 && cd[cursor + 1] == 0x4B && cd[cursor + 2] == 0x01 && cd[cursor + 3] == 0x02 else {
                break
            }
            let gpFlags = readU16(cd, cursor + 8)
            let method = readU16(cd, cursor + 10)
            let compSize = readU32(cd, cursor + 20)
            let uncompSize = readU32(cd, cursor + 24)
            let nameLen = Int(readU16(cd, cursor + 28))
            let extraLen = Int(readU16(cd, cursor + 30))
            let commentLen = Int(readU16(cd, cursor + 32))
            let localOffset = readU32(cd, cursor + 42)
            let nameStart = cursor + 46
            let nameEnd = nameStart + nameLen
            guard nameEnd <= cd.count else { break }

            let utf8FlagSet = (gpFlags & 0x0800) != 0
            let isEncrypted = (gpFlags & 0x0001) != 0
            let rawName = cd.subdata(in: nameStart..<nameEnd)
            if !utf8FlagSet && rawName.contains(where: { $0 >= 0x80 }) {
                hasLegacy = true
            }
            let rawDecoded = LegacyCJKFilenameDecoder.decodePath(rawName, utf8FlagSet: utf8FlagSet).path
            let isDir = rawDecoded.hasSuffix("/") || rawDecoded.hasSuffix("\\")
            let cleanPath = rawDecoded
                .replacingOccurrences(of: "\\", with: "/")
                .trimmingCharacters(in: CharacterSet(charactersIn: "/"))

            entries.append(LegacyZIPCDEntry(
                decodedPath: cleanPath,
                compressionMethod: method,
                compressedSize: compSize,
                uncompressedSize: uncompSize,
                localHeaderOffset: localOffset,
                isEncrypted: isEncrypted,
                isDirectory: isDir
            ))
            cursor = nameEnd + extraLen + commentLen
        }

        return LegacyZIPCatalog(entries: entries, hasLegacyNonUTF8Entries: hasLegacy)
    }

    private static func inflateRawDeflate(_ compressed: Data, expectedSize: Int) throws -> Data {
        var stream = z_stream()
        let initStatus = inflateInit2_(&stream, -MAX_WBITS, ZLIB_VERSION, Int32(MemoryLayout<z_stream>.size))
        guard initStatus == Z_OK else {
            throw ArchiveEngineError.engineFailure(backend: "zlib", detail: "inflateInit2 failed (\(initStatus))")
        }
        defer { inflateEnd(&stream) }

        var output = Data(capacity: max(expectedSize, 1024))
        let chunkSize = 65_536
        var buffer = [UInt8](repeating: 0, count: chunkSize)

        let status: Int32 = compressed.withUnsafeBytes { rawPtr in
            guard let base = rawPtr.bindMemory(to: Bytef.self).baseAddress else { return Z_DATA_ERROR }
            stream.next_in = UnsafeMutablePointer(mutating: base)
            stream.avail_in = uInt(compressed.count)

            while true {
                let produced = buffer.withUnsafeMutableBufferPointer { outBuf -> Int32 in
                    stream.next_out = outBuf.baseAddress
                    stream.avail_out = uInt(chunkSize)
                    return zlib.inflate(&stream, Z_NO_FLUSH)
                }
                let have = chunkSize - Int(stream.avail_out)
                if have > 0 {
                    output.append(buffer, count: have)
                }
                if produced == Z_STREAM_END {
                    return Z_OK
                }
                if produced != Z_OK {
                    return produced
                }
            }
        }

        guard status == Z_OK else {
            throw ArchiveEngineError.engineFailure(backend: "zlib", detail: "inflate failed (\(status))")
        }
        return output
    }

    /// Extracts unencrypted Store/Deflate legacy CJK ZIPs directly with decoded UTF-8 filenames,
    /// avoiding macOS APFS `errno=92 Illegal byte sequence` failures from `7zz`.
    private static func extractLegacyCJKZip(
        _ zipURL: URL,
        catalog: LegacyZIPCatalog,
        requestedEntries: [ArchiveEntry],
        to destination: URL,
        progress: (@Sendable (ArchiveTaskProgress) -> Void)?
    ) throws -> Bool {
        // Only handle unencrypted Store (0) / Deflate (8) non-ZIP64 archives; let 7zz handle others
        guard catalog.entries.allSatisfy({ !$0.isEncrypted && ($0.compressionMethod == 0 || $0.compressionMethod == 8) && $0.compressedSize != 0xFFFF_FFFF }) else {
            return false
        }

        let targetSet: Set<String>? = requestedEntries.isEmpty ? nil : Set(
            requestedEntries.map { $0.path.replacingOccurrences(of: "\\", with: "/").trimmingCharacters(in: CharacterSet(charactersIn: "/")) }
        )

        let selected = catalog.entries.filter { cd in
            guard let targetSet else { return true }
            if targetSet.contains(cd.decodedPath) { return true }
            return targetSet.contains(where: { cd.decodedPath.hasPrefix($0 + "/") })
        }

        let fh = try FileHandle(forReadingFrom: zipURL)
        defer { try? fh.close() }
        let fm = FileManager.default
        let total = max(1, selected.count)

        for (idx, cd) in selected.enumerated() {
            guard !cd.decodedPath.isEmpty else { continue }
            let destURL = try Self.validatedDestinationURL(for: cd.decodedPath, inside: destination)
            if cd.isDirectory {
                try fm.createDirectory(at: destURL, withIntermediateDirectories: true)
            } else {
                try fm.createDirectory(at: destURL.deletingLastPathComponent(), withIntermediateDirectories: true)
                try fh.seek(toOffset: UInt64(cd.localHeaderOffset))
                guard let lfh = try fh.read(upToCount: 30), lfh.count == 30,
                      lfh[0] == 0x50, lfh[1] == 0x4B, lfh[2] == 0x03, lfh[3] == 0x04 else {
                    return false
                }
                let lfhNameLen = UInt64(UInt16(lfh[26]) | (UInt16(lfh[27]) << 8))
                let lfhExtraLen = UInt64(UInt16(lfh[28]) | (UInt16(lfh[29]) << 8))
                try fh.seek(toOffset: UInt64(cd.localHeaderOffset) + 30 + lfhNameLen + lfhExtraLen)
                let rawPayload = cd.compressedSize > 0 ? (try fh.read(upToCount: Int(cd.compressedSize)) ?? Data()) : Data()
                let plainData: Data
                if cd.compressionMethod == 0 {
                    plainData = rawPayload
                } else {
                    plainData = try inflateRawDeflate(rawPayload, expectedSize: Int(cd.uncompressedSize))
                }
                try plainData.write(to: destURL, options: .atomic)
            }
            let pct = Int64((Double(idx + 1) / Double(total)) * 100.0)
            progress?(ArchiveTaskProgress(completed: pct, total: 100, message: cd.decodedPath, unit: .percentage, phase: .engineProcessing))
        }
        progress?(ArchiveTaskProgress(completed: 100, total: 100, message: zipURL.lastPathComponent, unit: .percentage, phase: .finalizing))
        return true
    }

    public func extract(
        _ url: URL,
        entries: [ArchiveEntry],
        to destination: URL,
        password: String? = nil,
        progress: (@Sendable (ArchiveTaskProgress) -> Void)? = nil
    ) async throws {
        guard let bin = executableURL else {
            throw ArchiveEngineError.engineFailure(backend: id, detail: "7zz binary not found")
        }
        for entry in entries {
            _ = try Self.validatedDestinationURL(for: entry.path, inside: destination)
        }
        try FileManager.default.createDirectory(at: destination, withIntermediateDirectories: true)

        let primary = ArchiveVolumeFamily.primaryURL(for: url)
        if primary.pathExtension.lowercased() == "zip",
           let legacyCatalog = Self.readLegacyZIPCentralDirectory(for: primary),
           legacyCatalog.hasLegacyNonUTF8Entries {
            let handled = try Self.extractLegacyCJKZip(
                primary,
                catalog: legacyCatalog,
                requestedEntries: entries,
                to: destination,
                progress: progress
            )
            if handled { return }
        }

        var baseArgs = ["x", "-y", "-bsp1", "-o\(destination.path)"]
        if let pw = password, !pw.isEmpty {
            baseArgs.append("-p\(pw)")
        } else {
            baseArgs.append("-p")
        }
        baseArgs.append(primary.path)

        var args = baseArgs
        if !entries.isEmpty {
            var pathVariants = Set<String>()
            for entry in entries {
                let raw = entry.path
                let forward = raw.replacingOccurrences(of: "\\", with: "/")
                let trimmed = forward.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
                for candidate in [raw, forward, trimmed] where !candidate.isEmpty {
                    pathVariants.insert(candidate)
                    pathVariants.insert(candidate.precomposedStringWithCanonicalMapping)
                    pathVariants.insert(candidate.decomposedStringWithCanonicalMapping)
                }
            }
            for p in pathVariants.sorted() {
                args.append(p)
            }
        }

        progress?(ArchiveTaskProgress(completed: 0, total: 100, message: primary.lastPathComponent, unit: .percentage, phase: .engineProcessing))
        _ = try await Self.runStreamingProcess(executable: bin, arguments: args, progress: progress)

        // Fallback ONLY if single-entry exact-path extraction produced nothing (e.g. exotic NFD/prefix mismatch)
        if entries.count == 1, let single = entries.first {
            let contents = (try? FileManager.default.contentsOfDirectory(atPath: destination.path)) ?? []
            if contents.isEmpty {
                var fallbackArgs = baseArgs
                let nameNFC = single.name.precomposedStringWithCanonicalMapping
                let nameNFD = single.name.decomposedStringWithCanonicalMapping
                fallbackArgs.append("*\(nameNFC)")
                if nameNFD != nameNFC {
                    fallbackArgs.append("*\(nameNFD)")
                }
                fallbackArgs.append("-r")
                _ = try await Self.runStreamingProcess(executable: bin, arguments: fallbackArgs, progress: progress)
            }
        }

        progress?(ArchiveTaskProgress(completed: 100, total: 100, message: primary.lastPathComponent, unit: .percentage, phase: .finalizing))
    }

    public func create(
        sources: [URL],
        at destination: URL,
        profile: CompressionProfile = CompressionProfile(format: .sevenZip),
        sourceMode: ArchiveCreationSourceMode = .preparedDirect,
        progress: (@Sendable (ArchiveTaskProgress) -> Void)? = nil
    ) async throws {
        // Native macOS metadata ZIP ("发给 Mac") uses system ditto so Resource Forks & xattrs are preserved identically to Archive Utility
        if profile.format == .zip,
           profile.preserveMacMetadata,
           (profile.password ?? "").isEmpty,
           (profile.volumeSize ?? 0) <= 0,
           profile.pathRemappings.isEmpty,
           sources.count == 1,
           let singleSource = sources.first,
           FileManager.default.isExecutableFile(atPath: "/usr/bin/ditto") {
            progress?(ArchiveTaskProgress(completed: 0, total: 100, message: destination.lastPathComponent, unit: .percentage, phase: .engineProcessing))
            _ = try await Self.runStreamingProcess(
                executable: URL(fileURLWithPath: "/usr/bin/ditto"),
                arguments: ["-c", "-k", "--sequesterRsrc", "--keepParent", singleSource.path, destination.path],
                progress: nil
            )
            progress?(ArchiveTaskProgress(completed: 100, total: 100, message: destination.lastPathComponent, unit: .percentage, phase: .finalizing))
            return
        }

        guard let bin = executableURL else {
            throw ArchiveEngineError.engineFailure(backend: id, detail: "7zz binary not found")
        }
        var args = ["a", "-y", "-bsp1", "-mx=\(max(0, min(9, profile.level)))"]
        if profile.format == .sevenZip {
            args.append("-t7z")
            args.append(profile.solid ? "-ms=on" : "-ms=off")
        } else if profile.format == .zip || profile.format == .jar || profile.format == .apk {
            args.append("-tzip")
            args.append("-mcu=on")
        }
        if let pw = profile.password, !pw.isEmpty {
            args.append("-p\(pw)")
            if profile.encryptHeaders && profile.format == .sevenZip {
                args.append("-mhe=on")
            }
        }
        if let volBytes = profile.volumeSize, volBytes > 0 {
            args.append("-v\(volBytes)b")
        }
        if !profile.preserveMacMetadata {
            args.append(contentsOf: [
                "-xr!*.DS_Store",
                "-xr!__MACOSX",
                "-xr!._*",
                "-xr!.AppleDouble",
                "-xr!*.AppleDouble"
            ])
        }
        args.append(destination.path)
        args.append(contentsOf: sources.map(\.path))

        progress?(ArchiveTaskProgress(completed: 0, total: 100, message: destination.lastPathComponent, unit: .percentage, phase: .engineProcessing))
        _ = try await Self.runStreamingProcess(executable: bin, arguments: args, progress: progress)

        // Apply path remappings in-archive if provided (keeps source files on disk untouched)
        if !profile.pathRemappings.isEmpty {
            var rnArgs = ["rn", "-y"]
            if let pw = profile.password, !pw.isEmpty {
                rnArgs.append("-p\(pw)")
            }
            rnArgs.append(destination.path)
            for (oldPath, newPath) in profile.pathRemappings where oldPath != newPath {
                _ = try? Self.runProcess(executable: bin, arguments: rnArgs + [oldPath, newPath])
            }
        }

        progress?(ArchiveTaskProgress(completed: 100, total: 100, message: destination.lastPathComponent, unit: .percentage, phase: .finalizing))
    }

    public func apply(
        _ changes: ChangeSet,
        to archiveURL: URL,
        profile: CompressionProfile = CompressionProfile(format: .sevenZip),
        progress: (@Sendable (ArchiveTaskProgress) -> Void)? = nil
    ) async throws {
        guard let bin = executableURL else {
            throw ArchiveEngineError.engineFailure(backend: id, detail: "7zz binary not found")
        }
        let fm = FileManager.default
        for op in changes.operations {
            switch op {
            case let .add(sourceURL, archivePath), let .replace(sourceURL, archivePath):
                let stageDir = fm.temporaryDirectory.appendingPathComponent("PureZip7zStage-\(UUID().uuidString)", isDirectory: true)
                try fm.createDirectory(at: stageDir, withIntermediateDirectories: true)
                defer { try? fm.removeItem(at: stageDir) }

                let cleanRel = archivePath.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
                let targetURL = stageDir.appendingPathComponent(cleanRel)
                try fm.createDirectory(at: targetURL.deletingLastPathComponent(), withIntermediateDirectories: true)

                var isDir: ObjCBool = false
                if fm.fileExists(atPath: sourceURL.path, isDirectory: &isDir) {
                    try fm.copyItem(at: sourceURL, to: targetURL)
                    var args = ["a", "-y"]
                    if archiveURL.pathExtension.lowercased() == "zip" {
                        args.append("-mcu=on")
                    }
                    if let pw = profile.password, !pw.isEmpty {
                        args.append("-p\(pw)")
                    }
                    if isDir.boolValue {
                        args.append("-r")
                    }
                    args.append(archiveURL.path)
                    args.append(cleanRel)
                    _ = try Self.runProcess(executable: bin, arguments: args, currentDirectoryURL: stageDir)
                }
            case let .delete(archivePath):
                var delArgs = ["d", "-y"]
                if let pw = profile.password, !pw.isEmpty {
                    delArgs.append("-p\(pw)")
                }
                delArgs.append(contentsOf: [archiveURL.path, archivePath])
                _ = try Self.runProcess(executable: bin, arguments: delArgs)
            case let .rename(from, to):
                var rnArgs = ["rn", "-y"]
                if let pw = profile.password, !pw.isEmpty {
                    rnArgs.append("-p\(pw)")
                }
                rnArgs.append(contentsOf: [archiveURL.path, from, to])
                _ = try Self.runProcess(executable: bin, arguments: rnArgs)
            }
        }
    }

    public func test(_ url: URL, password: String? = nil) async throws {
        guard let bin = executableURL else {
            throw ArchiveEngineError.engineFailure(backend: id, detail: "7zz binary not found")
        }
        let primary = ArchiveVolumeFamily.primaryURL(for: url)
        var args = ["t"]
        if let pw = password, !pw.isEmpty {
            args.append("-p\(pw)")
        } else {
            args.append("-p")
        }
        args.append(primary.path)
        _ = try Self.runProcess(executable: bin, arguments: args)
    }

    internal static func runProcess(executable: URL, arguments: [String], currentDirectoryURL: URL? = nil) throws -> String {
        let proc = Process()
        proc.executableURL = executable
        proc.arguments = arguments
        if let currentDirectoryURL = currentDirectoryURL {
            proc.currentDirectoryURL = currentDirectoryURL
        }
        let outPipe = Pipe()
        let errPipe = Pipe()
        proc.standardOutput = outPipe
        proc.standardError = errPipe

        try proc.run()
        var outData = Data()
        var errData = Data()
        let currentQoS = DispatchQoS.QoSClass(rawValue: qos_class_self()) ?? .userInitiated
        let targetQoS: DispatchQoS.QoSClass = (currentQoS == .userInteractive) ? .userInteractive : ((currentQoS == .unspecified || currentQoS == .background || currentQoS == .utility) ? .userInitiated : currentQoS)
        let queue = DispatchQueue.global(qos: targetQoS)
        let group = DispatchGroup()
        group.enter()
        queue.async {
            outData = outPipe.fileHandleForReading.readDataToEndOfFile()
            group.leave()
        }
        group.enter()
        queue.async {
            errData = errPipe.fileHandleForReading.readDataToEndOfFile()
            group.leave()
        }
        proc.waitUntilExit()
        group.wait()

        let outStr = String(data: outData, encoding: .utf8) ?? ""
        let errStr = String(data: errData, encoding: .utf8) ?? ""
        if proc.terminationStatus != 0 {
            let combined = (errStr + " " + outStr).lowercased()
            if combined.contains("password") ||
               combined.contains("cannot open encrypted archive") ||
               combined.contains("can not open encrypted archive") ||
               combined.contains("headers error") {
                throw ArchiveEngineError.wrongPassword
            }
            throw ArchiveEngineError.engineFailure(
                backend: "7zz",
                detail: "exit \(proc.terminationStatus): \(errStr.isEmpty ? outStr : errStr)"
            )
        }
        return outStr
    }

    internal static func runStreamingProcess(
        executable: URL,
        arguments: [String],
        currentDirectoryURL: URL? = nil,
        progress: (@Sendable (ArchiveTaskProgress) -> Void)? = nil
    ) async throws -> String {
        let proc = Process()
        proc.executableURL = executable
        proc.arguments = arguments
        if let currentDirectoryURL = currentDirectoryURL {
            proc.currentDirectoryURL = currentDirectoryURL
        }
        let outPipe = Pipe()
        let errPipe = Pipe()
        proc.standardOutput = outPipe
        proc.standardError = errPipe

        let currentQoS = DispatchQoS.QoSClass(rawValue: qos_class_self()) ?? .userInitiated
        let targetQoS: DispatchQoS.QoSClass = (currentQoS == .userInteractive) ? .userInteractive : ((currentQoS == .unspecified || currentQoS == .background || currentQoS == .utility) ? .userInitiated : currentQoS)
        let queue = DispatchQueue.global(qos: targetQoS)

        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                queue.async {
                    var outData = Data()
                    var errData = Data()
                    let group = DispatchGroup()

                    group.enter()
                    queue.async {
                        let handle = outPipe.fileHandleForReading
                        while true {
                            let chunk = handle.availableData
                            if chunk.isEmpty { break }
                            outData.append(chunk)
                            if let str = String(data: chunk, encoding: .utf8) {
                                Self.parse7zProgress(str, progress: progress)
                            }
                        }
                        group.leave()
                    }

                    group.enter()
                    queue.async {
                        errData = errPipe.fileHandleForReading.readDataToEndOfFile()
                        group.leave()
                    }

                    do {
                        try proc.run()
                        proc.waitUntilExit()
                        group.wait()

                        let outStr = String(data: outData, encoding: .utf8) ?? ""
                        let errStr = String(data: errData, encoding: .utf8) ?? ""
                        if proc.terminationStatus != 0 {
                            let combined = (errStr + " " + outStr).lowercased()
                            if combined.contains("password") ||
                               combined.contains("cannot open encrypted archive") ||
                               combined.contains("can not open encrypted archive") ||
                               combined.contains("headers error") {
                                continuation.resume(throwing: ArchiveEngineError.wrongPassword)
                                return
                            }
                            continuation.resume(throwing: ArchiveEngineError.engineFailure(
                                backend: "7zz",
                                detail: "exit \(proc.terminationStatus): \(errStr.isEmpty ? outStr : errStr)"
                            ))
                            return
                        }
                        continuation.resume(returning: outStr)
                    } catch {
                        continuation.resume(throwing: error)
                    }
                }
            }
        } onCancel: {
            if proc.isRunning {
                proc.terminate()
            }
        }
    }

    private static func parse7zProgress(_ text: String, progress: (@Sendable (ArchiveTaskProgress) -> Void)?) {
        guard let progress = progress else { return }
        let lines = text.split(whereSeparator: { $0 == "\r" || $0 == "\n" })
        for line in lines {
            let s = String(line)
            if let pctRange = s.range(of: #"\b(\d{1,3})%"#, options: .regularExpression) {
                let pctStr = s[pctRange].replacingOccurrences(of: "%", with: "").trimmingCharacters(in: .whitespaces)
                if let pct = Int(pctStr) {
                    var currentFile = ""
                    if let plusIdx = s.range(of: "+ ") {
                        currentFile = String(s[plusIdx.upperBound...]).trimmingCharacters(in: .whitespacesAndNewlines)
                    }
                    progress(ArchiveTaskProgress(
                        completed: Int64(pct),
                        total: 100,
                        message: currentFile,
                        unit: .percentage,
                        phase: .engineProcessing
                    ))
                }
            }
        }
    }
}
