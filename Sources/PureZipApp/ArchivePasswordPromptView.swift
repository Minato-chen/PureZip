import AppKit
import SwiftUI

/// Native macOS password prompt sheet for encrypted archives.
public struct ArchivePasswordPromptView: View {
    @ObservedObject var session: ArchiveBrowsingSession
    @State private var passwordText: String = ""
    @State private var isShowingPlainText: Bool = false
    @FocusState private var isFieldFocused: Bool

    public init(session: ArchiveBrowsingSession) {
        self.session = session
    }

    public var body: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .top, spacing: 14) {
                    Image(systemName: "lock.shield.fill")
                        .font(.system(size: 32))
                        .foregroundStyle(.orange)

                    VStack(alignment: .leading, spacing: 4) {
                        Text("需要解压密码")
                            .font(.headline)

                        Text("「\(session.currentArchiveURL?.lastPathComponent ?? "归档")」已加密，请输入密码以解密浏览或提取文件。")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }

                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 8) {
                        if isShowingPlainText {
                            TextField("请输入密码", text: $passwordText)
                                .textFieldStyle(.roundedBorder)
                                .focused($isFieldFocused)
                                .onSubmit { submit() }
                        } else {
                            SecureField("请输入密码", text: $passwordText)
                                .textFieldStyle(.roundedBorder)
                                .focused($isFieldFocused)
                                .onSubmit { submit() }
                        }

                        Button {
                            isShowingPlainText.toggle()
                        } label: {
                            Image(systemName: isShowingPlainText ? "eye.slash" : "eye")
                                .foregroundStyle(.secondary)
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                        .help(isShowingPlainText ? "隐藏明文" : "显示明文")
                    }

                    if let err = session.passwordPromptErrorMessage {
                        HStack(spacing: 4) {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .font(.caption2)
                                .foregroundStyle(.red)
                            Text(err)
                                .font(.caption)
                                .foregroundStyle(.red)
                        }
                    }
                }
            }
            .padding(20)

            Divider()

            HStack(spacing: 10) {
                Spacer()

                Button("取消") {
                    session.cancelPasswordPrompt()
                }
                .buttonStyle(.bordered)
                .keyboardShortcut(.cancelAction)

                Button("解锁并打开") {
                    submit()
                }
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(.defaultAction)
                .disabled(passwordText.isEmpty)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
            .background(Color(NSColor.windowBackgroundColor))
        }
        .frame(width: 420)
        .background(Color(NSColor.windowBackgroundColor))
        .onAppear {
            isFieldFocused = true
        }
    }

    private func submit() {
        guard !passwordText.isEmpty else { return }
        let pwd = passwordText
        session.submitPassword(pwd)
    }
}
