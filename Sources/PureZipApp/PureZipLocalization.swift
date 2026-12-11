//
//  PureZipLocalization.swift
//  PureZip
//
//  Dynamic localization manager supporting System, Simplified Chinese, and English.
//

import Foundation
import AppKit
import SwiftUI
import ArchiveCore

@MainActor
public final class PureZipLocalization: ObservableObject {
    public static let shared = PureZipLocalization()

    @Published public var currentLanguage: String {
        didSet {
            PureZipPreferences.shared.appLanguage = currentLanguage
        }
    }

    private init() {
        self.currentLanguage = PureZipPreferences.shared.appLanguage
    }

    public var isEnglish: Bool {
        if currentLanguage == "en" { return true }
        if currentLanguage == "zh-Hans" { return false }
        // System default: check primary preferred language
        if let first = Locale.preferredLanguages.first {
            return first.hasPrefix("en")
        }
        return false
    }

    public func setLanguage(_ lang: String) {
        currentLanguage = lang
        objectWillChange.send()
    }

    public func localized(_ key: String) -> String {
        guard isEnglish else {
            return key
        }
        return Self.englishDictionary[key] ?? key
    }

    public static func t(_ key: String) -> String {
        PureZipLocalization.shared.localized(key)
    }

    public static func restartApplication() {
        let appURL = Bundle.main.bundleURL
        let config = NSWorkspace.OpenConfiguration()
        config.createsNewApplicationInstance = true
        NSWorkspace.shared.openApplication(at: appURL, configuration: config) { _, _ in
            DispatchQueue.main.async {
                NSApp.terminate(nil)
            }
        }
    }

