import AppKit
import SwiftUI
import QuickLook
import UniformTypeIdentifiers
import ArchiveCore
import ArchiveEngines
import PureZipFinderSupport


// MARK: - 1. Screen 1: 起航工作台 / 欢迎首页 (Pure Desk Main)

public struct PureZipWelcomeView: View {
    @ObservedObject var session: ArchiveBrowsingSession
    @Environment(\.colorScheme) private var colorScheme

    public var body: some View {
        VStack(spacing: 0) {
            // Minimal trailing window controls (no redundant app title)
            HStack(spacing: 8) {
                Spacer()

                HStack(spacing: 4) {
                    Button {
                        session.isPinnedOnTop.toggle()
                    } label: {
                        Image(systemName: session.isPinnedOnTop ? "pin.fill" : "pin")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(session.isPinnedOnTop ? Color.accentColor : .secondary)
                            .frame(width: 26, height: 26)
                            .background(
                                RoundedRectangle(cornerRadius: 6, style: .continuous)
                                    .fill(session.isPinnedOnTop ? Color.accentColor.opacity(0.14) : Color.clear)
                            )
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .focusEffectDisabled()
                    .help(session.isPinnedOnTop ? "取消窗口置顶" : "置顶当前窗口")

                    Button {
                        session.openSettings(tab: .general)
                    } label: {
                        Image(systemName: "gearshape")
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(.secondary)
                            .frame(width: 26, height: 26)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .focusEffectDisabled()
                    .keyboardShortcut(",", modifiers: .command)
                    .help(L10n.t("偏好设置 (⌘,)"))
                }
            }
            .padding(.horizontal, 14)
            .frame(height: 36)

            // Clean single-column native welcome surface (no recent archives list)
            VStack(spacing: 18) {
                Spacer(minLength: 10)

                PureZipLogoSymbolView(size: 64)

                Text("欢迎使用 PureZip")
                    .font(.system(size: 20, weight: .bold))
                    .foregroundStyle(.primary)

                VStack(spacing: 8) {
                    Image(systemName: "tray.and.arrow.down")
                        .font(.system(size: 26, weight: .light))
                        .foregroundStyle(.secondary)
                    Text("拖入压缩包浏览，或拖入文件打包")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 24)
                .background(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(colorScheme == .dark ? Color.white.opacity(0.03) : Color.black.opacity(0.025))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(
                            Color(NSColor.separatorColor).opacity(0.75),
                            style: StrokeStyle(lineWidth: 1, dash: [5, 4])
                        )
                )

                HStack(spacing: 10) {
                    Button {
                        promptOpenArchive()
                    } label: {
                        Text(L10n.t("打开压缩包"))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 3)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.large)

                    Button {
                        promptCreateArchive()
                    } label: {
                        Text(L10n.t("创建压缩包"))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 3)
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                }

                Spacer(minLength: 12)
            }
            .padding(.horizontal, 32)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(colorScheme == .dark ? Color(NSColor.windowBackgroundColor) : Color(NSColor.textBackgroundColor))
        .frame(minWidth: 380, maxWidth: .infinity, minHeight: 380, maxHeight: .infinity)
    }

    private func promptOpenArchive() {
        NSApp.activate(ignoringOtherApps: true)
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = true
        panel.message = "选择要浏览或解压的归档文件"
        if panel.runModal() == .OK, !panel.urls.isEmpty {
            let selectedURLs = panel.urls
            let deduped = ArchiveVolumeFamily.deduplicatedPrimaryArchives(from: selectedURLs)
            if deduped.count == 1, let single = deduped.first {
                Task { await session.openArchive(at: single) }
            } else if deduped.count > 1 {
                Task {
                    BatchExtractionManager.shared.startBatch(urls: deduped)
                    if let first = deduped.first {
                        await session.openArchive(at: first)
                    }
                }
            } else if let first = selectedURLs.first {
                Task { await session.openArchive(at: first) }
            }
        }
    }

    private func promptCreateArchive() {
        NSApp.activate(ignoringOtherApps: true)
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = true
        panel.prompt = "选择要打包的文件或文件夹"
        if panel.runModal() == .OK, !panel.urls.isEmpty {
            session.creationSources = panel.urls
        }
    }
}

