import AppKit
import SwiftUI
import Foundation
import UniformTypeIdentifiers
import ArchiveCore
import ArchiveEngines

/// Shared batch extraction coordinator for a single multi-item drag session so dragging N entries
/// invokes the archive engine at most once.
private actor BatchDragExtractionCoordinator {
    private let archiveURL: URL
    private let password: String?
    private let broker: ArchiveEngineBroker
    private let entriesToExtract: [ArchiveEntry]
    private let stagedLocalMap: [String: URL]
    private let stagingFolder: URL
    private var extractionTask: Task<URL, Error>?

    init(
        archiveURL: URL,
        password: String?,
        broker: ArchiveEngineBroker,
        entriesToExtract: [ArchiveEntry],
        stagedLocalMap: [String: URL] = [:],
        stagingFolder: URL
    ) {
        self.archiveURL = archiveURL
        self.password = password
        self.broker = broker
        self.entriesToExtract = entriesToExtract
        self.stagedLocalMap = stagedLocalMap
        self.stagingFolder = stagingFolder
    }

    func extractedURL(for entry: ArchiveEntry) async throws -> URL {
        if let localURL = stagedLocalMap[entry.id], FileManager.default.fileExists(atPath: localURL.path) {
            return localURL
        }
        let task: Task<URL, Error>
        if let existing = extractionTask {
            task = existing
        } else {
            let folder = stagingFolder
            let url = archiveURL
            let pw = password
            let br = broker
            let items = entriesToExtract
            let created = Task.detached(priority: .userInitiated) { () throws -> URL in
                try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                try await br.extract(url, entries: items, to: folder, password: pw)
                return folder
            }
            extractionTask = created
            task = created
        }

        let folder = try await task.value
        let fm = FileManager.default
        var targetURL = folder.appendingPathComponent(entry.path)
        if !fm.fileExists(atPath: targetURL.path) {
            let stripped = entry.path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
            let alt = folder.appendingPathComponent(stripped)
            if fm.fileExists(atPath: alt.path) {
                targetURL = alt
            } else {
                let nameNFC = entry.name.precomposedStringWithCanonicalMapping
                if let enumerator = fm.enumerator(at: folder, includingPropertiesForKeys: nil) {
                    while let item = enumerator.nextObject() {
                        if let obj = item as? URL, obj.lastPathComponent.precomposedStringWithCanonicalMapping == nameNFC {
                            targetURL = obj
                            break
                        }
                    }
                }
            }
        }
        guard fm.fileExists(atPath: targetURL.path) else {
            throw ArchiveEngineError.io("未能提取拖拽文件: \(entry.name)")
        }
        return targetURL
    }
}

private final class ArchiveEntryFilePromiseDelegate: NSObject, NSFilePromiseProviderDelegate, @unchecked Sendable {
    private let entry: ArchiveEntry
    private let coordinator: BatchDragExtractionCoordinator
    private let queue: OperationQueue

    init(entry: ArchiveEntry, coordinator: BatchDragExtractionCoordinator, queue: OperationQueue) {
        self.entry = entry
        self.coordinator = coordinator
        self.queue = queue
    }

    func filePromiseProvider(_ filePromiseProvider: NSFilePromiseProvider, fileNameForType fileType: String) -> String {
        entry.name
    }

    func operationQueue(for filePromiseProvider: NSFilePromiseProvider) -> OperationQueue {
        queue
    }

    func filePromiseProvider(
        _ filePromiseProvider: NSFilePromiseProvider,
        writePromiseTo url: URL,
        completionHandler: @escaping (Error?) -> Void
    ) {
        let entry = self.entry
        let coordinator = self.coordinator
        Task.detached(priority: .userInitiated) {
            do {
                let extractedURL = try await coordinator.extractedURL(for: entry)
                let fm = FileManager.default
                if fm.fileExists(atPath: url.path) {
                    try fm.removeItem(at: url)
                }
                try fm.copyItem(at: extractedURL, to: url)
                completionHandler(nil)
            } catch {
                completionHandler(error)
            }
        }
    }
}

/// Coordinates dragging one or multiple archive entries directly out of PureZip into Finder, Desktop, or other apps
/// using non-blocking file representation promises.
@MainActor
public final class ArchiveDragExportManager {
    public static let shared = ArchiveDragExportManager()

    private let cacheDirectory: URL
    private let promiseQueue: OperationQueue
    private var activePromiseDelegates: [ArchiveEntryFilePromiseDelegate] = []

