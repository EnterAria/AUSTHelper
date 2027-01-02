import SwiftUI
import UniformTypeIdentifiers

struct LoginView: View {
    private enum Field { case password, key }
    @FocusState private var focused: Field?
    @Environment(CampusModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceTransparency) private var solid
    let service: Service
    @State private var account = ""
    @State private var password = ""
    @State private var key = ""
    @State private var autoLogin = false
    @State private var showKey = false
    @State private var importing = false
    @State private var failure: String?
    @State private var task: Task<Void, Never>?
    private var access: Account { model.account(for: service) }
    private var showsKeyField: Bool { access.allowsKeyEntry && (!access.hasKey || showKey) }
    private var canSubmit: Bool { !account.trimmed.isEmpty && !password.isEmpty && task == nil }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack(spacing: 16) {
                        Image("Seal").resizable().scaledToFit().frame(width: 56, height: 56)
                            .background(.white, in: Circle()).accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 5) {
                            Text("安徽理工大学").font(.headline)
                            Text(service == .academic ? "移动教务" : "智慧共青团 · 第二课堂").foregroundStyle(.secondary)
                        }
                    }
                }
                Section {
                    TextField("学号", text: $account).textContentType(.username)
                        .textInputAutocapitalization(.never).autocorrectionDisabled()
                        .submitLabel(.next).onSubmit { focused = .password }
                    SecureField(service == .academic ? "教务密码" : "第二课堂密码", text: $password)
                        .textContentType(.password)
                        .focused($focused, equals: .password)
                        .submitLabel(showsKeyField ? .next : .go)
                        .onSubmit {
                            if showsKeyField { focused = .key }
                            else { submit() }
                        }
                    Toggle("自动登录", isOn: $autoLogin)
                } footer: {
                    Text("开启后，密码保存在这台设备的钥匙串中，用于登录过期时自动续登。")
                }
                if access.allowsKeyEntry {
                    Section {
                        if !showsKeyField {
                            Button("更新教务接口密钥") { showKey = true }
                        } else {
                            SecureField("教务接口密钥", text: $key).textContentType(.none)
                                .textInputAutocapitalization(.never).autocorrectionDisabled()
                                .focused($focused, equals: .key)
                                .submitLabel(.go).onSubmit { submit() }
                            Button("从本机配置文件导入") { importing = true }
                        }
                    } footer: {
                        if !access.hasKey {
                            Text("首次登录需要获授权的教务接口密钥。可手动填写或选择 LocalJwConfig.ets，成功登录后保存到钥匙串。")
                        }
                    }
                }
                if let failure {
                    Section { Label(failure, systemImage: "exclamationmark.circle").foregroundStyle(.red) }
                }
                Section {
                    Button(action: submit) {
                        HStack {
                            if task != nil { ProgressView().tint(.white) }
                            Text(task == nil ? "登录" : "正在登录…").font(.headline)
                        }.frame(maxWidth: .infinity)
                    }.prominentAction(solid).controlSize(.large)
                        .disabled(!canSubmit)
                        .listRowInsets(EdgeInsets()).listRowBackground(Color.clear)
                }
            }
            .disabled(task != nil)
            .navigationTitle(service.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { task?.cancel(); dismiss() }
                }
            }
            .onAppear {
                account = access.session?.account ?? ""
                autoLogin = model.enableAutoLogin || access.automatic
                model.enableAutoLogin = false
                failure = access.storageError
            }
            .fileImporter(isPresented: $importing, allowedContentTypes: [.item]) { result in
                do {
                    let url = try result.get()
                    let scoped = url.startAccessingSecurityScopedResource()
                    defer { if scoped { url.stopAccessingSecurityScopedResource() } }
                    guard let size = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize, size < 16384 else {
                        throw ServiceError.missingKey
                    }
                    key = try Self.importKey(String(contentsOf: url, encoding: .utf8))
                    failure = nil
                } catch { failure = String(localized: "请选择含有效教务接口密钥的 LocalJwConfig.ets 文件。") }
            }
            .onDisappear {
                task?.cancel()
                password = ""
                key = ""
            }
        }
    }

    private static func importKey(_ source: String) throws -> String {
        let expression = try NSRegularExpression(pattern: #"(?m)^\s*export\s+const\s+MOBILE_JW_DEFAULT_SECRET\s*(?::\s*string)?\s*=\s*['"]([^'"\r\n]+)['"]"#)
        guard let match = expression.firstMatch(in: source, range: NSRange(source.startIndex..., in: source)),
              let range = Range(match.range(at: 1), in: source),
              let value = String(source[range]).trimmed.nonempty else { throw ServiceError.missingKey }
        return value
    }

    private func submit() {
        guard canSubmit else { return }
        focused = nil
        failure = nil
        task = Task {
            defer { task = nil }
            do {
                try await access.login(account.trimmed, password: password, remember: autoLogin, inputKey: key)
                model.didLogin(service)
            } catch {
                if !Task.isCancelled {
                    failure = error.localizedDescription
                    model.log("\(service.name)登录失败")
                }
            }
        }
    }
}
