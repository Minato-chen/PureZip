import AppKit
import SwiftUI
import ArchiveCore

/// Native macOS modal sheet for renaming an entry inside an archive.
public struct ArchiveEntryRenameSheet: View {
    @ObservedObject var session: ArchiveBrowsingSession
    @State private var inputName: String = ""
    @FocusState private var isFieldFocused: Bool

    public init(session: ArchiveBrowsingSession) {
        self.session = session
    }

    public var body: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 12) {
                    Image(systemName: session.entryBeingRenamed?.type == .directory ? "folder.fill" : "pencil.circle.fill")
                        .font(.system(size: 28))
                        .foregroundStyle(Color.accentColor)

                    VStack(alignment: .leading, spacing: 2) {
                        Text("重命名条目")
                            .font(.headline)
                            .foregroundStyle(.primary)

                        if let currentName = session.entryBeingRenamed?.name {
                            Text("当前名称：\(currentName)")
                                .font(.callout)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                                .truncationMode(.middle)
                        }
                    }

                    Spacer()
                }

                VStack(alignment: .leading, spacing: 6) {
                    Text("新名称")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.secondary)

                    TextField("输入新名称...", text: $inputName)
                        .textFieldStyle(.roundedBorder)
                        .focused($isFieldFocused)
                        .onSubmit {
                            submitRename()
                        }
                }
            }
            .padding(20)

            Divider()

            HStack(spacing: 10) {
                Spacer()

                Button("取消") {
                    session.cancelRename()
                }
                .buttonStyle(.bordered)
                .keyboardShortcut(.cancelAction)

                Button("重命名") {
                    submitRename()
                }
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(.defaultAction)
                .disabled(inputName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
            .background(Color(NSColor.windowBackgroundColor))
        }
        .frame(width: 420)
        .background(Color(NSColor.windowBackgroundColor))
        .onAppear {
            if let entry = session.entryBeingRenamed {
                inputName = entry.name
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
                isFieldFocused = true
            }
        }
    }

    private func submitRename() {
        let trimmed = inputName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        session.confirmRename(newName: trimmed)
    }
}
