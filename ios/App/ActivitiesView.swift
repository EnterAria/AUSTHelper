import SwiftUI
import UniformTypeIdentifiers

enum ActivityRoute: Hashable {
    case record
    case detail(String)
    case notices(String)
    case attendance(String)

    @ViewBuilder var destination: some View {
        switch self {
        case .record: ActivityRecordView()
        case .detail(let id): ActivityDetailView(id: id)
        case .notices(let id): ActivityUpdates(id: id, history: false)
        case .attendance(let id): ActivityUpdates(id: id, history: true)
        }
    }
}

struct ActivitiesView: View {
    private struct Selection: Equatable {
        let filter: ActivityFilter
        let revision: Int
    }

    @Environment(CampusModel.self) private var model
    @State private var filter = ActivityFilter()
    @State private var query = ""
    @State private var items: [Activity] = []
    @State private var nextPage = 1
    @State private var more = false
    @State private var loading = false
    @State private var failure: String?
    @State private var request = UUID()
    @State private var scan = false
    @State private var loaded: Selection?
    private var selection: Selection { Selection(filter: filter, revision: model.activityRevision) }

    private var showsList: Bool {
        #if DEBUG && targetEnvironment(simulator)
        if ProcessInfo.processInfo.environment["AUST_UI_TEST_URL"] == "austhelper://activity-list" { return true }
        #endif
        return model.activities.signedIn
    }

    var body: some View {
        Group {
            if !showsList {
                SignInPrompt(service: .activities)
            } else {
                List {
                    Section {
                        NavigationLink(value: ActivityRoute.record) {
                            Label("学时与二课成绩", systemImage: "medal.fill")
                        }
                        .accessibilityIdentifier("activity-record")
                    }
                    Section {
                        Picker("活动范围", selection: $filter.scope) {
                            Text("活动广场").tag(ActivityFilter.Scope.square)
                            Text("我的活动").tag(ActivityFilter.Scope.mine)
                            Text("待交作业").tag(ActivityFilter.Scope.homework)
                        }
                        .pickerStyle(.segmented)
                        .onChange(of: filter.scope) {
                            filter.status = ""
                            filter.search = ""
                            query = ""
                        }
                        if filter.scope == .square {
                            HStack {
                                Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                                TextField("搜索活动", text: $query)
                                    .submitLabel(.search)
                                    .onSubmit { filter.search = query.trimmed }
                                    .onChange(of: query) { if query.isEmpty { filter.search = "" } }
                                if !query.isEmpty {
                                    Button("搜索") { filter.search = query.trimmed }.buttonStyle(.borderless)
                                }
                            }
                        }
                        if filter.scope != .homework {
                            HStack {
                                Picker("状态", selection: $filter.status) {
                                    Text(filter.mine ? "全部" : "活跃").tag("")
                                    Text("报名中").tag("5")
                                    Text("待报名").tag("4")
                                    Text("待开始").tag("6")
                                    Text("进行中").tag("7")
                                    Text("已结束").tag("8,9,10,11,12")
                                }
                                .pickerStyle(.menu)
                                if !filter.mine {
                                    Spacer()
                                    Picker("排序", selection: $filter.sort) {
                                        Text("最热").tag(1)
                                        Text("最新").tag(2)
                                        Text("即将开始").tag(3)
                                        Text("学时最高").tag(4)
                                    }.pickerStyle(.menu)
                                }
                            }
                        }
                    }
                    ForEach(items) { item in
                        NavigationLink(value: ActivityRoute.detail(item.id)) {
                            ActivityLabel(item: item).frame(maxWidth: .infinity, alignment: .leading)
                                .contentShape(Rectangle())
                        }
                        .accessibilityIdentifier("activity-\(item.id)")
                    }
                    if let failure {
                        RetryView(error: failure) { await load(page: nextPage) }
                    } else if loading {
                        ProgressView().frame(maxWidth: .infinity)
                    } else if more {
                        Button("加载更多") { Task { await load(page: nextPage) } }
                            .frame(maxWidth: .infinity)
                    } else if items.isEmpty {
                        ContentUnavailableView(filter.scope == .homework ? "暂无待交作业" : "暂无匹配的活动", systemImage: "person.2")
                    }
                }
                .refreshable { await load(page: 1) }
                .task(id: selection) {
                    if loaded != selection { await load(page: 1) }
                }
            }
        }
        .campusPage("第二课堂")
        .onChange(of: model.squareRequest) {
            query = ""
            filter = ActivityFilter()
        }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    if model.activities.signedIn { scan = true }
                    else { model.login = .activities }
                } label: { Label("扫码签到或签退", systemImage: "qrcode.viewfinder") }
            }
        }
        .sheet(isPresented: $scan) { AttendanceView(expectedID: nil) }
    }

    private func load(page: Int) async {
        guard page == 1 || !loading else { return }
        let id = UUID()
        request = id
        let requested = selection
        loading = true
        failure = nil
        if page == 1 {
            if loaded?.filter != filter {
                items = []
                loaded = nil
            }
            nextPage = 1
            more = false
        }
        defer { if id == request { loading = false } }
        #if DEBUG && targetEnvironment(simulator)
        if ProcessInfo.processInfo.environment["AUST_UI_TEST_URL"] == "austhelper://activity-list" {
            items = [Activity(Record(["id": "preview", "name": "校园文化艺术节", "hours": 5, "status": 5]))].compactMap { $0 }
            loaded = requested
            return
        }
        #endif
        do {
            let result = try await model.activities.perform {
                try await ActivityAPI(token: $0.token).activities(requested.filter, page: page)
            }
            guard id == request, requested == selection, !Task.isCancelled else { return }
            if page == 1 {
                items = []
                loaded = requested
            }
            var seen = Set(items.map(\.id))
            let added = result.items.filter { seen.insert($0.id).inserted }
            items += added
            nextPage = page + 1
            more = result.more && !added.isEmpty
        } catch {
            if id == request, !Task.isCancelled { failure = error.localizedDescription }
        }
    }
}

