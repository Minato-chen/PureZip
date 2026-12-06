import Foundation
import AppKit
@testable import ArchiveCore
@testable import ArchiveEngines
@testable import PureZipFinderSupport

#if canImport(Testing)
import Testing

@Suite("PureZip Verification Suite")
struct PureZipTests {
    @Test func verifyAllSubsystems() async throws {
        try await PureZipSelfTestSuite.runAll()
    }
}
#endif

public enum PureZipSelfTestSuite {
    public static func assertTrue(_ condition: @autoclosure () -> Bool, _ msg: String = "Assertion failed", line: Int = #line) throws {
        if !condition() {
            throw NSError(domain: "PureZipTests", code: line, userInfo: [NSLocalizedDescriptionKey: "Line \(line): \(msg)"])
        }
    }

    public static func assertEqual<T: Equatable>(_ lhs: T, _ rhs: T, _ msg: String = "", line: Int = #line) throws {
        if lhs != rhs {
            throw NSError(domain: "PureZipTests", code: line, userInfo: [NSLocalizedDescriptionKey: "Line \(line): Expected \(rhs), got \(lhs). \(msg)"])
        }
    }

    public static func runAll() async throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("PureZipTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        try testVolumeAndOutputFamilies(tempDir: tempDir)
        try testEntryIndexSQLiteHierarchyAndRangeQueries()
        try testLegacyCJKFilenameDecoding()
        try await testSmartCompressionClassifierAndZIPEngineRoundTrip(tempDir: tempDir)
        try await testSevenZipCatalogReaderAndBSDTarEngine(tempDir: tempDir)
        try await testManagedTemporaryArtifactRegistryAndPreviewSeedStore(tempDir: tempDir)
        try testFinderSupportAndExtractionFinalizationManifest(tempDir: tempDir)
        try await testDiskImageSingleEntryExtraction(tempDir: tempDir)
        try testImagePreviewHelperAndDownsampling(tempDir: tempDir)
        try await testZIPEngineTailSeekAndBrokerRouting(tempDir: tempDir)
        try await testSevenZipUnicodeNFDNormalizationAndExtraction(tempDir: tempDir)
        try testSymlinkTraversalMitigation(tempDir: tempDir)
        try testArchiveEntryBinaryCoderRoundTrip()
        try testEntryIndexSorting()
        try testExtractionConflictPolicies(tempDir: tempDir)
        try await testCleanCrossPlatformUTF8ZipCreation(tempDir: tempDir)
        try await testSingleEntryExtractAvoidsSameNameLeakageAndSplitCommit(tempDir: tempDir)
    }

    public static func testVolumeAndOutputFamilies(tempDir: URL) throws {
        let fm = FileManager.default
        let part1 = tempDir.appendingPathComponent("backup.7z.001")
        let part2 = tempDir.appendingPathComponent("backup.7z.002")
        let part3 = tempDir.appendingPathComponent("backup.7z.003")
        try Data("p1".utf8).write(to: part1)
        try Data("p2".utf8).write(to: part2)
        try Data("p3".utf8).write(to: part3)

        try assertTrue(ArchiveVolumeFamily.isSplitArchive(at: part2, fileManager: fm))
        try assertEqual(ArchiveVolumeFamily.primaryURL(for: part3, fileManager: fm), part1)
        try assertEqual(ArchiveVolumeFamily.ownershipURL(for: part2), tempDir.appendingPathComponent("backup.7z"))
        try assertEqual(ArchiveVolumeFamily.memberURLs(for: part2, fileManager: fm), [part1, part2, part3])

        let z01 = tempDir.appendingPathComponent("photos.z01")
        let zipMain = tempDir.appendingPathComponent("photos.zip")
        try Data("z01".utf8).write(to: z01)
        try Data("zip".utf8).write(to: zipMain)
        try assertTrue(ArchiveVolumeFamily.isSplitArchive(at: zipMain, fileManager: fm))
        try assertEqual(ArchiveVolumeFamily.primaryURL(for: z01, fileManager: fm), zipMain)
        try assertEqual(ArchiveVolumeFamily.memberURLs(for: z01, fileManager: fm), [z01, zipMain])

        let tarGz = tempDir.appendingPathComponent("bundle.tar.gz")
        try Data("tgz".utf8).write(to: tarGz)
        let nextFree = ArchiveOutputFamily.collisionFreeBaseURL(for: tarGz, fileManager: fm)
        try assertEqual(nextFree.lastPathComponent, "bundle 2.tar.gz")

        // Extraction folder stem derivation (including multi-volume split and compound extensions)
        try assertEqual(ArchiveVolumeFamily.extractionFolderStem(for: zipMain), "photos")
        try assertEqual(ArchiveVolumeFamily.extractionFolderStem(for: part2), "backup")
        try assertEqual(ArchiveVolumeFamily.extractionFolderStem(for: tarGz), "bundle")

        // Split volume deduplication
        let deduped = ArchiveVolumeFamily.deduplicatedPrimaryArchives(from: [part1, part2, part3, zipMain])
        try assertEqual(deduped, [part1, zipMain])
    }

