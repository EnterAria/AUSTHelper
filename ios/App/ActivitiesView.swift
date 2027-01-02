import SwiftUI

struct ActivitiesView: View {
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

    var body: some View {
        Group {
            if filter.mine && !model.activities.signedIn {
                SignInPrompt(service: .activities)
            } else {
                List {
                    Section {
                        if model.activities.signedIn {
                            NavigationLink { ActivityRecordView() } label: {
                                Label("学时与二课成绩", systemImage: "chart.bar.fill")
                            }
                        } else {
                            Button { model.login = .activities } label: {
                                Label("登录第二课堂", systemImage: "person.2.fill")
                            }
                        }
                    }
                    Section {
                        if model.activities.signedIn {
                            Picker("活动范围", selection: $filter.mine) {
                                Text("活动广场").tag(false)
                                Text("我的活动").tag(true)
                            }
                            .pickerStyle(.segmented)
                            .onChange(of: filter.mine) {
                                filter.status = ""
                                filter.search = ""
                                query = ""
                            }
                        } else {
                            Text("活动广场").font(.headline)
                        }
                        if !filter.mine {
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
                    ForEach(items) { item in
                        NavigationLink { ActivityDetailView(id: item.id) } label: {
                            ActivityLabel(item: item)
                        }
                    }
                    if let failure {
                        RetryView(error: failure) { await load(page: nextPage) }
                    } else if loading {
                        ProgressView().frame(maxWidth: .infinity)
                    } else if more {
                        Button("加载更多") { Task { await load(page: nextPage) } }
                            .frame(maxWidth: .infinity)
                    } else if items.isEmpty {
                        ContentUnavailableView("暂无匹配的活动", systemImage: "person.2")
                    }
                }
                .refreshable { await load(page: 1) }
                .task(id: filter) { await load(page: 1) }
                .onChange(of: model.activityRevision) { Task { await load(page: 1) } }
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
        }.navigationTitle("第二课堂")
        .toolbarTitleDisplayMode(.inlineLarge)
    }

    private func load(page: Int) async {
        guard page == 1 || !loading else { return }
        let id = UUID()
        request = id
        let selection = filter
        loading = true
        failure = nil
        if page == 1 {
            items = []
            nextPage = 1
            more = false
        }
        defer { if id == request { loading = false } }
        do {
            let result: ActivityPage
            if model.activities.signedIn {
                result = try await model.activities.perform {
                    try await ActivityAPI(token: $0.token).activities(selection, page: page)
                }
            } else {
                guard !selection.mine else { throw ServiceError.expired }
                result = try await ActivityAPI(token: "").activities(selection, page: page)
                try Task.checkCancellation()
            }
            guard id == request, selection == filter else { return }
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
            Label(Activity.interval(item.start, item.end), systemImage: "clock")
                .foregroundStyle(.secondary).font(.footnote)
            if !item.address.isEmpty {
                Label(item.address, systemImage: "mappin.and.ellipse").foregroundStyle(.secondary).font(.footnote)
            }
            if !item.category.isEmpty { Text(item.category).font(.caption).foregroundStyle(.secondary) }
        }.padding(.vertical, 6)
    }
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
                    if !item.introduction.isEmpty { Section("活动介绍") { Text(item.introduction).textSelection(.enabled) } }
                }
                .refreshable { if !working { await load() } }
                .safeAreaInset(edge: .bottom) {
                    TimelineView(.everyMinute) { clock in
                        HStack {
                            if !model.activities.signedIn {
                                Button("登录第二课堂") { model.login = .activities }.prominentAction(solid)
                            } else if item.canCancel {
                                Button("取消报名", role: .destructive) { cancel = true }.buttonStyle(.bordered)
                            }
                            if model.activities.signedIn && item.canScan {
                                Button("扫码签到或签退") { scan = true }.prominentAction(solid)
                            } else if model.activities.signedIn && item.canEnroll(at: clock.date) {
                                Button("报名参加") { confirm = true }.prominentAction(solid)
                            }
                            if working { ProgressView() }
                        }.padding(.vertical, 8).controlSize(.large).disabled(working)
                    }
                }
            } else if failure != nil && !model.activities.signedIn { SignInPrompt(service: .activities) }
            else if let failure { RetryView(error: failure, retry: load) }
            else { ProgressView() }
        }
        .navigationTitle("活动详情")
        .navigationBarTitleDisplayMode(.inline)
        .task(id: model.activities.signedIn) { await load() }
        .sheet(isPresented: $scan) { AttendanceView(expectedID: id) }
        .confirmationDialog(item?.name ?? "报名参加", isPresented: $confirm, titleVisibility: .visible) {
            Button("确认报名") { Task { await enroll(cancelled: false) } }
        }
        .alert("取消报名", isPresented: $cancel) {
            TextField("取消原因", text: $reason)
            Button("返回", role: .cancel) {}
            Button("确认取消报名", role: .destructive) { Task { await enroll(cancelled: true) } }
        }
        .alert("报名结果", isPresented: Binding(get: { result != nil }, set: { if !$0 { result = nil } })) {
            Button("好", role: .cancel) {}
        } message: { Text(result ?? "") }
    }

    private func load() async {
        failure = nil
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
        guard !working, let item, cancelled ? item.canCancel : item.canEnroll(at: Date()) else { return }
        working = true
        defer { working = false }
        do {
            try await model.activities.perform {
                try await ActivityAPI(token: $0.token).enroll(id, cancellation: cancelled ? reason : nil)
            }
            result = cancelled ? String(localized: "已取消报名。") : String(localized: "报名成功。")
            reason = ""
            self.item = nil
            model.activityRevision += 1
            await load()
        } catch { result = error.localizedDescription }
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