private struct ActivityLabel: View {
    let item: Activity
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(item.statusText).foregroundStyle(.tint).bold()
                Spacer()
                Text("\(item.hours.compact) 学时").foregroundStyle(.secondary)
            }.font(.subheadline)
            Text(item.name).font(.headline)
            if item.submitted { Label("已提交", systemImage: "checkmark.circle").font(.caption).foregroundStyle(.secondary) }
            Label(Activity.interval(item.start, item.end), systemImage: "clock")
                .foregroundStyle(.secondary).font(.footnote)
            if !item.address.isEmpty {
                Label(item.address, systemImage: "mappin.and.ellipse").foregroundStyle(.secondary).font(.footnote)
            }
            if !item.category.isEmpty { Text(item.category).font(.caption).foregroundStyle(.secondary) }
        }.padding(.vertical, 6)
    }
}

private extension View {
    #if DEBUG && targetEnvironment(simulator)
    func previewActivityEnd(_ id: String) -> some View {
        ScrollViewReader { reader in
            self.task {
                guard id == "preview", ProcessInfo.processInfo.environment["AUST_UI_TEST_URL"] != "austhelper://activity-list" else { return }
                try? await Task.sleep(for: .milliseconds(600))
                reader.scrollTo("activity-intro", anchor: .bottom)
            }
        }
    }
    #endif

    @ViewBuilder
    func activityBar<Actions: View>(@ViewBuilder actions: () -> Actions) -> some View {
        if #available(iOS 26, *) {
            safeAreaBar(edge: .bottom, spacing: 12, content: actions)
        } else {
            safeAreaInset(edge: .bottom, spacing: 12, content: actions)
        }
    }

    @ViewBuilder
    func secondaryAction(_ solid: Bool, color: Color = .accentColor) -> some View {
        if #available(iOS 26, *), !solid {
            buttonStyle(.glass).foregroundStyle(color)
        } else {
            buttonStyle(.borderedProminent)
                .buttonBorderShape(.capsule)
                .tint(Color(uiColor: .secondarySystemGroupedBackground))
                .foregroundStyle(color)
                .shadow(color: .black.opacity(0.12), radius: 4, y: 2)
        }
    }
}