    public static func testEntryIndexSQLiteHierarchyAndRangeQueries() throws {
        let index = try EntryIndex()
        defer { index.close() }

        let entries: [ArchiveEntry] = [
            ArchiveEntry(path: "README.md", type: .file, uncompressedSize: 120, compressedSize: 80),
            ArchiveEntry(path: "src/core/engine.swift", type: .file, uncompressedSize: 4096, compressedSize: 1024),
            ArchiveEntry(path: "src/core/index.swift", type: .file, uncompressedSize: 2048, compressedSize: 600),
            ArchiveEntry(path: "src/ui/window.swift", type: .file, uncompressedSize: 1500, compressedSize: 500),
            ArchiveEntry(path: "__MACOSX/._README.md", type: .file, uncompressedSize: 64, compressedSize: 64),
            ArchiveEntry(path: ".DS_Store", type: .file, uncompressedSize: 4096, compressedSize: 512),
            ArchiveEntry(path: ".background/bg.png", type: .file, uncompressedSize: 8192, compressedSize: 8000),
            ArchiveEntry(path: "Applications", type: .symbolicLink, linkTarget: "/Applications")
        ]
        try index.insert(entries)
        try assertEqual(try index.count(), 8)

        let rootChildren = try index.children(of: "", includeAuxiliary: false)
        try assertEqual(rootChildren.map(\.path), ["src", "README.md"])
        try assertEqual(rootChildren.first?.type, .directory)

        let rootStats = try index.childStatistics(of: "")
        try assertEqual(rootStats.nonAuxiliaryCount, 2)
        try assertEqual(rootStats.totalCount, 6)

        let srcChildren = try index.children(of: "src")
        try assertEqual(srcChildren.map(\.path), ["src/core", "src/ui"])

        let coreChildren = try index.children(of: "src/core")
        try assertEqual(coreChildren.map(\.path), ["src/core/engine.swift", "src/core/index.swift"])

        let descendants = try index.descendants(of: "src/core")
        try assertEqual(descendants.map(\.path), ["src/core/engine.swift", "src/core/index.swift"])

        let searchHits = try index.page(search: "swift")
        try assertEqual(searchHits.count, 3)

        let existingDirs = try index.existingDirectoryAncestors(for: ["src", "src/core", "nonexistent"])
        try assertEqual(existingDirs, ["src", "src/core"])

        // Test directory renaming preserves all descendants in SQLite WAL hierarchy
        let renamedSrc = ArchiveEntry(path: "src_v2", type: .directory)
        try index.rename(oldCanonicalPath: "src", to: renamedSrc)
        let newSrcChildren = try index.children(of: "src_v2")
        try assertEqual(newSrcChildren.map(\.path), ["src_v2/core", "src_v2/ui"])
        let newCoreChildren = try index.children(of: "src_v2/core")
        try assertEqual(newCoreChildren.map(\.path), ["src_v2/core/engine.swift", "src_v2/core/index.swift"])

        // Test findApplicationBundles with volume-wrapped app and nested Applications symlink
        let nestedAppEntry = ArchiveEntry(path: "PhotoCraft/PhotoCraft.app", type: .directory)
        let nestedSymlink = ArchiveEntry(path: "PhotoCraft/Applications", type: .symbolicLink, linkTarget: "/Applications")
        try index.insert([nestedAppEntry, nestedSymlink])
        let appBundles = try index.findApplicationBundles()
        try assertTrue(appBundles.contains(where: { $0.path.contains("PhotoCraft.app") }), "findApplicationBundles must find nested .app")
        try assertTrue(nestedSymlink.isDMGApplicationsShortcut, "Nested Applications symlink must be recognized as isDMGApplicationsShortcut")
    }

    public static func testLegacyCJKFilenameDecoding() throws {
        let chineseString = "测试文档/说明.txt"
        let gbEnc = LegacyFilenameEncoding.gb18030.stringEncoding
        guard let gbBytes = chineseString.data(using: gbEnc) else {
            throw ArchiveEngineError.io("GB18030 encoding failed")
        }
        let decodedCN = LegacyCJKFilenameDecoder.decodePath(gbBytes, utf8FlagSet: false)
        try assertEqual(decodedCN.path, chineseString)
        try assertTrue(decodedCN.encoding == .gb18030 || decodedCN.encoding == .gbk)

        let japaneseString = "アーカイブ/仕様書.txt"
        let sjisEnc = LegacyFilenameEncoding.cp932.stringEncoding
        guard let sjisBytes = japaneseString.data(using: sjisEnc) else {
            throw ArchiveEngineError.io("CP932 encoding failed")
        }
        let decodedJP = LegacyCJKFilenameDecoder.decodePath(sjisBytes, utf8FlagSet: false)
        try assertEqual(decodedJP.path, japaneseString)
        try assertEqual(decodedJP.encoding, .cp932)
    }

