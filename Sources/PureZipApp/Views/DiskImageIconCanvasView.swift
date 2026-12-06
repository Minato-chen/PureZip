import AppKit
import SwiftUI
import QuickLook
import UniformTypeIdentifiers
import ArchiveCore
import ArchiveEngines
import PureZipFinderSupport


// MARK: - DMG 拖拽安装画布视图 (Disk Image Icon Canvas View)

public struct DiskImageIconCanvasView: View {
    @ObservedObject var session: ArchiveBrowsingSession
    @Environment(\.colorScheme) private var colorScheme
    @State private var isTargeted: Bool = false
    @State private var isInstalling: Bool = false
    @State private var isMounterHovered: Bool = false

    private var appEntry: ArchiveEntry? {
        session.diskImagePresentation?.applicationBundleEntries.first
    }

    private var appIcon: NSImage {
        if let custom = session.dmgAppIcon {
            return custom
        }
        let icon = NSWorkspace.shared.icon(for: .applicationBundle)
        icon.size = NSSize(width: 96, height: 96)
        return icon
    }

    private var applicationsIcon: NSImage {
        let icon = NSWorkspace.shared.icon(forFile: "/Applications")
        icon.size = NSSize(width: 96, height: 96)
        return icon
    }

    public var body: some View {
        VStack(spacing: 0) {
            Text("拖移应用至“应用程序”文件夹完成安装")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(.secondary)
                .padding(.top, 14)
                .padding(.bottom, 6)

            Spacer(minLength: 8)

            if let app = appEntry {
                // Interactive Drag & Drop Canvas
                HStack(spacing: 36) {
                    // 1. Source App Icon (Draggable)
                    VStack(spacing: 8) {
                        Image(nsImage: appIcon)
                            .resizable()
                            .frame(width: 84, height: 84)
                            .shadow(color: Color.black.opacity(colorScheme == .dark ? 0.40 : 0.18), radius: 10, y: 5)
                            .overlay(
                                RoundedRectangle(cornerRadius: 18)
                                    .stroke(colorScheme == .dark ? Color.white.opacity(0.15) : Color.black.opacity(0.08), lineWidth: 1)
                            )
                            .onDrag {
                                ArchiveDragExportManager.shared.itemProvider(for: app, session: session)
                            }

                        Text(app.name)
                            .font(.system(size: 14, weight: .bold))
                            .foregroundStyle(.primary)
                            .lineLimit(1)

                        Text("可拖动")
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2.5)
                            .background(
                                RoundedRectangle(cornerRadius: 4.5)
                                    .fill(colorScheme == .dark ? Color.white.opacity(0.12) : Color.black.opacity(0.06))
                            )
                    }
                    .frame(width: 120)

                    // 2. Center Directional Installation Arrow
                    VStack(spacing: 6) {
                        Image(systemName: "arrow.right.circle.fill")
                            .font(.system(size: 32, weight: .bold))
                            .foregroundStyle(
                                LinearGradient(
                                    colors: [Color(red: 0.40, green: 0.55, blue: 1.0), Color(red: 0.65, green: 0.35, blue: 0.95)],
                                    startPoint: .leading,
                                    endPoint: .trailing
                                )
                            )
                            .shadow(color: Color(red: 0.40, green: 0.55, blue: 1.0).opacity(0.4), radius: 8)

                        Text("拖入安装")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(.secondary)
                    }

                    // 3. Drop Target: Applications Folder
                    VStack(spacing: 8) {
                        ZStack {
                            RoundedRectangle(cornerRadius: 18)
                                .fill(
                                    isTargeted
                                        ? Color.blue.opacity(0.25)
                                        : (colorScheme == .dark ? Color.white.opacity(0.08) : Color.black.opacity(0.05))
                                )
                                .frame(width: 96, height: 96)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 18)
                                        .stroke(
                                            isTargeted
                                                ? Color.blue
                                                : (colorScheme == .dark ? Color.white.opacity(0.16) : Color.black.opacity(0.10)),
                                            lineWidth: isTargeted ? 2 : 1
                                        )
                                )
                                .scaleEffect(isTargeted ? 1.08 : 1.0)
                                .animation(.spring(response: 0.25, dampingFraction: 0.7), value: isTargeted)

                            Image(nsImage: applicationsIcon)
                                .resizable()
                                .frame(width: 80, height: 80)
                                .shadow(
                                    color: isTargeted ? Color.blue.opacity(0.6) : Color.black.opacity(colorScheme == .dark ? 0.35 : 0.16),
                                    radius: 10,
                                    y: 5
                                )
                        }

                        Text("Applications")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundStyle(isTargeted ? Color.blue : .primary)
                            .lineLimit(1)

                        Text("释放至此")
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(isTargeted ? Color.blue : .secondary)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2.5)
                            .background(
                                RoundedRectangle(cornerRadius: 4.5)
                                    .fill(
                                        isTargeted
                                            ? Color.blue.opacity(0.2)
                                            : (colorScheme == .dark ? Color.white.opacity(0.12) : Color.black.opacity(0.06))
                                    )
                            )
                    }
                    .frame(width: 120)
                    .contentShape(Rectangle())
                    .onDrop(of: [.plainText, .text, .item, .data, .fileURL], isTargeted: $isTargeted) { _ in
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                            triggerInstall(app)
                        }
                        return true
                    }
                }
                .padding(.vertical, 20)
            } else {
                Text("此磁盘映像中未检测到应用程序包")
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
            }

            Spacer(minLength: 8)
        }
        .frame(minWidth: 340, maxWidth: .infinity, minHeight: 220, maxHeight: .infinity)
        .background(
            (colorScheme == .dark ? Color(white: 0.12) : Color(white: 0.97)).opacity(0.20)
        )
        .overlay(
            Button("") {
                Task { await session.reloadArchiveInPlace() }
            }
            .keyboardShortcut("r", modifiers: .command)
            .opacity(0)
            .allowsHitTesting(false)
        )
    }

    private func triggerInstall(_ app: ArchiveEntry) {
        guard !isInstalling else { return }
        isInstalling = true
        Task { @MainActor in
            defer { isInstalling = false }
            do {
                let msg = try await PureActionsRouter.execute(action: .installApplication, for: app, session: session)
                session.statusMessage = msg
            } catch {
                session.statusMessage = "安装失败: \(error.localizedDescription)"
            }
        }
    }
}