private struct ActivityButtonLayout: Layout {
    private let gap: CGFloat = 12
    private let rowGap: CGFloat = 8

    // Measure the styled controls so the icon and the system's glass insets count toward the fit.
    private func metrics(width: CGFloat, buttons: Subviews) -> (size: CGSize, stacked: Bool) {
        let half = max(0, (width - gap) / 2)
        let widest = buttons.map { $0.sizeThatFits(.unspecified).width }.max() ?? 0
        let stacked = buttons.count > 1 && widest > half
        let pairedWidth = stacked ? width : half
        let buttonWidth = buttons.count == 1 ? min(width, max(half, widest)) : pairedWidth
        let proposal = ProposedViewSize(width: buttonWidth, height: nil)
        let height = buttons.map { $0.sizeThatFits(proposal).height }.max() ?? 0
        return (CGSize(width: buttonWidth, height: max(48, height)), stacked)
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = min(420, proposal.width ?? 420)
        let (size, stacked) = metrics(width: width, buttons: subviews)
        let rows = stacked ? CGFloat(subviews.count) : 1
        return CGSize(width: width, height: size.height * rows + rowGap * (rows - 1))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let (size, stacked) = metrics(width: bounds.width, buttons: subviews)
        for (index, button) in subviews.enumerated() {
            let offset = CGFloat(index) - CGFloat(subviews.count - 1) / 2
            let x = bounds.midX + (stacked ? 0 : offset * (size.width + gap))
            let y = bounds.midY + (stacked ? offset * (size.height + rowGap) : 0)
            button.place(at: CGPoint(x: x, y: y), anchor: .center, proposal: ProposedViewSize(size))
        }
    }
}