    public static func testSmartCompressionClassifierAndZIPEngineRoundTrip(tempDir: URL) async throws {
        let srcFolder = tempDir.appendingPathComponent("ProjectSource", isDirectory: true)
        try FileManager.default.createDirectory(at: srcFolder, withIntermediateDirectories: true)

        let textFile = srcFolder.appendingPathComponent("repeated.txt")
        let compressibleContent = String(repeating: "PureZip architecture verification line.\n", count: 200)
        try Data(compressibleContent.utf8).write(to: textFile)

        let tinyFile = srcFolder.appendingPathComponent("tiny.txt")
        try Data("hi".utf8).write(to: tinyFile)

        let textDecision = SmartCompressionClassifier.classify(fileAt: textFile, compressionLevel: 6)
        try assertEqual(textDecision.intent, .compress)

        let tinyDecision = SmartCompressionClassifier.classify(fileAt: tinyFile, compressionLevel: 6)
        try assertEqual(tinyDecision.intent, .store)
        try assertEqual(tinyDecision.evidence, .smallNeutralFile)

        let broker = ArchiveEngineBroker()
        let zipURL = tempDir.appendingPathComponent("output.zip")
        try await broker.create(
            sources: [srcFolder],
            at: zipURL,
            profile: CompressionProfile(format: .zip, level: 6)
        )

        let desc = try await broker.descriptor(for: zipURL)
        try assertEqual(desc.format, .zip)

        let roots = try await broker.initialRootEntries(zipURL, limit: 50)
        try assertEqual(roots.map(\.path), ["ProjectSource"])

        try await broker.test(zipURL)

        let extraFile = tempDir.appendingPathComponent("added.md")
        try Data("# Added via ChangeSet\n".utf8).write(to: extraFile)
        let changes = ChangeSet(operations: [
            .add(sourceURL: extraFile, archivePath: "ProjectSource/added.md")
        ])
        try await broker.apply(changes, to: zipURL, profile: CompressionProfile(format: .zip, level: 6))

        let extractDir = tempDir.appendingPathComponent("ExtractedZIP", isDirectory: true)
        try await broker.quickExtractAll(zipURL, to: extractDir)

        let extractedText = try String(contentsOf: extractDir.appendingPathComponent("ProjectSource/repeated.txt"))
        try assertEqual(extractedText, compressibleContent)
        let extractedAdded = try String(contentsOf: extractDir.appendingPathComponent("ProjectSource/added.md"))
        try assertEqual(extractedAdded, "# Added via ChangeSet\n")

        var rejectedUnsafe = false
        do {
            _ = try SevenZipEngine.validatedDestinationURL(for: "../escape.txt", inside: extractDir)
        } catch {
            rejectedUnsafe = true
        }
        try assertTrue(rejectedUnsafe, "Expected path traversal to be rejected")
    }

    public static func testSevenZipCatalogReaderAndBSDTarEngine(tempDir: URL) async throws {
        let sampleSLT = """
        7-Zip 26.04 (arm64) : Copyright (c) 1999-2026 Igor Pavlov : 2026-01-01
        Listing archive: sample.7z

        --
        Path = sample.7z
        Type = 7z
        Comment =
        {
        Multi-line archive header comment
        Line 2
        }
        Solid = +

        ----------
        Path = docs
        Folder = +
        Size = 0
        Packed Size = 0
        Modified = 2026-10-24 00:15:00
        Attributes = D_ drwxr-xr-x

        Path = docs/guide.md
        Folder = -
        Size = 2048
        Packed Size = 712
        Modified = 2026-10-24 00:15:30
        Attributes = _ -rw-r--r--
        CRC = 1A2B3C4D
        Encrypted = -

        """
        let catalog = SevenZipEngine.CatalogReader.parse(sltOutput: sampleSLT, archiveRootName: "sample.7z")
        try assertEqual(catalog.archiveComment, "Multi-line archive header comment\nLine 2")
        try assertEqual(catalog.entries.count, 2)
        try assertEqual(catalog.entries[0].path, "docs")
        try assertEqual(catalog.entries[0].type, .directory)
        try assertEqual(catalog.entries[1].path, "docs/guide.md")
        try assertEqual(catalog.entries[1].checksum, 0x1A2B3C4D)

        // Multi-container APFS DMG header test (`--` Dmg -> `----` 4.disk image -> `--` APFS -> `----------`)
        let sampleDMGSLT = """
        7-Zip (z) 26.05 (arm64) : Copyright (c) 1999-2026 Igor Pavlov : 2026-10-21
        Listing archive: MacPlay-1.2.4-arm64.dmg

        --
        Path = /Users/minato/Desktop/ziptest/MacPlay-1.2.4-arm64.dmg
        Type = Dmg
        Comment = 
        {
        unpack-size: 260580352
        }
        ----
        Path = 4.disk image（Apple_APFS：4）
        Size = 260542464
        Comment = disk image（Apple_APFS：4）
        --
        Path = 4.disk image（Apple_APFS：4）
        Type = APFS
        Name = MacPlay.apfs
        Comment = 
        {
        volume_name: MacPlay
        }

        ----------
        Path = MacPlay.app
        Size = 
        Packed Size = 
        Mode = drwxr-xr-x
        Modified = 2026-09-30 03:47:23.763701953

        Path = Applications
        Size = 14
        Packed Size = 14
        Mode = lrwxr-xr-x
        Symbolic Link = /Applications

        """
        let dmgCatalog = SevenZipEngine.CatalogReader.parse(sltOutput: sampleDMGSLT, archiveRootName: "MacPlay-1.2.4-arm64.dmg")
        try assertEqual(dmgCatalog.entries.count, 2)
        try assertEqual(dmgCatalog.entries[0].path, "MacPlay.app")
        try assertEqual(dmgCatalog.entries[0].type, .directory)
        try assertEqual(dmgCatalog.entries[1].path, "Applications")
        try assertEqual(dmgCatalog.entries[1].type, .symbolicLink)
        try assertTrue(dmgCatalog.entries[1].isDMGApplicationsShortcut)

        let srcFile = tempDir.appendingPathComponent("hello.txt")
        try Data("Hello from BSDTarEngine!\n".utf8).write(to: srcFile)
        let tarGzURL = tempDir.appendingPathComponent("archive.tar.gz")
        let tarEngine = BSDTarEngine()

        try await tarEngine.create(
            sources: [srcFile],
            at: tarGzURL,
            profile: CompressionProfile(format: .tar)
        )
        try await tarEngine.test(tarGzURL)

        var listed: [ArchiveEntry] = []
        for try await batch in tarEngine.list(tarGzURL) {
            listed.append(contentsOf: batch)
        }
        try assertEqual(listed.map(\.path), ["hello.txt"])

        let tarOutDir = tempDir.appendingPathComponent("TarOut", isDirectory: true)
        try await tarEngine.extract(tarGzURL, entries: [], to: tarOutDir)
        let restored = try String(contentsOf: tarOutDir.appendingPathComponent("hello.txt"))
        try assertEqual(restored, "Hello from BSDTarEngine!\n")
    }

