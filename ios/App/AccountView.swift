import SwiftUI
import PhotosUI

struct AvatarView: View {
    @Environment(CampusModel.self) private var model
    let size: CGFloat

    var body: some View {
        Group {
            if let image = model.avatar {
                Image(uiImage: image).resizable().scaledToFill()
            } else {
                Image(systemName: "person.crop.circle.fill").resizable().scaledToFit().foregroundStyle(.tint)
            }
        }.frame(width: size, height: size).clipShape(Circle())
    }
}

struct AccountView: View {
    @Environment(CampusModel.self) private var model
    @Environment(\.openURL) private var openURL
    @State private var photo: PhotosPickerItem?
    @State private var signOut: Service?
    @State private var removingKey = false

    var body: some View {
        List {
            if let session = model.academic.session {
                Section {
                    HStack(spacing: 16) {
                        PhotosPicker(selection: $photo, matching: .images) {
                            AvatarView(size: 64)
                        }.buttonStyle(.plain).accessibilityLabel("更换头像")
                        VStack(alignment: .leading, spacing: 5) {
                            Text(session.name.nonempty ?? session.account).font(.title2.bold())
                            Text([session.college, session.account].filter { !$0.isEmpty }.joined(separator: " · "))
                                .font(.subheadline).foregroundStyle(.secondary)
                        }
                    }
                    if model.academic.signedIn {
                        NavigationLink("个人信息") { ProfileView() }
                    }
                    if model.avatar != nil {
                        Button("移除头像") { model.setAvatar(nil) }
                    }
                }
            }
            accountSection(model.academic)
            accountSection(model.activities)
            Section("应用") {
                Button {
                    if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                } label: { Label("语言", systemImage: "globe") }
                NavigationLink("诊断日志") {
                    List {
                        ForEach(Array(model.diagnostics.enumerated()), id: \.offset) { _, entry in
                            Text(entry).font(.footnote.monospacedDigit())
                        }
                    }
                    .overlay { if model.diagnostics.isEmpty { ContentUnavailableView("暂无记录", systemImage: "doc.text") } }
                    .navigationTitle("诊断日志")
                    .navigationBarTitleDisplayMode(.inline)
                }
                LabeledContent("安理助手", value: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "")
            }
        }
        .navigationTitle("我的")
        .toolbarTitleDisplayMode(.inlineLarge)
        .confirmationDialog("退出当前账号并清除本机数据？", isPresented: Binding(
            get: { signOut != nil }, set: { if !$0 { signOut = nil } }
        ), titleVisibility: .visible, presenting: signOut) { service in
            Button("退出\(service.name)", role: .destructive) { model.logout(service) }
        }
        .confirmationDialog("移除已保存的接口密钥？", isPresented: $removingKey, titleVisibility: .visible) {
            Button("移除", role: .destructive) {
                do { try model.academic.forgetKey() } catch { model.message = error.localizedDescription }
            }
        }
        .task(id: photo) {
            guard let photo, let owner = model.academic.owner,
                  let data = try? await photo.loadTransferable(type: Data.self),
                  let image = UIImage(data: data), owner == model.academic.owner, !Task.isCancelled else { return }
            let format = UIGraphicsImageRendererFormat()
            format.scale = 1
            let avatar = UIGraphicsImageRenderer(size: CGSize(width: 384, height: 384), format: format).image { _ in
                let scale = 384 / min(image.size.width, image.size.height)
                let width = image.size.width * scale
                let height = image.size.height * scale
                image.draw(in: CGRect(x: (384 - width) / 2, y: (384 - height) / 2, width: width, height: height))
            }
            model.setAvatar(avatar)
            self.photo = nil
        }
    }

    private func accountSection(_ account: Account) -> some View {
        Section(account.service.name) {
            if let session = account.session {
                LabeledContent("账号", value: session.account)
                Toggle("自动登录", isOn: Binding(get: { account.automatic }, set: { enabled in
                    if enabled {
                        model.enableAutoLogin = true
                        model.login = account.service
                    }
                    else {
                        do { try account.disableAutoLogin() } catch { model.message = error.localizedDescription }
                    }
                }))
                Button(account.expired ? "重新登录" : "切换账号") { model.login = account.service }
                Button("退出登录", role: .destructive) { signOut = account.service }
            } else {
                Button { model.login = account.service } label: {
                    Label(account.service == .academic ? "登录教务系统" : "登录第二课堂",
                          systemImage: account.service == .academic ? "graduationcap.fill" : "person.2.fill")
                        .padding(.vertical, 6)
                }
            }
            if account.service == .academic && account.hasKey {
                Button("移除教务接口密钥", role: .destructive) { removingKey = true }
            }
        }
    }
}

struct ProfileView: View {
    @Environment(CampusModel.self) private var model
    @State private var groups: [ProfileGroup]?
    @State private var failure: String?

    var body: some View {
        List {
            if let groups {
                ForEach(Array(groups.enumerated()), id: \.offset) { _, group in
                    Section(group.title) {
                        ForEach(Array(group.fields.enumerated()), id: \.offset) { _, field in
                            LabeledContent(field.title, value: field.value).textSelection(.enabled)
                        }
                    }
                }
            }
        }
        .overlay {
            if !model.academic.signedIn { SignInPrompt(service: .academic) }
            else if let failure { RetryView(error: failure, retry: load) }
            else if groups == nil { ProgressView() }
            else if groups?.isEmpty == true { ContentUnavailableView("暂无个人信息", systemImage: "person") }
        }
        .navigationTitle("个人信息")
        .navigationBarTitleDisplayMode(.inline)
        .task(id: model.academic.signedIn) { await load() }
        .refreshable { await load() }
    }

    private func load() async {
        guard model.academic.signedIn else { return }
        failure = nil
        do { groups = try await model.academic.perform { try await MobileAPI(session: $0).profile() } }
        catch { if !Task.isCancelled { failure = error.localizedDescription } }
    }
}