private extension View {
    func activityLabel() -> some View {
        multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

@MainActor
private func activityButtons<Actions: View>(@ViewBuilder actions: () -> Actions) -> some View {
    ActivityButtonLayout {
        actions()
    }
    .controlSize(.large)
    .padding(.horizontal, 16)
}

private struct ActivityDetailView: View {
    @Environment(CampusModel.self) private var model
    @Environment(\.accessibilityReduceTransparency) private var solid
    let id: String
    @State private var item: Activity?
    @State private var working = false
    @State private var failure: String?
    @State private var reason = ""
    @State private var cancel = false
    @State private var scan = false
    @State private var confirm = false
    @State private var result: String?
    @State private var workSheet = false

    private var showMemberActions: Bool {
        #if DEBUG && targetEnvironment(simulator)
        if id == "preview" { return true }
        #endif
        return model.activities.signedIn
    }

    var body: some View {
        Group {
            if let item {
                List {
                    ActivityLabel(item: item)
                    Section {
                        LabeledContent("报名时间", value: Activity.interval(item.enrollStart, item.enrollEnd))
                        LabeledContent("已报名", value: item.limit > 0 ? "\(item.enrolledCount) / \(item.limit)" : String(item.enrolledCount))
                        if !item.organizer.isEmpty { LabeledContent("主办方", value: item.organizer) }
                        if !item.contact.isEmpty { LabeledContent("联系人", value: item.contact).textSelection(.enabled) }
                    }
                    if !item.rejection.isEmpty { Text(item.rejection).foregroundStyle(.secondary) }
                    if item.materialsRequired && item.application == 0 && item.status == 5,
                       let link = URL(string: "https://win.9xueqi.com/#/ActivityShow/\(item.id)") {
                        Link("请在第二课堂官网填写报名材料", destination: link)
                    }
                    activityTools(item)
                    if !item.introduction.isEmpty { Section("活动介绍") { Text(item.introduction).textSelection(.enabled).id("activity-intro") } }
                }
                #if DEBUG && targetEnvironment(simulator)
                .previewActivityEnd(id)
                #endif
                .refreshable { if !working { await load() } }
                .activityBar {
                    TimelineView(.everyMinute) { clock in
                        actionBar(item, at: clock.date)
                    }
                }
            } else if failure != nil && !model.activities.signedIn { SignInPrompt(service: .activities) }
            else if let failure { RetryView(error: failure, retry: load) }
            else { ProgressView() }
        }
        .navigationTitle("活动详情")
        .toolbar(.hidden, for: .tabBar)
        .navigationBarTitleDisplayMode(.inline)
        .task(id: model.activities.signedIn ? model.activities.owner : nil) {
            workSheet = false
            item = nil
            await load()
        }
        .sheet(isPresented: $workSheet) {
            if let item {
                ActivityWorkView(item: item) {
                    model.activityRevision += 1
                    Task { await load() }
                }
            }
        }
        .sheet(isPresented: $scan, onDismiss: { Task { await load() } }) { AttendanceView(expectedID: id) }
        .confirmationDialog(item?.name ?? "报名参加", isPresented: $confirm, titleVisibility: .visible) {
            Button("确认报名") { Task { await enroll(cancelled: false) } }
        }
        .alert("取消报名", isPresented: $cancel) {
            if item?.enrolled == true { TextField("取消原因", text: $reason) }
            Button("返回", role: .cancel) {}
            Button("确认取消报名", role: .destructive) { Task { await enroll(cancelled: true) } }
                .disabled(item?.enrolled == true && reason.trimmed.isEmpty)
        }
        .alert("报名结果", isPresented: Binding(get: { result != nil }, set: { if !$0 { result = nil } })) {
            Button("好", role: .cancel) {}
        } message: { Text(result ?? "") }
    }

    @ViewBuilder
    private func activityTools(_ activity: Activity) -> some View {
        Section {
            LabeledContent("活动作业") {
                if activity.submitted { Text("已提交") }
                else if activity.workRequirement == 1 { Text("必交") }
                else if activity.workRequirement == 0 { Text("选交") }
                else { Text("无需提交") }
            }
            if showMemberActions && (activity.canSubmit || activity.canViewWork) {
                Button { workSheet = true } label: {
                    Label(activity.submitted ? "查看作业" : "提交作业", systemImage: "doc.text")
                }
            }
            if (1...4).contains(activity.attendance) {
                LabeledContent("考勤要求") {
                    switch activity.attendance {
                    case 1: Text("签到和签退")
                    case 2: Text("签到")
                    case 3: Text("签退")
                    default: Text("无需考勤")
                    }
                }
            }
            if showMemberActions {
                NavigationLink(value: ActivityRoute.notices(id)) {
                    Label("活动公告", systemImage: "megaphone")
                }
                .accessibilityIdentifier("activity-notices")
                if activity.enrolled && activity.attendance != 4 {
                    NavigationLink(value: ActivityRoute.attendance(id)) {
                        Label("我的签到记录", systemImage: "clock.arrow.circlepath")
                    }
                }
            }
        }
        if !activity.files.isEmpty {
            Section("活动附件") {
                ForEach(activity.files.indices, id: \.self) { index in
                    ActivityFileLink(file: activity.files[index])
                }
            }
        }
    }

    @ViewBuilder
    private func actionBar(_ item: Activity, at date: Date) -> some View {
        if working {
            ProgressView().frame(minHeight: 48)
        } else if !showMemberActions || item.canCancel(at: date) || item.canScan || item.canEnroll(at: date) {
            activityButtons { actions(item, at: date) }
        }
    }

    @ViewBuilder
    private func actions(_ item: Activity, at date: Date) -> some View {
        if !showMemberActions {
            Button { model.login = .activities } label: { Text("登录第二课堂").activityLabel() }
                .prominentAction(solid)
        } else {
            if item.canCancel(at: date) {
                Button(role: .destructive) {
                    reason = ""
                    cancel = true
                } label: {
                    Text("取消报名").activityLabel()
                }
                .secondaryAction(solid, color: .red)
            }
            if item.canScan {
                Button { scan = true } label: { Text("扫码签到或签退").activityLabel() }
                    .prominentAction(solid)
            } else if item.canEnroll(at: date) {
                Button { confirm = true } label: { Text("报名参加").activityLabel() }
                    .prominentAction(solid)
            }
        }
    }

    private func load() async {
        failure = nil
        #if DEBUG && targetEnvironment(simulator)
        if id == "preview" {
            item = Activity(Record([
                "id": id, "name": "校园文化艺术节", "status": 5, "applyStatus": 2, "signType": 1,
                "signSwitch": 1, "signWay": "1,2", "isSubmitWork": 1, "attendanceType": 1,
                "startTime": Date().addingTimeInterval(7200).timeIntervalSince1970 * 1000,
                "joinMemberCount": 186, "peopleLimit": 280, "hours": 5,
                "introduce": String(repeating: "请同学们提前十五分钟到达活动现场，按照志愿者的指引有序入场。\n", count: 16)
                    + "感谢参与，期待下次活动再见！"
            ]))
            workSheet = ProcessInfo.processInfo.environment["AUST_UI_TEST_URL"] == "austhelper://activity-work"
            return
        }
        #endif
        do {
            if model.activities.signedIn {
                item = try await model.activities.perform { try await ActivityAPI(token: $0.token).detail(id) }
            } else {
                let detail = try await ActivityAPI(token: "").detail(id)
                try Task.checkCancellation()
                item = detail
            }
        }
        catch {
            if !Task.isCancelled {
                item = nil
                failure = error.localizedDescription
            }
        }
    }

    private func enroll(cancelled: Bool) async {
        guard !working, let item, cancelled ? item.canCancel(at: Date()) && (!item.enrolled || !reason.trimmed.isEmpty) : item.canEnroll(at: Date()) else { return }
        working = true
        defer { working = false }
        do {
            try await model.activities.perform {
                try await ActivityAPI(token: $0.token).enroll(id, cancellation: cancelled ? reason : nil)
            }
            result = cancelled
                ? (item.enrolled ? String(localized: "取消申请已提交，等待审核。") : String(localized: "已取消报名。"))
                : String(localized: "报名申请已提交")
            reason = ""
            self.item = nil
            model.activityRevision += 1
            await load()
        } catch { result = error.localizedDescription }
    }
}

private struct ActivityFileLink: View {
    let file: ActivityFile
    var body: some View {
        if let url = file.link {
            Link(destination: url) { Label(file.name, systemImage: "paperclip") }
        } else {
            Text(file.name).foregroundStyle(.secondary)
        }
    }
}

private struct ActivityUpdates: View {
    @Environment(CampusModel.self) private var model
    let id: String
    let history: Bool
    @State private var entries: [AttendanceEntry] = []
    @State private var notices: [ActivityNotice] = []
    @State private var page = 1
    @State private var more = false
    @State private var loading = false
    @State private var failure: String?

    var body: some View {
        List {
            ForEach(entries.indices, id: \.self) { index in
                let entry = entries[index]
                LabeledContent {
                    Text(CampusTime.label(entry.date, format: "yyyy.M.d HH:mm"))
                } label: {
                    Text(entry.checkIn ? "签到" : "签退")
                    if entry.added { Text("补签").font(.caption) }
                }
            }
            ForEach(notices.indices, id: \.self) { index in
                let notice = notices[index]
                VStack(alignment: .leading, spacing: 6) {
                    if let date = notice.date {
                        Text(CampusTime.label(date, format: "yyyy.M.d HH:mm")).font(.caption).foregroundStyle(.secondary)
                    }
                    Text(notice.text).textSelection(.enabled)
                }
            }
            if loading { ProgressView() }
            else if let failure { RetryView(error: failure, retry: load) }
            else if more { Button("加载更多") { Task { await load() } } }
            else if notices.isEmpty && entries.isEmpty {
                Text(history ? "暂无签到记录" : "暂无公告").foregroundStyle(.secondary)
            }
        }
        .navigationTitle(history ? "我的签到记录" : "活动公告")
        .navigationBarTitleDisplayMode(.inline)
        .task { if page == 1 { await load() } }
    }

    private func load() async {
        guard !loading else { return }
        loading = true
        failure = nil
        defer { loading = false }
        do {
            if history {
                entries = try await model.activities.perform { try await ActivityAPI(token: $0.token).attendance(id) }
            } else {
                let result = try await model.activities.perform { try await ActivityAPI(token: $0.token).notices(id, page: page) }
                notices += result.0
                more = result.1
                page += 1
            }
        } catch { if !Task.isCancelled { failure = error.localizedDescription } }
    }
}

private struct ActivityWorkView: View {
    @Environment(CampusModel.self) private var model
    @Environment(\.accessibilityReduceTransparency) private var solid
    @Environment(\.dismiss) private var dismiss
    let item: Activity
    let onSubmitted: () -> Void
    @State private var work = ActivityWork()
    @State private var uploads: [WorkUpload] = []
    @State private var loaded = false
    @State private var editing = false
    @State private var busy = false
    @State private var importing = false
    @State private var confirm = false
    @State private var failure: String?
    @State private var done = false

    var body: some View {
        NavigationStack {
            Group {
                if loaded { form }
                else if let failure { RetryView(error: failure, retry: load) }
                else { ProgressView() }
            }
            .navigationTitle("活动作业")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("返回") { dismiss() }.disabled(busy)
                }
            }
            .interactiveDismissDisabled(busy)
            .task { if !loaded { await load() } }
            .confirmationDialog(item.submitted ? "确认用本次内容和附件更新已交作业？" : "确认将正文和所选附件提交到第二课堂？",
                                isPresented: $confirm, titleVisibility: .visible) {
                Button("提交作业") { Task { await submit() } }
            }
            .alert("作业提交成功", isPresented: $done) {
                Button("好") { dismiss() }
            }
            .fileImporter(isPresented: $importing, allowedContentTypes: [.data], allowsMultipleSelection: true) { result in
                do {
                    let urls = try result.get()
                    guard work.files.count + uploads.count + urls.count <= 9 else { throw ServiceError.malformed }
                    uploads += try urls.map(WorkUpload.init)
                    failure = nil
                } catch { failure = String(localized: "请检查文件类型和大小，最多可添加 9 个附件。") }
            }
        }
    }