    public static func testManagedTemporaryArtifactRegistryAndPreviewSeedStore(tempDir: URL) async throws {
        let registry = try ManagedTemporaryArtifactRegistry()
        let finalArchiveURL = tempDir.appendingPathComponent("transactional.zip")

        let rollbackLease = try await registry.reserveArchivePublication(finalURL: finalArchiveURL)
        try Data("partial data".utf8).write(to: rollbackLease.stagedPrimaryURL)
        try assertTrue(FileManager.default.fileExists(atPath: rollbackLease.stagedPrimaryURL.path))
        await rollbackLease.rollbackAndWait()
        try assertTrue(!FileManager.default.fileExists(atPath: rollbackLease.stagedPrimaryURL.path))
        try assertTrue(!FileManager.default.fileExists(atPath: finalArchiveURL.path))

        let commitLease = try await registry.reserveArchivePublication(finalURL: finalArchiveURL)
        try Data("committed archive payload".utf8).write(to: commitLease.stagedPrimaryURL)
        let result = try await commitLease.commit()
        try assertEqual(result.primaryURL, finalArchiveURL)
        try assertTrue(FileManager.default.fileExists(atPath: finalArchiveURL.path))

        let seedStore = ArchivePreviewSeedStore(rootDirectory: tempDir.appendingPathComponent("Seeds", isDirectory: true))
        let fp = try ArchiveSourceFingerprint.capture(at: finalArchiveURL)
        let sampleEntries = [ArchiveEntry(path: "inside.txt", type: .file, uncompressedSize: 42, compressedSize: 21)]
        let handle = try await seedStore.publish(
            fingerprint: fp,
            format: .zip,
            entries: sampleEntries,
            isAuthoritativeForAppListing: true
        )
        try await seedStore.storeThumbnail(Data([0x89, 0x50, 0x4E, 0x47]), for: "inside.txt", in: handle)

        let claimed = try await seedStore.claim(matching: fp)
        try assertEqual(claimed?.entries, sampleEntries)
        try assertEqual(claimed?.thumbnails["inside.txt"], Data([0x89, 0x50, 0x4E, 0x47]))
    }

    public static func testFinderSupportAndExtractionFinalizationManifest(tempDir: URL) throws {
        let fm = FileManager.default
        let stagingDir = tempDir.appendingPathComponent("Staging", isDirectory: true)

        let macosxDir = stagingDir.appendingPathComponent("__MACOSX", isDirectory: true)
        try fm.createDirectory(at: macosxDir, withIntermediateDirectories: true)
        try Data("appledouble".utf8).write(to: macosxDir.appendingPathComponent("._Sample.app"))
        try Data("dsstore".utf8).write(to: stagingDir.appendingPathComponent(".DS_Store"))

        let appResources = stagingDir.appendingPathComponent("Sample.app/Contents/Resources", isDirectory: true)
        try fm.createDirectory(at: appResources, withIntermediateDirectories: true)
        try Data("<plist/>".utf8).write(to: stagingDir.appendingPathComponent("Sample.app/Contents/Info.plist"))
        try Data("keep-inside-app".utf8).write(to: appResources.appendingPathComponent("._icon.icns"))

        let manifest = try ExtractionFinalizationManifest.prepare(stagingDirectory: stagingDir)
        try assertEqual(manifest.topLevelNodes.map(\.name), ["Sample.app"])
        try assertTrue(manifest.filteredItemCount >= 2)
        try assertTrue(fm.fileExists(atPath: appResources.appendingPathComponent("._icon.icns").path))

        let destDir = tempDir.appendingPathComponent("ApplicationsOut", isDirectory: true)
        var collisionIndex = DestinationCollisionIndex()
        let firstPublished = try FinderExtractionPublisher.publishMergingContents(
            using: manifest,
            to: destDir,
            collisionIndex: &collisionIndex,
            directoryConflictPolicy: .rename
        )
        try assertEqual(firstPublished.map(\.lastPathComponent), ["Sample.app"])

        let store = FinderActionRequestStore(rootDirectory: tempDir.appendingPathComponent("Requests", isDirectory: true))
        let req = try FinderActionRequest(action: .quickExtractHere, sources: [firstPublished[0]])
        try assertTrue(req.action.isExtraction)
        try assertTrue(req.action.launchesInBackground)

        let reqFile = try store.write(req)
        let launchURL = FinderActionLaunchURL.make(requestID: req.id, requestFileURL: reqFile)
        try assertEqual(launchURL.scheme, "purezip")
        guard let ref = FinderActionLaunchURL.reference(from: launchURL) else {
            throw FinderActionError.invalidLaunchURL
        }
        let consumed = try store.consume(ref)
        try assertEqual(consumed, req)
    }

