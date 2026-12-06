# PureZip

macOS 原生压缩包管理工具，基于 SwiftUI、AppKit 与内置 `7zz` 构建，无第三方 Swift 依赖。支持免解压浏览、按需拖出文件、旧版编码防乱码解压以及跨平台打包。

系统要求：**macOS 14.0+**（Releases 预编译 DMG 目前仅提供 Apple Silicon `arm64`，Intel 机型可从源码自行编译）。

## 下载安装

前往 [Releases](https://github.com/Minato-chen/PureZip/releases/latest) 下载最新的 `PureZip-x.x.x-arm64.dmg`，将 `PureZip.app` 拖入「应用程序」文件夹即可。

由于个人开源项目暂未做 Apple 开发者公证，首次打开若提示无法验证开发者，可在「系统设置 → 隐私与安全性」中选择「仍要打开」，或在终端执行：

```bash
xattr -dr com.apple.quarantine /Applications/PureZip.app
```

## 主要功能

- **迷你工作区 / 完整工作区**：双击压缩包默认以轻量小窗（迷你工作区）打开，适合快看、快拖或一键解压；文件较多时可一键切换至完整工作区，支持图标 / 列表 / 分栏三种视图、按名称/大小/修改时间排序、访达式多选（`⌘` / `⇧` / `⌘A`）与批量拖出。
- **免解压预览**：支持图片、PDF、文本与代码、音视频、常见 3D 模型（`.glb` / `.gltf` / `.usdz` / `.obj`）预览，支持空格键 Quick Look、悬停预览以及嵌套压缩包直接钻入查看。
- **跨平台打包与旧包防乱码**：
  - 创建 ZIP 默认使用 UTF-8 编码并自动过滤 `.DS_Store` / `__MACOSX`，支持 ZIP / 7Z / TAR.GZ、密码加密与分卷。
  - 针对旧版 Windows 非 UTF-8 压缩包，内置 GBK / GB18030 / Shift-JIS 编码识别与回退解压路径，避免中文/日文文件名乱码或 APFS 非法字节报错。
  - 解压自动避免单顶层目录二次嵌套，支持同名文件冲突策略（自动重命名 / 每次询问 / 覆盖替换 / 跳过已存在）与路径穿越校验。
- **菜单暂存台**：常驻顶部菜单栏，可随时拖入文件暂存、中转或一键打包。
- **快捷动作与 DMG 视图**：自动识别包内的 `.app`、`.pkg`、嵌套归档、图片与文本，提供一键安装、拷贝至剪贴板等操作；打开 `.dmg` 时自动展示拖拽安装画布。
- **系统集成**：自带访达右键菜单扩展、Quick Look 预览扩展、中英文界面切换与应用内更新检查，另附命令行工具 `purezip-cli`。

## 支持的格式

| 类型 | 常见扩展名 | 支持操作 |
| :--- | :--- | :--- |
| ZIP / 7-Zip | `.zip`, `.7z` | 浏览、解压、创建、增删改、密码加密、分卷 |
| TAR 归档 | `.tar`, `.tar.gz`, `.tgz` | 浏览、解压、创建 |
| 只读归档与分卷 | `.rar`, `.gz`, `.bz2`, `.xz`, `.lzma`, `.cab`, `.iso`, `.001`, `.z01` 等 | 浏览、解压、密码解密、分卷识别 |
| 磁盘映像 | `.dmg` | 内容浏览、应用快捷安装画布、系统挂载 |

## 从源码构建

需要 macOS 14.0+ 与 Xcode 15+；本地打包 `PureZip.app` 会顺带打包 `7zz`（可通过 `brew install 7zip` 安装）。

```bash
git clone https://github.com/Minato-chen/PureZip.git
cd PureZip

# 运行单元测试与 CLI 自检
swift test
"$(swift build --show-bin-path)/purezip-cli" self-test

# 编译 Release 版本、签名并安装到 /Applications/PureZip.app
./scripts/build_app.sh

# 打包为可分发 DMG（输出至 dist/）
./scripts/package_dmg.sh
```

如需在 Xcode 中打开调试，可直接打开 `PureZip.xcodeproj`（修改 `project.yml` 后用 `xcodegen generate` 重新生成）。

## 目录结构

```text
PureZip/
├── Sources/
│   ├── ArchiveCore/          # 数据模型、SQLite WAL 目录索引、CJK 编码解码、偏好配置
│   ├── ArchiveEngines/       # 引擎路由、7zz 封装、旧版 ZIP 回退、bsdtar / hdiutil 封装
│   ├── PureZipApp/           # SwiftUI + AppKit 主应用（主界面、两种工作区、菜单暂存台、预览与设置）
│   ├── PureZipFinderSupport/ # 原子发布、冲突处理与访达扩展通信
│   ├── PureZipFinderSync/    # 访达右键菜单扩展
│   ├── PureZipQuickLook/     # 系统 Quick Look 预览扩展
│   └── PureZipCLI/           # 命令行工具与自测套件
├── Support/                  # Info.plist 与 Entitlements
├── Resources/                # 应用图标与离线预览资源
├── Tests/                    # 单元测试
└── scripts/                  # 构建、图标生成与 DMG 打包脚本
```

## 开源组件

PureZip 使用了以下开源技术与系统组件：

- **7-Zip (`7zz`)**：GNU LGPL 2.1（含 unRAR 授权条款）
- **SQLite 3**：Public Domain
- **zlib / bsdtar**：zlib License / Simplified BSD License

欢迎通过 [Issues](https://github.com/Minato-chen/PureZip/issues) 反馈问题或建议。