    private init() {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("PureZipDragStaging", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        self.cacheDirectory = dir

        let q = OperationQueue()
        q.name = "com.minato.purezip.drag-promises"
        q.qualityOfService = .userInitiated
        q.maxConcurrentOperationCount = 4
        self.promiseQueue = q
    }

    public static func fileTypeIdentifier(for entry: ArchiveEntry) -> String {
        let ext = (entry.name as NSString).pathExtension.lowercased()
        if entry.type == .directory {
            return ext == "app" ? UTType.application.identifier : UTType.folder.identifier
        }
        if let ut = UTType(filenameExtension: ext) {
            return ut.identifier
        }
        return UTType.data.identifier
    }

    public static func dragIcon(for entry: ArchiveEntry) -> NSImage {
        let icon: NSImage
        if entry.type == .directory {
            icon = NSWorkspace.shared.icon(for: entry.name.hasSuffix(".app") ? .application : .folder)
        } else {
            let ext = (entry.name as NSString).pathExtension.lowercased()
            icon = NSWorkspace.shared.icon(for: UTType(filenameExtension: ext) ?? .data)
        }
        icon.size = NSSize(width: 32, height: 32)
        return icon
    }

    /// Creates multi-item `NSDraggingItem` instances backed by `NSFilePromiseProvider` and a single shared extraction batch.
    public func makeDraggingItems(
        for entries: [ArchiveEntry],
        session: ArchiveBrowsingSession,
        originPoint: NSPoint
    ) -> [NSDraggingItem] {
        guard !entries.isEmpty, let archiveURL = session.currentArchiveURL else { return [] }

        // Gather all entries (resolving staged unsaved additions directly from disk, and unwinding unsaved renames)
        var expanded: [ArchiveEntry] = []
        var stagedMap: [String: URL] = [:]
        var seenIDs = Set<String>()
        for entry in entries {
            if let localURL = session.stagedLocalURL(for: entry) {
                stagedMap[entry.id] = localURL
                continue
            }
            let diskEntry = session.sourceEntryOnDisk(for: entry)
            if diskEntry.type == .directory {
                let desc = (try? session.entryIndex?.descendants(of: entry.path)) ?? [diskEntry]
                for item in desc {
                    let resolvedItem = session.sourceEntryOnDisk(for: item)
                    if seenIDs.insert(resolvedItem.id).inserted {
                        expanded.append(resolvedItem)
                    }
                }
            } else if seenIDs.insert(diskEntry.id).inserted {
                expanded.append(diskEntry)
            }
        }

        let stagingFolder = cacheDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        let coordinator = BatchDragExtractionCoordinator(
            archiveURL: archiveURL,
            password: session.currentArchivePassword,
            broker: session.broker,
            entriesToExtract: expanded,
            stagedLocalMap: stagedMap,
            stagingFolder: stagingFolder
        )

        var newDelegates: [ArchiveEntryFilePromiseDelegate] = []
        var draggingItems: [NSDraggingItem] = []

        for (idx, entry) in entries.enumerated() {
            let fileType = Self.fileTypeIdentifier(for: entry)
            let delegate = ArchiveEntryFilePromiseDelegate(entry: entry, coordinator: coordinator, queue: promiseQueue)
            newDelegates.append(delegate)

            let provider = NSFilePromiseProvider(fileType: fileType, delegate: delegate)
            let dragItem = NSDraggingItem(pasteboardWriter: provider)
            let icon = Self.dragIcon(for: entry)
            let offset = CGFloat(min(idx, 4)) * 3.0
            let frame = NSRect(
                x: originPoint.x - 16 + offset,
                y: originPoint.y - 16 - offset,
                width: 32,
                height: 32
            )
            dragItem.setDraggingFrame(frame, contents: icon)
            draggingItems.append(dragItem)
        }

        // Retain delegates for the active drag session (capped to keep memory bounded)
        if activePromiseDelegates.count > 64 {
            activePromiseDelegates.removeFirst(activePromiseDelegates.count - 32)
        }
        activePromiseDelegates.append(contentsOf: newDelegates)
        return draggingItems
    }

    /// Creates a single `NSItemProvider` configured with file representations for drops to Finder/Desktop.
    public func itemProvider(for entry: ArchiveEntry, session: ArchiveBrowsingSession) -> NSItemProvider {
        let provider = NSItemProvider()
        let filename = entry.name
        provider.suggestedName = filename

        guard let archiveURL = session.currentArchiveURL else {
            return provider
        }

        let typeIdentifier = Self.fileTypeIdentifier(for: entry)
        let stagingFolder = cacheDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        var stagedMap: [String: URL] = [:]
        let descendants: [ArchiveEntry]
        if let localURL = session.stagedLocalURL(for: entry) {
            stagedMap[entry.id] = localURL
            descendants = []
        } else {
            let diskEntry = session.sourceEntryOnDisk(for: entry)
            let isDirectory = diskEntry.type == .directory
            descendants = isDirectory ? ((try? session.entryIndex?.descendants(of: entry.path))?.map { session.sourceEntryOnDisk(for: $0) } ?? [diskEntry]) : [diskEntry]
        }
        let coordinator = BatchDragExtractionCoordinator(
            archiveURL: archiveURL,
            password: session.currentArchivePassword,
            broker: session.broker,
            entriesToExtract: descendants,
            stagedLocalMap: stagedMap,
            stagingFolder: stagingFolder
        )

        provider.registerFileRepresentation(
            forTypeIdentifier: typeIdentifier,
            fileOptions: [],
            visibility: .all
        ) { completionHandler in
            Task.detached(priority: .userInitiated) {
                do {
                    let url = try await coordinator.extractedURL(for: entry)
                    completionHandler(url, false, nil)
                } catch {
                    completionHandler(nil, false, error)
                }
            }
            return Progress(totalUnitCount: max(1, entry.uncompressedSize))
        }

        if typeIdentifier != UTType.data.identifier {
            provider.registerFileRepresentation(
                forTypeIdentifier: UTType.data.identifier,
                fileOptions: [],
                visibility: .all
            ) { completionHandler in
                Task.detached(priority: .userInitiated) {
                    do {
                        let url = try await coordinator.extractedURL(for: entry)
                        completionHandler(url, false, nil)
                    } catch {
                        completionHandler(nil, false, error)
                    }
                }
                return Progress(totalUnitCount: max(1, entry.uncompressedSize))
            }
        }

        return provider
    }
}

// MARK: - Native AppKit Click / Multi-Select / Multi-File Drag Overlay

/// Transparent AppKit overlay that handles Finder-exact click (`⌘`/`⇧` multi-select), double-click,
/// and multi-file `NSFilePromiseProvider` drag-out without interfering with SwiftUI `.contextMenu`, `.onHover`, or scrolling.
public struct ArchiveEntryInteractionOverlay: NSViewRepresentable {
    let entry: ArchiveEntry
    let session: ArchiveBrowsingSession