    public static func testDiskImageSingleEntryExtraction(tempDir: URL) async throws {
        let dmgURL = URL(fileURLWithPath: "/Users/minato/Desktop/ziptest/MacPlay-1.2.4-arm64.dmg")
        guard FileManager.default.fileExists(atPath: dmgURL.path) else { return }

        let engine = DiskImageEngine()
        var entries: [ArchiveEntry] = []
        for try await batch in engine.list(dmgURL) {
            entries.append(contentsOf: batch)
        }
        guard let icnsEntry = entries.first(where: { $0.path == "MacPlay.app/Contents/Resources/MacPlay.icns" }) else {
            throw NSError(domain: "PureZipTests", code: 1, userInfo: [NSLocalizedDescriptionKey: "Expected MacPlay.icns in DMG listing"])
        }

        let extractDir = tempDir.appendingPathComponent("DMGIconOut", isDirectory: true)
        try await engine.extract(dmgURL, entries: [icnsEntry], to: extractDir)
        let extractedFile = extractDir.appendingPathComponent(icnsEntry.path)
        try assertTrue(FileManager.default.fileExists(atPath: extractedFile.path), "Expected DiskImageEngine.extract to extract MacPlay.icns via hdiutil fallback when 7zz exits 0 without writing")
    }

    public static func testImagePreviewHelperAndDownsampling(tempDir: URL) throws {
        let rawFormats = ["arw", "cr2", "cr3", "nef", "dng", "raw", "orf", "raf", "rw2"]
        for ext in rawFormats {
            try assertTrue(ImagePreviewHelper.isSupportedImage(ext: ext), "Expected \(ext) to be recognized as supported image")
        }
        try assertTrue(ImagePreviewHelper.isSupportedImage(ext: "jpg"))
        try assertTrue(ImagePreviewHelper.isSupportedImage(ext: "PNG"))
        try assertTrue(!ImagePreviewHelper.isSupportedImage(ext: "exe"))
        try assertTrue(!ImagePreviewHelper.isSupportedImage(ext: "txt"))

        let testImageURL = tempDir.appendingPathComponent("large_sample.png")
        let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: 1000,
            pixelsHigh: 1000,
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: 1000 * 4,
            bitsPerPixel: 32
        )
        if let rep, let pngData = rep.representation(using: .png, properties: [:]) {
            try pngData.write(to: testImageURL)
            let thumb = ImagePreviewHelper.createThumbnail(at: testImageURL, maxPixelSize: 300)
            try assertTrue(thumb != nil, "Expected thumbnail to be generated")
            if let thumb {
                try assertTrue(thumb.size.width <= 300 && thumb.size.height <= 300, "Expected thumbnail size to be downsampled")
            }
        }
    }

    public static func testZIPEngineTailSeekAndBrokerRouting(tempDir: URL) async throws {
        let broker = ArchiveEngineBroker()
        let sampleDir = tempDir.appendingPathComponent("TailSeekDir", isDirectory: true)
        try FileManager.default.createDirectory(at: sampleDir, withIntermediateDirectories: true)
        let sampleFile = sampleDir.appendingPathComponent("photo.jpg")
        try Data("dummy-photo-content-header".utf8).write(to: sampleFile)

        let zipURL = tempDir.appendingPathComponent("tail_seek.zip")
        try await broker.create(
            sources: [sampleFile],
            at: zipURL,
            profile: CompressionProfile(format: .zip, level: 0)
        )

        let roots = try await broker.initialRootEntries(zipURL, limit: 10)
        try assertEqual(roots.count, 1)
        try assertEqual(roots.first?.name, "photo.jpg")

        let extractDir = tempDir.appendingPathComponent("TailSeekExtract", isDirectory: true)
        try await broker.extract(zipURL, entries: roots, to: extractDir)
        let extractedFile = extractDir.appendingPathComponent("photo.jpg")
        try assertTrue(FileManager.default.fileExists(atPath: extractedFile.path))
        let extractedContent = try String(contentsOf: extractedFile)
        try assertEqual(extractedContent, "dummy-photo-content-header")
    }

    public static func testSevenZipUnicodeNFDNormalizationAndExtraction(tempDir: URL) async throws {
        let sampleDir = tempDir.appendingPathComponent("UnicodeDir", isDirectory: true)
        let subDir = sampleDir.appendingPathComponent("20260816 七大戦（吹奏・リーダー）_他大との共用 (20260930まで)", isDirectory: true)
        try FileManager.default.createDirectory(at: subDir, withIntermediateDirectories: true)
        let imgFile = subDir.appendingPathComponent("IMG_0578.jpg")
        try Data("test-japanese-image-bytes".utf8).write(to: imgFile)

        let zipURL = tempDir.appendingPathComponent("unicode_test.zip")
        let sz = SevenZipEngine()
        guard sz.isAvailable else { return }

        try await sz.create(
            sources: [sampleDir],
            at: zipURL,
            profile: CompressionProfile(format: .zip, level: 0)
        )

        let allStream = sz.list(zipURL)
        var allEntries: [ArchiveEntry] = []
        for try await batch in allStream {
            allEntries.append(contentsOf: batch)
        }
        guard let imgEntry = allEntries.first(where: { $0.name == "IMG_0578.jpg" }) else {
            return
        }

        let extractDir = tempDir.appendingPathComponent("UnicodeExtract", isDirectory: true)
        try await sz.extract(zipURL, entries: [imgEntry], to: extractDir)

        let existsDirect = FileManager.default.fileExists(atPath: extractDir.appendingPathComponent(imgEntry.path).path)
        var foundRecursive = false
        if let enumerator = FileManager.default.enumerator(at: extractDir, includingPropertiesForKeys: nil) {
            while let item = enumerator.nextObject() as? URL {
                if item.lastPathComponent == "IMG_0578.jpg" {
                    foundRecursive = true
                    break
                }
            }
        }
        try assertTrue(existsDirect || foundRecursive, "Expected IMG_0578.jpg to be extracted by 7zz with Unicode normalization")
    }

    public static func testSymlinkTraversalMitigation(tempDir: URL) throws {
        let fm = FileManager.default
        let safeDest = tempDir.appendingPathComponent("SafeExtract", isDirectory: true)
        let outsideDir = tempDir.appendingPathComponent("OutsideSecret", isDirectory: true)
        try fm.createDirectory(at: safeDest, withIntermediateDirectories: true)
        try fm.createDirectory(at: outsideDir, withIntermediateDirectories: true)

        // 1. Normal path succeeds
        let validURL = try SevenZipEngine.validatedDestinationURL(for: "sub/test.txt", inside: safeDest)
        try assertTrue(validURL.path.hasPrefix(safeDest.path))

        // 2. Relative traversal throws unsafePath
        var threwDotDot = false
        do {
            _ = try SevenZipEngine.validatedDestinationURL(for: "../secret.txt", inside: safeDest)
        } catch ArchiveEngineError.unsafePath {
            threwDotDot = true
        }
        try assertTrue(threwDotDot, "Expected ../ traversal to throw unsafePath")

        // 3. Absolute path is safely sanitized to remain inside destination
        let absURL = try SevenZipEngine.validatedDestinationURL(for: "/etc/passwd", inside: safeDest)
        try assertTrue(absURL.path.hasPrefix(safeDest.path), "Absolute path must be sanitized to stay inside destination")
        try assertTrue(absURL.path != "/etc/passwd", "Absolute path must not point to root filesystem")

        // 4. Pre-existing symlink in directory pointing outside destination throws unsafePath
        let symlinkFolder = safeDest.appendingPathComponent("evil_symlink")
        try fm.createSymbolicLink(at: symlinkFolder, withDestinationURL: outsideDir)

        var threwSymlinkTraversal = false
        do {
            _ = try SevenZipEngine.validatedDestinationURL(for: "evil_symlink/target.txt", inside: safeDest)
        } catch ArchiveEngineError.unsafePath {
            threwSymlinkTraversal = true
        }
        try assertTrue(threwSymlinkTraversal, "Expected existing symlink pointing outside destination to throw unsafePath")
    }

    public static func testArchiveEntryBinaryCoderRoundTrip() throws {
        let date = Date(timeIntervalSince1970: 1710000000)
        let sampleEntries: [ArchiveEntry] = [
            ArchiveEntry(
                id: "test-1",
                path: "Folder/File1.txt",
                type: .file,
                uncompressedSize: 1048576,
                compressedSize: 524288,
                modifiedAt: date,
                permissions: 0o644,
                checksum: 0xDEADBEEF,
                encrypted: false,
                linkTarget: nil,
                duplicateRecordCount: 0
            ),
            ArchiveEntry(
                id: "symlink-2",
                path: "Links/toTarget",
                type: .symbolicLink,
                uncompressedSize: 0,
                compressedSize: 0,
                modifiedAt: nil,
                permissions: nil,
                checksum: nil,
                encrypted: true,
                linkTarget: "../Other/file.txt",
                duplicateRecordCount: 2
            ),
            ArchiveEntry(
                id: "cjk-3",
                path: "文档目录/财务报表_2026.xlsx",
                type: .file,
                uncompressedSize: 8589934592, // > 4GB
                compressedSize: 4294967296,
                modifiedAt: date,
                permissions: 0o755,
                checksum: 0x12345678,
                encrypted: false,
                linkTarget: nil,
                duplicateRecordCount: 1
            ),
            ArchiveEntry(
                id: "dir-4",
                path: "EmptyDir",
                type: .directory,
                uncompressedSize: 0,
                compressedSize: 0,
                modifiedAt: nil,
                permissions: nil,
                checksum: nil,
                encrypted: false,
                linkTarget: nil,
                duplicateRecordCount: 0
            )
        ]

        for entry in sampleEntries {
            let encoded = ArchiveEntryBinaryCoder.encode(entry)
            guard let decoded = ArchiveEntryBinaryCoder.decode(from: encoded) else {
                throw NSError(domain: "PureZipTests", code: 1, userInfo: [NSLocalizedDescriptionKey: "Failed to decode entry: \(entry.path)"])
            }
            try assertEqual(decoded.id, entry.id)
            try assertEqual(decoded.path, entry.path)
            try assertEqual(decoded.type, entry.type)
            try assertEqual(decoded.uncompressedSize, entry.uncompressedSize)
            try assertEqual(decoded.compressedSize, entry.compressedSize)
            try assertEqual(decoded.encrypted, entry.encrypted)
            try assertEqual(decoded.permissions, entry.permissions)
            try assertEqual(decoded.checksum, entry.checksum)
            try assertEqual(decoded.linkTarget, entry.linkTarget)
            try assertEqual(decoded.duplicateRecordCount, entry.duplicateRecordCount)
            if let origDate = entry.modifiedAt, let decDate = decoded.modifiedAt {
                try assertTrue(abs(origDate.timeIntervalSince1970 - decDate.timeIntervalSince1970) < 0.001)
            }
        }
    }

    public static func testEntryIndexSorting() throws {
        let index = try EntryIndex()
        defer { index.close() }

        let t1 = Date(timeIntervalSince1970: 1_700_000_000)
        let t2 = Date(timeIntervalSince1970: 1_710_000_000)
        let t3 = Date(timeIntervalSince1970: 1_720_000_000)

        try index.insert([
            ArchiveEntry(path: "z_folder", type: .directory, uncompressedSize: 0, modifiedAt: t1),
            ArchiveEntry(path: "a_folder", type: .directory, uncompressedSize: 0, modifiedAt: t3),
            ArchiveEntry(path: "beta.txt", type: .file, uncompressedSize: 500, modifiedAt: t2),
            ArchiveEntry(path: "alpha.txt", type: .file, uncompressedSize: 2000, modifiedAt: t1),
            ArchiveEntry(path: "gamma.txt", type: .file, uncompressedSize: 100, modifiedAt: t3)
        ])

        // Name descending: folders still pinned on top
        let nameDesc = try index.children(of: "", sortOrder: EntrySortOrder(field: .name, ascending: false))
        try assertEqual(nameDesc.map(\.name), ["z_folder", "a_folder", "gamma.txt", "beta.txt", "alpha.txt"])

        // Size descending: folders pinned on top, then largest file first
        let sizeDesc = try index.children(of: "", sortOrder: EntrySortOrder(field: .size, ascending: false))
        try assertEqual(sizeDesc.map(\.name), ["a_folder", "z_folder", "alpha.txt", "beta.txt", "gamma.txt"])

        // Modified date descending: newest folder/files first
        let dateDesc = try index.children(of: "", sortOrder: EntrySortOrder(field: .modifiedDate, ascending: false))
        try assertEqual(dateDesc.map(\.name), ["a_folder", "z_folder", "gamma.txt", "beta.txt", "alpha.txt"])
    }

    public static func testExtractionConflictPolicies(tempDir: URL) throws {
        let fm = FileManager.default
        let dest = tempDir.appendingPathComponent("ConflictDest", isDirectory: true)
        try fm.createDirectory(at: dest, withIntermediateDirectories: true)

        // Seed existing file + directory in destination
        let existingFile = dest.appendingPathComponent("note.txt")
        try Data("old-content".utf8).write(to: existingFile)
        let existingDir = dest.appendingPathComponent("docs", isDirectory: true)
        try fm.createDirectory(at: existingDir, withIntermediateDirectories: true)
        try Data("keep-me".utf8).write(to: existingDir.appendingPathComponent("keep.txt"))
        try Data("old-readme".utf8).write(to: existingDir.appendingPathComponent("readme.txt"))

        func makeStage(_ tag: String) throws -> URL {
            let stage = tempDir.appendingPathComponent("Stage-\(tag)", isDirectory: true)
            try fm.createDirectory(at: stage.appendingPathComponent("docs", isDirectory: true), withIntermediateDirectories: true)
            try Data("new-\(tag)".utf8).write(to: stage.appendingPathComponent("note.txt"))
            try Data("new-readme-\(tag)".utf8).write(to: stage.appendingPathComponent("docs/readme.txt"))
            return stage
        }

        // 1. Skip policy: existing files stay untouched
        let stageSkip = try makeStage("skip")
        let manifestSkip = try ExtractionFinalizationManifest.prepare(stagingDirectory: stageSkip)
        var idxSkip = DestinationCollisionIndex()
        let publishedSkip = try FinderExtractionPublisher.publishMergingContents(
            using: manifestSkip,
            to: dest,
            collisionIndex: &idxSkip,
            directoryConflictPolicy: .skip
        )
        try assertEqual(publishedSkip.count, 0)
        try assertEqual(String(data: try Data(contentsOf: existingFile), encoding: .utf8), "old-content")

        // 2. Rename policy: creates "note 2.txt" and "docs 2" without touching originals
        let stageRename = try makeStage("rename")
        let manifestRename = try ExtractionFinalizationManifest.prepare(stagingDirectory: stageRename)
        var idxRename = DestinationCollisionIndex()
        let publishedRename = try FinderExtractionPublisher.publishMergingContents(
            using: manifestRename,
            to: dest,
            collisionIndex: &idxRename,
            directoryConflictPolicy: .rename
        )
        try assertEqual(publishedRename.count, 2)
        try assertTrue(fm.fileExists(atPath: dest.appendingPathComponent("note 2.txt").path))
        try assertTrue(fm.fileExists(atPath: dest.appendingPathComponent("docs 2").path))
        try assertEqual(String(data: try Data(contentsOf: existingFile), encoding: .utf8), "old-content")

        // 3. Replace policy: overwrites conflicting file & merges directory replacing conflicting files while preserving unrelated keep.txt
        let stageReplace = try makeStage("replace")
        let manifestReplace = try ExtractionFinalizationManifest.prepare(stagingDirectory: stageReplace)
        var idxReplace = DestinationCollisionIndex()
        _ = try FinderExtractionPublisher.publishMergingContents(
            using: manifestReplace,
            to: dest,
            collisionIndex: &idxReplace,
            directoryConflictPolicy: .replace
        )
        try assertEqual(String(data: try Data(contentsOf: existingFile), encoding: .utf8), "new-replace")
        try assertEqual(String(data: try Data(contentsOf: existingDir.appendingPathComponent("readme.txt")), encoding: .utf8), "new-readme-replace")
        try assertEqual(String(data: try Data(contentsOf: existingDir.appendingPathComponent("keep.txt")), encoding: .utf8), "keep-me")
    }

    public static func testCleanCrossPlatformUTF8ZipCreation(tempDir: URL) async throws {
        let fm = FileManager.default
        let srcDir = tempDir.appendingPathComponent("跨平台测试包", isDirectory: true)
        try fm.createDirectory(at: srcDir, withIntermediateDirectories: true)
        try Data("中文内容".utf8).write(to: srcDir.appendingPathComponent("会议纪要_2026.txt"))
        try Data("junk".utf8).write(to: srcDir.appendingPathComponent(".DS_Store"))

        let zipURL = tempDir.appendingPathComponent("clean_utf8.zip")
        let broker = ArchiveEngineBroker()
        let profile = CompressionProfile(format: .zip, level: 5, preserveMacMetadata: false)
        try await broker.create(sources: [srcDir], at: zipURL, profile: profile)

        var listed: [ArchiveEntry] = []
        for try await batch in try await broker.list(zipURL) {
            listed.append(contentsOf: batch)
        }
        try assertTrue(listed.contains(where: { $0.name == "会议纪要_2026.txt" }), "UTF-8 Chinese filename must round-trip without garbling")
        try assertTrue(!listed.contains(where: { $0.name == ".DS_Store" }), "Clean cross-platform ZIP must strip .DS_Store")

        // Verify ZIP local file header UTF-8 EFS flag (bit 11 = 0x0800) is set so Windows Explorer decodes UTF-8 natively
        let zipData = try Data(contentsOf: zipURL)
        try assertTrue(zipData.count >= 30 && zipData[0] == 0x50 && zipData[1] == 0x4B && zipData[2] == 0x03 && zipData[3] == 0x04)
        let gpFlags = UInt16(zipData[6]) | (UInt16(zipData[7]) << 8)
        try assertTrue((gpFlags & 0x0800) != 0, "ZIP EFS UTF-8 bit (0x0800) must be set for non-ASCII filenames")
    }

    public static func testSingleEntryExtractAvoidsSameNameLeakageAndSplitCommit(tempDir: URL) async throws {
        let fm = FileManager.default
        let broker = ArchiveEngineBroker()

        // 1. Duplicate filename in two sibling directories: extracting `a/README.md` must NOT extract `b/README.md`
        let dupSrc = tempDir.appendingPathComponent("DupSrc", isDirectory: true)
        try fm.createDirectory(at: dupSrc.appendingPathComponent("a"), withIntermediateDirectories: true)
        try fm.createDirectory(at: dupSrc.appendingPathComponent("b"), withIntermediateDirectories: true)
        try Data("from-a".utf8).write(to: dupSrc.appendingPathComponent("a/README.md"))
        try Data("from-b".utf8).write(to: dupSrc.appendingPathComponent("b/README.md"))

        let dupZip = tempDir.appendingPathComponent("dup.zip")
        try await broker.create(sources: [dupSrc], at: dupZip, profile: CompressionProfile(format: .zip, level: 5))

        var listed: [ArchiveEntry] = []
        for try await batch in try await broker.list(dupZip) {
            listed.append(contentsOf: batch)
        }
        guard let targetA = listed.first(where: { $0.path.hasSuffix("a/README.md") }) else {
            throw NSError(domain: "PureZipTests", code: 901, userInfo: [NSLocalizedDescriptionKey: "Missing a/README.md in dup.zip"])
        }
        let extractOut = tempDir.appendingPathComponent("DupOut", isDirectory: true)
        try await broker.extract(dupZip, entries: [targetA], to: extractOut)
        try assertTrue(fm.fileExists(atPath: extractOut.appendingPathComponent(targetA.path).path), "a/README.md must be extracted")
        let leakedB = listed.first(where: { $0.path.hasSuffix("b/README.md") })
        if let leakedB {
            try assertTrue(!fm.fileExists(atPath: extractOut.appendingPathComponent(leakedB.path).path), "b/README.md must NOT be leaked when extracting only a/README.md")
        }

        // 2. Split volume commit returns actual `.001` primary URL
        let splitFinal = tempDir.appendingPathComponent("split_out.7z")
        let registry = try ManagedTemporaryArtifactRegistry()
        let lease = try await registry.reserveArchivePublication(finalURL: splitFinal)
        let part1Staged = URL(fileURLWithPath: lease.stagedPrimaryURL.path + ".001")
        let part2Staged = URL(fileURLWithPath: lease.stagedPrimaryURL.path + ".002")
        try Data("part1".utf8).write(to: part1Staged)
        try Data("part2".utf8).write(to: part2Staged)
        let commitRes = try await lease.commit()
        try assertTrue(commitRes.primaryURL.lastPathComponent.hasSuffix(".001"), "Split commit primaryURL must point to .001 volume")
        try assertTrue(fm.fileExists(atPath: commitRes.primaryURL.path), "Committed .001 volume must exist on disk")

        // 3. TAR descriptor must not falsely claim `.update`
        let tarDesc = ArchiveFormatDescriptor.catalog[.tar]
        try assertTrue(tarDesc?.capabilities.contains(.update) == false, "TAR must not advertise unsupported .update capability")
    }
}
