import SwiftUI

@main
struct AUSTHelperApp: App {
    @State private var model = CampusModel()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(model)
                .environment(\.timeZone, CampusTime.calendar.timeZone)
                .environment(\.calendar, CampusTime.calendar)
                .task(id: scenePhase) {
                    if scenePhase == .active { await model.refreshIfNeeded() }
                }
        }
    }
}

private struct RootView: View {
    @Environment(CampusModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var studyPath: [StudyRoute] = []
    @State private var activityPath: [ActivityRoute] = []

    var body: some View {
        @Bindable var model = model
        TabView(selection: $model.tab) {
            NavigationStack { TodayView() }
                .id(model.academic.owner)
                .tabItem { Label("首页", systemImage: "house.fill") }.tag(CampusTab.today)
            NavigationStack { ScheduleView() }
                .id(model.academic.owner)
                .tabItem { Label("课表", systemImage: "calendar") }.tag(CampusTab.schedule)
            NavigationStack(path: $studyPath) {
                StudyView()
                    .navigationDestination(for: StudyRoute.self) { $0.destination }
            }
            .tabItem { Label("教务", systemImage: "graduationcap.fill") }.tag(CampusTab.study)
            NavigationStack(path: $activityPath) {
                ActivitiesView()
                    .id(model.activities.owner)
                    .navigationDestination(for: ActivityRoute.self) { $0.destination }
            }
            .tabItem { Label("二课", systemImage: "person.2.fill") }.tag(CampusTab.activities)
            NavigationStack { AccountView() }
                .id(model.academic.owner)
                .tabItem { Label("我的", systemImage: "person.crop.circle") }.tag(CampusTab.account)
        }
        .campusTabStyle(reduceMotion: reduceMotion)
        .onChange(of: model.academic.owner) { studyPath = [] }
        .onChange(of: model.studyRequest) { studyPath = [] }
        .onChange(of: model.activities.owner) { activityPath = [] }
        .onChange(of: model.squareRequest) { activityPath = [] }
        .onOpenURL(perform: open)
        #if DEBUG && targetEnvironment(simulator)
        .task {
            guard let route = ProcessInfo.processInfo.environment["AUST_UI_TEST_URL"],
                  let url = URL(string: route) else { return }
            model.loadTestAgenda()
            switch url.host {
            case "login": model.login = .academic
            case "study": model.tab = .study
            case "grades":
                model.tab = .study
                studyPath = [.grades]
            case "activities": model.tab = .activities
            case "activity-detail", "activity-work":
                model.tab = .activities
                activityPath = [.detail("preview")]
            case "account": model.tab = .account
            default: open(url)
            }
        }
        #endif
        .sheet(item: $model.login) { service in
            LoginView(service: service).presentationDetents([.large])
        }
        .alert("安理助手", isPresented: Binding(get: { model.message != nil }, set: { if !$0 { model.message = nil } })) {
            Button("好", role: .cancel) {}
        } message: { Text(model.message ?? "") }
    }

    private func open(_ url: URL) {
        guard url.scheme == "austhelper" else { return }
        switch url.host {
        case "classes": model.tab = .schedule
        case "exams":
            studyPath = [.exams]
            model.tab = .study
        default: break
        }
    }
}

extension View {
    func campusTitleBar() -> some View {
        toolbarBackground(.regularMaterial, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
    }

    func campusPage(_ title: LocalizedStringKey) -> some View {
        background { Color(uiColor: .systemGroupedBackground).ignoresSafeArea(.container) }
            .navigationTitle(title)
            .toolbarTitleDisplayMode(.inlineLarge)
            .campusTitleBar()
    }

    @ViewBuilder
    func campusTabStyle(reduceMotion: Bool) -> some View {
        if #available(iOS 26, *), !reduceMotion {
            tabBarMinimizeBehavior(.onScrollDown)
        } else { self }
    }

    @ViewBuilder
    func prominentAction(_ solid: Bool) -> some View {
        if #available(iOS 26, *), !solid {
            buttonStyle(.glassProminent)
        } else {
            buttonStyle(.borderedProminent).buttonBorderShape(.capsule)
        }
    }