    public init(entry: ArchiveEntry, session: ArchiveBrowsingSession) {
        self.entry = entry
        self.session = session
    }

    public func makeNSView(context: Context) -> ArchiveEntryDragHostView {
        let view = ArchiveEntryDragHostView()
        view.entry = entry
        view.session = session
        return view
    }

    public func updateNSView(_ nsView: ArchiveEntryDragHostView, context: Context) {
        nsView.entry = entry
        nsView.session = session
    }
}

public final class ArchiveEntryDragHostView: NSView, NSDraggingSource {
    var entry: ArchiveEntry?
    weak var session: ArchiveBrowsingSession?

    override public func acceptsFirstMouse(for event: NSEvent?) -> Bool {
        true
    }

    override public func hitTest(_ point: NSPoint) -> NSView? {
        guard bounds.contains(point) else { return nil }
        // Only intercept plain left-mouse-down; let right-click, Ctrl+click, hover, and scroll pass directly to SwiftUI.
        if let event = NSApp.currentEvent,
           event.type == .leftMouseDown,
           !event.modifierFlags.contains(.control) {
            return self
        }
        return nil
    }

    override public func mouseDown(with event: NSEvent) {
        guard let entry, let session else {
            super.mouseDown(with: event)
            return
        }

        if event.clickCount >= 2 {
            session.handleDoubleClick(on: entry)
            return
        }

        let modifiers = event.modifierFlags
        let isPlainClick = !modifiers.contains(.command) && !modifiers.contains(.shift)
        let alreadyPartOfMultiSelection = isPlainClick
            && session.selectedEntryIDs.count > 1
            && session.selectedEntryIDs.contains(entry.id)

        // Finder behavior: if clicking an item already in a multi-selection, defer collapsing until mouseUp
        // so the user can drag all selected items together.
        if !alreadyPartOfMultiSelection {
            session.handleEntryClick(entry, modifiers: modifiers)
        }

        let startLocation = event.locationInWindow
        var didStartDrag = false

        while let nextEvent = window?.nextEvent(matching: [.leftMouseDragged, .leftMouseUp]) {
            if nextEvent.type == .leftMouseUp {
                break
            }
            let current = nextEvent.locationInWindow
            let dx = current.x - startLocation.x
            let dy = current.y - startLocation.y
            if hypot(dx, dy) >= 4.0 {
                didStartDrag = true
                let entriesToDrag = session.entriesForAction(triggeredOn: entry)
                let localOrigin = convert(startLocation, from: nil)
                let items = ArchiveDragExportManager.shared.makeDraggingItems(
                    for: entriesToDrag,
                    session: session,
                    originPoint: localOrigin
                )
                if !items.isEmpty {
                    let dragSession = beginDraggingSession(with: items, event: event, source: self)
                    dragSession.draggingFormation = .pile
                }
                break
            }
        }

        if !didStartDrag && alreadyPartOfMultiSelection {
            session.selectEntry(entry)
        }
    }

    public func draggingSession(_ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext) -> NSDragOperation {
        context == .outsideApplication ? .copy : [.copy, .move]
    }
}
