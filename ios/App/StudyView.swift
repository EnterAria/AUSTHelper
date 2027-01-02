import SwiftUI

enum StudyRoute: Hashable {
    case exams, grades, plan, curriculum, rooms, profile

    var title: LocalizedStringKey {
        switch self {
        case .exams: "考试安排"
        case .grades: "成绩查询"
        case .plan: "学业进度"
        case .curriculum: "培养方案"
        case .rooms: "空教室"
        case .profile: "个人信息"
        }
    }

    var icon: String {
        switch self {
        case .exams: "calendar.badge.clock"
        case .grades: "chart.bar.fill"
        case .plan: "graduationcap.fill"
        case .curriculum: "book.closed.fill"
        case .rooms: "building.2.fill"
        case .profile: "person.text.rectangle.fill"
        }
    }

    var color: Color {
        switch self {
        case .grades, .profile: .blue
        case .rooms, .curriculum: .teal
        case .plan: .indigo
        case .exams: .orange
        }
    }

    @ViewBuilder var destination: some View {
        switch self {
        case .exams: ExamsView()
        case .grades: GradesView()
        case .plan: PlanView()
        case .curriculum: PlanView(curriculumOnly: true)
        case .rooms: RoomsView()
        case .profile: ProfileView()
        }
    }
}

struct StudyView: View {
    @Environment(CampusModel.self) private var model

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                if let session = model.academic.session, model.academic.signedIn {
                    NavigationLink(value: StudyRoute.profile) {
                        HStack(spacing: 14) {
                            AvatarView(size: 48)
                            VStack(alignment: .leading, spacing: 5) {
                                Text(session.name.nonempty ?? session.account).font(.headline)
                                Text(model.cache?.schedule?.semester.title ?? session.account)
                                    .font(.subheadline).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Image(systemName: "chevron.right").foregroundStyle(.tertiary)
                        }.panel()
                    }.buttonStyle(.plain)
                } else {
                    Button { model.login = .academic } label: {
                        CampusRow(title: "登录教务系统", symbol: "person.crop.circle.fill", color: .blue)
                    }
                    .buttonStyle(.plain)
                    .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 22))
                }
                group("课程与考试", routes: [.exams, .rooms], schedule: true)
                group("学业与成绩", routes: [.grades, .plan, .curriculum])
            }
            .frame(maxWidth: 760)
            .padding(.horizontal, 18)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity)
        }
        .campusPage("教务")
    }

    private func group(_ title: LocalizedStringKey, routes: [StudyRoute], schedule: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title).font(.title3.bold())
            VStack(spacing: 0) {
                if schedule {
                    Button { model.tab = .schedule } label: {
                        CampusRow(title: "课程表", symbol: "calendar", color: .blue)
                    }
                }
                ForEach(routes, id: \.self) { route in
                    if schedule || route != routes.first { Divider().padding(.leading, 66) }
                    NavigationLink(value: route) {
                        CampusRow(title: route.title, symbol: route.icon, color: route.color)
                    }
                }
            }
            .buttonStyle(.plain)
            .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 22))
        }
    }
}

private struct GradeLoader<Content: View>: View {
    @Environment(CampusModel.self) private var model
    let includingPlan: Bool
    @ViewBuilder let content: (Transcript, String?) -> Content
    @State private var failure: String?
    @State private var loading = false

    var body: some View {
        Group {
            if !model.canShowGrades {
                SignInPrompt(service: .academic)
            } else if let transcript = model.transcript {
                content(transcript, failure)
                    .refreshable { await load() }
                    .overlay(alignment: .top) { if loading { ProgressView() } }
            } else if let failure {
                RetryView(error: failure, retry: load)
            } else { ProgressView() }
        }
        .task(id: model.academic.signedIn) {
            if model.transcript == nil || (includingPlan && model.plan == nil) { await load() }
        }
    }

    private func load() async {
        guard model.academic.signedIn, !loading else { return }
        loading = true
        failure = nil
        defer { loading = false }
        do { try await model.loadGrades(includingPlan: includingPlan) }
        catch { if !Task.isCancelled { failure = error.localizedDescription } }
    }
}

struct GradesView: View {
    @Environment(CampusModel.self) private var model
    @State private var term = ""
    @State private var search = ""

    var body: some View {
        GradeLoader(includingPlan: false) { transcript, failure in
            let results = transcript.filtered(term: term, search: search)
            let summary = Transcript.summary(results)
            let groups = Dictionary(grouping: results, by: \.term)
            List {
                Section {
                    Picker("学期", selection: $term) {
                        Text("全部学期").tag("")
                        ForEach(transcript.terms, id: \.self) { Text($0).tag($0) }
                    }
                    Metrics(items: [
                        ("课程", String(results.count)), ("学分", summary.credits.compact),
                        ("加权绩点", summary.gpa.map { String(format: "%.2f", $0) } ?? "—")
                    ])
                    if let failure { Text(failure).foregroundStyle(.orange) }
                } footer: {
                    Text("按筛选结果计算。未发布绩点的课程只计学分，零绩点参与加权。")
                }
                if results.isEmpty {
                    ContentUnavailableView("没有匹配成绩", systemImage: "doc.text.magnifyingglass")
                }
                ForEach(transcript.terms, id: \.self) { name in
                    if let grades = groups[name] {
                        Section(name) { ForEach(grades) { GradeRow(grade: $0) } }
                    }
                }
            }
            .scrollDismissesKeyboard(.interactively)
            .onChange(of: transcript.terms) { _, terms in if !terms.contains(term) { term = "" } }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(uiColor: .systemGroupedBackground).ignoresSafeArea(.container))
        .safeAreaInset(edge: .top, spacing: 0) {
            if model.canShowGrades {
                PinnedSearchField(prompt: "搜索课程名", text: $search)
            }
        }
        .navigationTitle("成绩查询")
        .navigationBarTitleDisplayMode(.inline)
        .campusTitleBar()
    }
}