    private var form: some View {
        Form {
            Section {
                Text(item.name).font(.headline)
                if editing {
                    TextField("作业内容", text: $work.text, axis: .vertical).lineLimit(5...12)
                    Text("\(work.text.utf16.count) / 300")
                        .font(.caption).foregroundStyle(work.text.utf16.count > 300 ? Color.red : Color.secondary)
                } else {
                    Text(work.text).textSelection(.enabled)
                }
            }
            if !work.files.isEmpty || !uploads.isEmpty {
                Section("附件") {
                    ForEach(work.files.indices, id: \.self) { index in
                        HStack {
                            ActivityFileLink(file: work.files[index])
                            if editing { removeButton { work.files.remove(at: index) } }
                        }.buttonStyle(.borderless)
                    }
                    ForEach(uploads.indices, id: \.self) { index in
                        HStack {
                            Label(uploads[index].name, systemImage: "paperclip")
                            removeButton { uploads.remove(at: index) }
                        }.buttonStyle(.borderless)
                    }
                }
            }
            if editing {
                Section {
                    Text("正文最多 300 字，最多 9 个附件，每个不超过 5 MB。").font(.footnote).foregroundStyle(.secondary)
                    if let failure { Text(failure).foregroundStyle(.red) }
                }
            }
        }
        .activityBar {
            if busy {
                ProgressView().frame(minHeight: 48)
            } else {
                activityButtons {
                    if editing {
                        Button { importing = true } label: {
                            Label("添加附件", systemImage: "paperclip").activityLabel()
                        }
                        .secondaryAction(solid)
                        .disabled(work.files.count + uploads.count >= 9)
                        Button { confirm = true } label: { Text("提交作业").activityLabel() }
                            .prominentAction(solid)
                            .disabled(!work.valid)
                    } else {
                        Button { editing = true } label: { Text("修改作业").activityLabel() }
                            .prominentAction(solid)
                    }
                }
            }
        }
        .disabled(busy || done)
    }