    // MARK: - English Translation Catalog
    private static let englishDictionary: [String: String] = [
        // Core Product Concepts
        "主界面": "Home",
        "迷你工作区": "Mini Workspace",
        "完整工作区": "Full Workspace",
        "菜单暂存台": "Menu Bar Shelf",
        "快捷动作": "Quick Actions",
        "访达右键菜单": "Finder Context Menu",

        // Settings Tabs & General
        "PureZip 设置": "PureZip Settings",
        "通用": "General",
        "压缩与解压": "Archive",
        "浏览与操作": "Browsing",
        "扩展与关联": "Extensions",
        "关于": "About",
        "启动与暂存台": "Startup & Shelf",
        "外观与语言": "Appearance & Language",
        "维护": "Maintenance",
        "开机自动启动 PureZip": "Launch PureZip at Login",
        "登录 Mac 后在后台静默待命，随时响应访达右键菜单与菜单暂存台。": "Starts silently on login to handle Finder Context Menu and Menu Bar Shelf.",
        "启用菜单暂存台": "Enable Menu Bar Shelf",
        "在右上角菜单栏常驻图标，随时拖入暂存、中转或一键打包。": "Keep an icon in the menu bar to drop, stage, and package files anytime.",
        "外观": "Appearance",
        "浅色": "Light",
        "深色": "Dark",
        "自动": "Auto",
        "程序坞（Dock）图标": "Dock Icon",
        "始终隐藏（默认）": "Always Hidden (Default)",
        "仅在有窗口时显示": "Show When Windows Open",
        "始终显示": "Always Show",
        "应用语言": "App Language",
        "跟随系统": "System Default",
        "提示：重启应用以完全应用新语言": "Tip: Restart PureZip to apply the new language everywhere",
        "可清理的临时文件": "Cleanable Temporary Files",
        "清理": "Clean",
        "恢复所有设置": "Reset All Settings",
        "将所有偏好恢复为出厂默认值": "Restore all preferences to factory defaults",
        "恢复默认值": "Reset to Defaults",

        // Archive Tab (Compression & Extraction)
        "默认压缩": "Default Compression",
        "默认解压": "Default Extraction",
        "恢复默认": "Reset Defaults",
        "默认格式": "Default Format",
        "ZIP 默认采用 UTF-8 跨平台规范，Windows 与 macOS 均不乱码": "ZIP uses cross-platform UTF-8 by default so filenames never garble on Windows or macOS",
        "压缩强度": "Compression Level",
        "极速仅存储，适合照片、视频等已压缩文件": "Store only (fastest), ideal for photos, videos, and already compressed files",
        "标准均衡压缩，兼顾速度与体积（推荐）": "Balanced compression for speed and size (Recommended)",
        "极限压缩比，体积最小但耗时较长": "Maximum compression ratio for smallest size (slower)",
        "仅存储": "Store",
        "标准": "Standard",
        "极限": "Maximum",
        "ZIP 保留 macOS 元数据": "Preserve macOS Metadata in ZIP",
        "关闭时自动清理 .DS_Store 与 __MACOSX（推荐）": "Strips .DS_Store and __MACOSX when off (Recommended)",
        "同名文件冲突处理": "File Conflict Policy",
        "目标位置已存在同名文件或文件夹时的处理方式": "How to handle existing files or folders at the destination",
        "自动重命名（默认）": "Auto-Rename (Default)",
        "每次询问": "Ask Every Time",
        "覆盖替换": "Replace Existing",
        "跳过已存在": "Skip Existing",
        "双击压缩包直接解压": "Extract Immediately on Double-Click",
        "单文件/单文件夹直接释放，多文件解压到同名文件夹；右键可选浏览归档": "Single item extracts directly; multiple items wrap into a named folder. Use Finder menu to browse.",
        "全部解压后处理原压缩包": "After Extracting All",
        "每次均询问": "Always Ask",
        "保留压缩包": "Keep Archive",
        "移入废纸篓": "Move to Trash",
        "全部解压后自动关闭窗口": "Close Window After Extracting All",
        "自动过滤系统垃圾与安装辅助文件": "Filter System & DMG Auxiliary Files",
        "自动清理 __MACOSX、.DS_Store 与 DMG 隐藏布局文件": "Automatically skip __MACOSX, .DS_Store, and hidden DMG layout files",

        // Browsing & Actions Tab
        "浏览与预览": "Browsing & Preview",
        "默认打开方式": "Default Workspace Mode",
        "双击压缩包时优先以迷你工作区或完整工作区打开": "Choose whether opening an archive starts in Mini Workspace or Full Workspace",
        "默认浏览视图": "Default View Mode",
        "图标": "Icons",
        "列表": "List",
        "分栏": "Columns",
        "悬停预览": "Hover Preview",
        "悬停预览：已开启（点击关闭）": "Hover Preview: On (Click to disable)",
        "悬停预览：已关闭（点击开启）": "Hover Preview: Off (Click to enable)",
        "鼠标停留 1 秒快速预览图片、文档与视频封面": "Hover for 1 second to preview images, documents, and video thumbnails",
        "预览音视频时自动静音播放": "Auto-Play Audio & Video Muted",
        "关闭后选中视频/音频时仅显示封面，点击后手动播放": "When off, selecting media shows its cover until you click play",
        "编辑与快捷动作": "Editing & Quick Actions",
        "允许在迷你工作区中修改归档": "Allow Editing in Mini Workspace",
        "开启后支持拖入添加、重命名和删除并自动保存；关闭时保持只读": "Allows adding, renaming, and deleting with auto-save; stays read-only when off",
        "关闭窗口时存在未保存修改": "On Close with Unsaved Changes",
        "自动保存并退出": "Auto-Save and Close",
        "放弃修改": "Discard Changes",
        "快捷安装应用时移除隔离标记": "Remove Quarantine on Quick Install",
        "通过快捷动作安装 DMG/归档内应用时自动清理下载来源标记，减少重复安全提示": "Strips download quarantine attribute during Quick Action app install to reduce prompts",
        "一键打包默认格式": "Default Package Format",
        "打包或拖出后自动清空": "Auto-Clear After Packaging or Drag-Out",
        "文件打包完成或拖出至其他应用后自动从菜单暂存台移除": "Automatically remove staged items from Menu Bar Shelf after packaging or drag-out",

        // Extensions, Menu Bar Shelf & Quick Actions
        "访达（Finder）右键扩展": "Finder Context Menu Extension",
        "在访达中显示 PureZip 右键菜单": "Show PureZip in Finder Context Menu",
        "提供一键压缩、解压到同名文件夹等快捷动作。": "Provides quick compress and extract actions directly in Finder.",
        "格式关联": "File Associations",
        "菜单暂存台（左键打开，右键显示菜单）": "Menu Bar Shelf (Left-click to open, Right-click for menu)",
        "打开主界面": "Open Home",
        "点击打开主界面": "Click to open Home",
        "打开菜单暂存台": "Open Menu Bar Shelf",
        "偏好设置...": "Settings...",
        "偏好设置 (⌘,)": "Settings (⌘,)",
        "关于 PureZip": "About PureZip",
        "退出 PureZip": "Quit PureZip",
        "取消固定": "Unpin",
        "固定菜单暂存台": "Pin Menu Bar Shelf",
        "菜单暂存台偏好设置...": "Menu Bar Shelf Settings...",
        "关闭": "Close",
        "松手添加至菜单暂存台": "Drop to Add to Menu Bar Shelf",
        "可从访达拖入文件，或点击添加": "Drop files from Finder or click to add",
        "在访达中显示": "Reveal in Finder",
        "从菜单暂存台移出": "Remove from Menu Bar Shelf",
        "清空": "Clear",
        "打包": "Package",
        "清空菜单暂存台": "Clear Menu Bar Shelf",
        "添加至菜单暂存台": "Add to Menu Bar Shelf",
        "菜单暂存台中未检测到支持的压缩包": "No supported archives found in Menu Bar Shelf",
        "切换完整工作区 / 迷你工作区": "Switch Full / Mini Workspace",
        "切换至迷你工作区": "Switch to Mini Workspace",
        "切换至完整工作区": "Switch to Full Workspace",
        "取消窗口置顶": "Unpin Window",
        "置顶迷你工作区": "Pin Mini Workspace",
        "还原迷你工作区尺寸": "Restore Mini Workspace Size",
        "扩大迷你工作区尺寸": "Expand Mini Workspace Size",

        // Quick Actions Labels
        "安装应用": "Install App",
        "直接安装至 /Applications 目录并就绪": "Install directly to /Applications",
        "运行安装器": "Run Installer",
        "由系统安装器打开此软件包": "Open package with macOS Installer",
        "继续深入浏览": "Browse Inside",
        "免解压直接展开嵌套归档": "Inspect nested archive without extracting",
        "拷贝图片": "Copy Image",
        "提取并将图片放入剪贴板": "Extract and copy image to clipboard",
        "拷贝文本内容": "Copy Text",
        "提取全文并拷贝到剪贴板": "Extract and copy text to clipboard",
        "解压此文件夹": "Extract Folder",
        "解压选中项": "Extract Selection",
        "输出至归档所在同级目录": "Extract next to the archive",

        // About & Common Buttons
        "检查更新": "Check for Updates",
        "开源许可证": "Open Source Licenses",
        "访问 GitHub 仓库": "Visit GitHub Repository",
        "提交反馈与建议": "Submit Feedback & Issues",
        "轻量 · 极速 · 优雅的 macOS 原生全能归档管理工具": "Lightweight, ultra-fast and elegant native macOS archive manager",
        "打开压缩包": "Open Archive",
        "创建压缩包": "Create Archive",
        "完成": "Done",
        "取消": "Cancel",
        "确定": "OK",
        "立即重启": "Restart Now"
    ]
}

public typealias L10n = PureZipLocalization