private struct GradeRow: View {
    let grade: Grade

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 6) {
                Text(grade.name).font(.headline)
                Text("\(grade.credits.compact) 学分 · 绩点 \(grade.points?.compact ?? "—")")
                    .font(.subheadline).foregroundStyle(.secondary)
            }
            Spacer()
            VStack(alignment: .trailing) {
                Text(grade.score.nonempty ?? "—").font(.title3.bold().monospacedDigit())
                if grade.passed == false { Text("未通过").font(.caption).foregroundStyle(.red) }
            }
        }.padding(.vertical, 4)
    }
}

struct Metrics: View {
    let items: [(LocalizedStringKey, String)]

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .top, spacing: 16) {
                ForEach(items.indices, id: \.self) { index in
                    VStack(spacing: 5) {
                        Text(items[index].1).font(.title2.bold().monospacedDigit()).foregroundStyle(.tint)
                        Text(items[index].0).font(.subheadline).foregroundStyle(.secondary)
                    }.fixedSize().frame(maxWidth: .infinity)
                }
            }
            VStack {
                ForEach(items.indices, id: \.self) { index in
                    LabeledContent(items[index].0, value: items[index].1)
                }
            }
        }.padding(.vertical, 8)
    }
}

struct PlanView: View {
    var curriculumOnly = false
    @Environment(CampusModel.self) private var model

    var body: some View {
        GradeLoader(includingPlan: true) { transcript, failure in
            List {
                if let failure { Text(failure).foregroundStyle(.orange) }
                if let plan = model.plan, !plan.modules.isEmpty {
                    let required = plan.modules.reduce(0) { $0 + $1.required }
                    let earned = plan.modules.reduce(0) { $0 + $1.earned }
                    let passed = plan.modules.filter(\.complete).count
                    if !curriculumOnly {
                        Section(plan.name) {
                            Metrics(items: [
                                ("已获学分", earned.compact), ("还需学分", max(required - earned, 0).compact),
                                ("总绩点", transcript.officialGPA.nonempty ?? "—")
                            ])
                            ProgressView("已完成 \(passed) / \(plan.modules.count) 个模块",
                                         value: Double(passed), total: Double(plan.modules.count))
                        }
                    }
                    Section("培养方案") {
                        ForEach(plan.modules) { ModuleLink(module: $0) }
                    }
                } else if curriculumOnly {
                    if failure == nil { Text("暂无培养方案").foregroundStyle(.secondary) }
                } else if failure != nil || model.plan != nil {
                    let best = Array(transcript.best.values)
                    let passed = best.filter { $0.passed == true }
                    Section("按已发布成绩统计") {
                        Metrics(items: [
                            ("通过课程", String(passed.count)), ("已获学分", passed.reduce(0) { $0 + $1.credits }.compact),
                            ("总绩点", transcript.officialGPA.nonempty ?? "—")
                        ])
                    }
                }
            }
        }
        .navigationTitle(curriculumOnly ? "培养方案" : "学业进度")
        .navigationBarTitleDisplayMode(.inline)
    }
}

private struct ModuleLink: View {
    let module: PlanModule

    var body: some View {
        NavigationLink {
            ModuleView(module: module)
        } label: {
            VStack(alignment: .leading, spacing: 8) {
                Text(module.name).font(.headline)
                Text("\(module.earned.compact) / \(module.required.compact) 学分 · \(module.completed) / \(module.count) 门")
                    .font(.subheadline).foregroundStyle(.secondary)
                if module.required > 0 {
                    ProgressView(value: min(module.earned, module.required), total: module.required)
                }
            }.padding(.vertical, 6)
        }
    }
}

private struct ModuleView: View {
    let module: PlanModule
    @State private var remaining = false

    var body: some View {
        List {
            Section {
                Metrics(items: [
                    ("要求学分", module.required.compact), ("已获学分", module.earned.compact),
                    ("待修课程", String(module.count - module.completed))
                ])
                if !module.note.isEmpty { Text(module.note) }
            }
            if !module.children.isEmpty {
                Section("子模块") { ForEach(module.children) { ModuleLink(module: $0) } }
            }
            if !module.courses.isEmpty {
                Section("课程") {
                    Toggle("只看未通过", isOn: $remaining)
                    ForEach(module.courses.filter { !remaining || !$0.passed }) { course in
                        NavigationLink {
                            List {
                                LabeledContent("课程名称", value: course.name)
                                if !course.code.isEmpty { LabeledContent("课程代码", value: course.code) }
                                LabeledContent("要求学分", value: course.credits.compact)
                                LabeledContent("已获学分", value: course.earned.compact)
                                LabeledContent("成绩", value: course.grade?.score.nonempty ?? "—")
                                if !course.note.isEmpty { Text(course.note) }
                            }.navigationTitle("课程详情")
                            .navigationBarTitleDisplayMode(.inline)
                        } label: {
                            LabeledContent(course.name, value: course.passed ? "已通过" : "待完成")
                        }
                    }
                }
            }
        }.navigationTitle(module.name).navigationBarTitleDisplayMode(.inline)
    }
}