    func panel() -> some View {
        padding(18)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 24))
    }
}

struct PinnedSearchField: View {
    let prompt: LocalizedStringKey
    @Binding var text: String
    var onSearch: (() -> Void)? = nil
    @FocusState private var focused: Bool

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
            TextField(prompt, text: $text)
                .focused($focused)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
                .submitLabel(.search)
                .onSubmit { submit() }
            if !text.isEmpty {
                Button { text = "" } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
                        .frame(width: 44, height: 44).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("清除搜索")
                if onSearch != nil {
                    Button("搜索", action: submit)
                        .padding(.trailing, 14)
                }
            }
        }
        .padding(.leading, 14)
        .padding(.trailing, text.isEmpty ? 14 : 0)
        .frame(minHeight: 44)
        .background(Color(uiColor: .tertiarySystemFill), in: Capsule())
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .background(.regularMaterial)
    }

    private func submit() {
        focused = false
        onSearch?()
    }
}

struct SignInPrompt: View {
    @Environment(CampusModel.self) private var model
    @Environment(\.accessibilityReduceTransparency) private var solid
    let service: Service

    var body: some View {
        ContentUnavailableView {
            Label(service == .academic ? "登录教务系统" : "登录第二课堂",
                  systemImage: service == .academic ? "graduationcap.fill" : "person.2.fill")
        } description: {
            Text(service == .academic ? "使用安徽理工大学教务账号，同步课程、考试和学业数据。" : "使用智慧共青团账号查看活动、报名签到和查询学时。")
        } actions: {
            Button("登录") { model.login = service }.controlSize(.large).prominentAction(solid)
        }
    }
}

struct RetryView: View {
    @Environment(\.accessibilityReduceTransparency) private var solid
    let error: String
    let retry: () async -> Void

    var body: some View {
        ContentUnavailableView {
            Label("加载失败", systemImage: "wifi.exclamationmark")
        } description: {
            Text(error)
        } actions: {
            Button("重试") { Task { await retry() } }.prominentAction(solid)
        }
    }
}

struct SyncStatus: View {
    @Environment(CampusModel.self) private var model
    let error: String?
    let updated: Date?

    var body: some View {
        if let error {
            VStack(alignment: .leading, spacing: 5) {
                Label(error, systemImage: "exclamationmark.triangle").foregroundStyle(.orange)
                if let updated { Text("上次同步于 \(CampusTime.label(updated, format: "M月d日 HH:mm"))") }
                if !model.academic.signedIn { Button("重新登录") { model.login = .academic } }
            }
            .font(.subheadline)
        } else if model.refreshing {
            ProgressView("正在同步日程…").font(.footnote).controlSize(.small)
        }
    }
}

struct EventRow: View {
    let event: StudyEvent
    var exam = false
    var ignored = false
    var now = Date()

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            VStack(alignment: .leading, spacing: 5) {
                Text(event.start.map(CampusTime.time) ?? "待定").font(.headline)
                if let end = event.end { Text(CampusTime.time(end)).font(.subheadline).foregroundStyle(.secondary) }
            }
            .monospacedDigit()
            Rectangle().fill(ignored ? Color.secondary : exam ? Color.orange : Color.accentColor)
                .frame(width: 3).clipShape(Capsule())
            VStack(alignment: .leading, spacing: 5) {
                if exam { Text(event.dayLabel).font(.subheadline).foregroundStyle(.secondary) }
                Text(event.name).font(.headline).strikethrough(ignored)
                if event.inProgress(at: now) && !ignored { Text("进行中").foregroundStyle(.tint).font(.caption.bold()) }
                if !event.location.isEmpty { Label(event.location, systemImage: "mappin.and.ellipse").font(.subheadline) }
                if !event.detail.isEmpty { Text(event.detail).foregroundStyle(.secondary).font(.subheadline) }
                if ignored { Text("已忽略").font(.caption) }
            }.frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
    }
}
