import AppKit
import SwiftUI
import ArchiveCore

/// Interactive modal sheet for reviewing and fixing Windows-incompatible filenames before compression.
public struct WindowsCompatibilityFixSheetView: View {
    @ObservedObject var model: ArchiveCreationViewModel
    let onCancel: () -> Void
    let onConfirm: () -> Void

    public init(
        model: ArchiveCreationViewModel,
        onCancel: @escaping () -> Void,
        onConfirm: @escaping () -> Void
    ) {
        self.model = model
        self.onCancel = onCancel
        self.onConfirm = onConfirm
    }

    public var body: some View {
        VStack(spacing: 0) {
            HStack(alignment: .center, spacing: 12) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 20))
                    .foregroundStyle(.orange)

                VStack(alignment: .leading, spacing: 2) {
                    Text("修正不兼容文件名")
                        .font(.system(size: 14.5, weight: .bold))
                        .foregroundStyle(.primary)

                    Text("以下文件名在 Windows 中可能无法正常使用，请检查或修改建议名称。")
                        .font(.system(size: 11.5))
                        .foregroundStyle(.secondary)
                }

                Spacer()

                Button("恢复全部建议") {
                    model.restoreAllSuggestions()
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 14)

            Divider()

            VStack(alignment: .leading, spacing: 10) {
                Text("待确认：\(model.compatibilityIssues.count) 个文件名")
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(.secondary)

                ScrollView(.vertical, showsIndicators: true) {
                    VStack(spacing: 8) {
                        ForEach(model.compatibilityIssues) { issue in
                            compatibilityCard(for: issue)
                        }
                    }
                    .padding(.trailing, 2)
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 14)

            Divider()

            HStack(spacing: 10) {
                Label("只会修改压缩包内的名称，源文件不受影响。", systemImage: "info.circle")
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)

                Spacer()

                Button("回到创建设置") {
                    onCancel()
                }
                .buttonStyle(.bordered)
                .keyboardShortcut(.cancelAction)

                Button("使用这些名称并继续") {
                    onConfirm()
                }
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(.defaultAction)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
            .background(Color(NSColor.windowBackgroundColor))
        }
        .frame(width: 580, height: 480)
        .background(Color(NSColor.windowBackgroundColor))
    }

    @ViewBuilder
    private func compatibilityCard(for issue: ArchiveCreationPurpose.WindowsCompatibilityIssue) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(issue.originalPath)
                .font(.system(size: 12, weight: .semibold, design: .monospaced))
                .foregroundStyle(.primary)
                .lineLimit(1)
                .truncationMode(.middle)

            Text(issue.reasonDescription)
                .font(.system(size: 11))
                .foregroundStyle(.secondary)

            HStack(spacing: 8) {
                Text("新名称")
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(.secondary)
                    .frame(width: 42, alignment: .leading)

                TextField("", text: binding(for: issue))
                    .textFieldStyle(.roundedBorder)
                    .font(.system(size: 12))
            }
        }
        .padding(12)
        .background(Color(NSColor.controlBackgroundColor))
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .stroke(Color(NSColor.separatorColor).opacity(0.45), lineWidth: 0.5)
        )
    }

    private func binding(for issue: ArchiveCreationPurpose.WindowsCompatibilityIssue) -> Binding<String> {
        Binding(
            get: {
                model.customizedFilenames[issue.id] ?? issue.suggestedFilename
            },
            set: { newValue in
                model.customizedFilenames[issue.id] = newValue
            }
        )
    }
}