    private func removeButton(_ action: @escaping () -> Void) -> some View {
        Group {
            Spacer()
            Button(role: .destructive, action: action) { Label("移除附件", systemImage: "minus.circle").labelStyle(.iconOnly) }
        }
    }

    private func load() async {
        failure = nil
        do {
            if item.submitted {
                work = try await model.activities.perform { try await ActivityAPI(token: $0.token).work(item.id) }
            } else { editing = true }
            #if DEBUG && targetEnvironment(simulator)
            if item.id == "preview" {
                work.text = "这次活动让我学会了从不同角度理解舞台作品。"
            }
            #endif
            loaded = true
        } catch { if !Task.isCancelled { failure = error.localizedDescription } }
    }

    private func submit() async {
        guard loaded, editing, !busy, !done, work.valid else { return }
        busy = true
        failure = nil
        defer { busy = false }
        do {
            try await model.activities.perform {
                try await ActivityAPI(token: $0.token).submit(item.id, work: work, uploads: uploads)
            }
            done = true
            onSubmitted()
        } catch { failure = error.localizedDescription }
    }
}

struct ActivityRecordView: View {
    @Environment(CampusModel.self) private var model
    @State private var record: ActivityRecord?
    @State private var failure: String?

    var body: some View {
        Group {
            if !model.activities.signedIn { SignInPrompt(service: .activities) }
            else if let failure { RetryView(error: failure, retry: load) }
            else if let record {
                List {
                    Section(record.name) {
                        if !record.organization.isEmpty { Text(record.organization) }
                        Metrics(items: [("总学时", record.hours.compact), ("积分", record.score.compact), ("学分", record.credit.compact)])
                    }
                    Section("分类学时") {
                        ForEach(Array(record.tags.enumerated()), id: \.offset) { _, tag in
                            VStack {
                                LabeledContent(tag.category, value: tag.display.nonempty ?? "\(tag.hours.compact) / \(tag.goal.compact)")
                                if tag.goal > 0 { ProgressView(value: min(tag.hours, tag.goal), total: tag.goal) }
                            }
                        }
                    }
                    Section("二课成绩") {
                        ForEach(Array(record.marks.enumerated()), id: \.offset) { _, mark in
                            VStack(alignment: .leading, spacing: 6) {
                                LabeledContent(mark.type.nonempty ?? mark.category, value: mark.passed ? "达标" : "待完成")
                                Text("学时 \(mark.hours.compact) / \(mark.hoursGoal.compact) · 积分 \(mark.score.compact) / \(mark.scoreGoal.compact)")
                                    .font(.subheadline).foregroundStyle(.secondary)
                            }
                        }
                    }
                }.refreshable { await load() }
            } else { ProgressView() }
        }.navigationTitle("二课成绩")
        .navigationBarTitleDisplayMode(.inline)
            .task(id: model.activities.signedIn) { await load() }
    }

    private func load() async {
        guard model.activities.signedIn else { return }
        failure = nil
        do { record = try await model.activities.perform { try await ActivityAPI(token: $0.token).record() } }
        catch { if !Task.isCancelled { failure = error.localizedDescription } }
    }
}
