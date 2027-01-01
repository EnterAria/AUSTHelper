import SwiftUI

struct TodayView: View {
    @Environment(CampusModel.self) private var model

    var body: some View {
        TimelineView(.everyMinute) { clock in
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    TodayCard(now: clock.date)
                    if model.academic.session != nil {
                        SyncStatus(error: model.scheduleError ?? model.examError,
                                   updated: model.scheduleError == nil ? model.cache?.examsUpdated : model.cache?.scheduleUpdated)
                        agenda(clock.date)
                    }
                    shortcuts
                }
                .frame(maxWidth: 780)
                .padding(.horizontal, 18)
                .padding(.bottom, 24)
                .frame(maxWidth: .infinity)
            }
            .background(Color(uiColor: .systemGroupedBackground))
        }
        .navigationTitle("今天")
        .toolbarTitleDisplayMode(.inlineLarge)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { model.tab = .account } label: { AvatarView(size: 32) }.accessibilityLabel("我的账号")
            }
        }
        .refreshable { await model.refresh() }
    }

    @ViewBuilder
    private func agenda(_ now: Date) -> some View {
        let events = model.cache?.schedule?.visible ?? []
        let today = events.filter { $0.date == CampusTime.dateKey(now) && $0.isUpcoming(at: now) }
        let exam = model.cache?.exams?.first { $0.isUpcoming(at: now) }
        if today.count > 1 {
            VStack(alignment: .leading, spacing: 14) {
                Text("稍后课程").font(.headline)
                ForEach(today.dropFirst()) { event in
                    Divider()
                    EventRow(event: event, now: now)
                }
            }.panel()
        }
        if let exam {
            NavigationLink {
                ExamsView()
            } label: {
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        Label("最近考试", systemImage: "calendar.badge.clock").font(.headline)
                        Spacer()
                        if let start = exam.start, start > now { Text(start, style: .relative).font(.subheadline).foregroundStyle(.orange) }
                        Image(systemName: "chevron.right").foregroundStyle(.tertiary)
                    }
                    Divider()
                    EventRow(event: exam, exam: true, now: now)
                }.panel()
            }.buttonStyle(.plain)
        }
    }

    private var shortcuts: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("常用服务").font(.headline)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 138), spacing: 12)], spacing: 12) {
                serviceLink("成绩查询", icon: "chart.bar.fill", color: .blue) { GradesView() }
                serviceLink("空教室", icon: "building.2.fill", color: .teal) { RoomsView() }
                serviceLink("学业进度", icon: "graduationcap.fill", color: .indigo) { PlanView() }
                serviceLink("考试安排", icon: "list.clipboard.fill", color: .orange) { ExamsView() }
            }
            if !model.academic.signedIn {
                Button { model.tab = .activities } label: {
                    HStack {
                        Image(systemName: "person.2.fill").foregroundStyle(.tint)
                        VStack(alignment: .leading, spacing: 4) {
                            Text("第二课堂").font(.headline)
                            Text("活动报名、扫码签到、学时查询").font(.subheadline).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Image(systemName: "chevron.right").foregroundStyle(.tertiary)
                    }.panel()
                }.buttonStyle(.plain)
            }
        }
    }

    private func serviceLink<Destination: View>(_ title: LocalizedStringKey, icon: String, color: Color,
                                                 @ViewBuilder destination: () -> Destination) -> some View {
        NavigationLink {
            destination()
        } label: {
            HStack(spacing: 10) {
                Image(systemName: icon).foregroundStyle(color).font(.title3)
                Text(title).font(.body.weight(.medium))
            }.panel()
        }.buttonStyle(.plain)
    }
}

private struct TodayCard: View {
    @Environment(CampusModel.self) private var model
    @Environment(\.accessibilityReduceTransparency) private var solid
    let now: Date

    var body: some View {
        let schedule = model.cache?.schedule
        let next = schedule?.visible.first { $0.isUpcoming(at: now) }
        VStack(alignment: .leading, spacing: 18) {
            HStack {
                Text(CampusTime.label(now)).font(.subheadline.weight(.medium))
                Spacer()
                if let semester = schedule?.semester, (1...semester.weekCount).contains(semester.week(of: now)) {
                    Text("第 \(semester.week(of: now)) 周").font(.subheadline)
                }
            }
            if !model.academic.signedIn {
                Text("安理助手").font(.largeTitle.bold())
                Text("登录安徽理工大学教务系统，查看今天的课程和最近的考试。")
                    .font(.body).fixedSize(horizontal: false, vertical: true)
                Button { model.login = .academic } label: {
                    Label(model.academic.expired ? "重新登录" : "登录教务系统", systemImage: "person.crop.circle")
                        .font(.headline).padding(.horizontal, 6)
                }
                .controlSize(.large)
                .prominentAction(solid)
                .tint(.white)
                .foregroundStyle(Color(red: 0.03, green: 0.23, blue: 0.43))
            } else if let next {
                VStack(alignment: .leading, spacing: 8) {
                    let today = next.date == CampusTime.dateKey(now)
                    Text(next.inProgress(at: now) ? String(localized: "正在上课") : today ? String(localized: "下一节课") : String(localized: "下一次上课") + " · " + next.dayLabel)
                        .font(.subheadline)
                    Text(next.name).font(.title.bold())
                    Text(next.time).font(.title3.weight(.medium)).monospacedDigit()
                    if !next.location.isEmpty { Label(next.location, systemImage: "mappin.and.ellipse") }
                    if !next.detail.isEmpty { Text(next.detail).font(.subheadline) }
                }
                Button("查看课表") { model.tab = .schedule }.buttonStyle(.bordered).tint(.white)
            } else {
                Text(schedule != nil ? "今天没有待上课程" : model.refreshing ? "正在同步课表…" : "课表尚未同步")
                    .font(.title2.bold())
                if !model.refreshing { Button("刷新日程") { Task { await model.refresh() } }.buttonStyle(.bordered).tint(.white) }
            }
        }
        .padding(22)
        .frame(maxWidth: .infinity, alignment: .leading)
        .foregroundStyle(.white)
        .background(alignment: .bottomTrailing) {
            Image("Seal").renderingMode(.template).resizable().scaledToFit().frame(width: 216, height: 216)
                .foregroundStyle(.white).opacity(0.09).offset(x: 45, y: 58).accessibilityHidden(true)
        }
        .background(LinearGradient(colors: [Color(red: 0.04, green: 0.37, blue: 0.63), Color(red: 0.03, green: 0.17, blue: 0.36)],
                                   startPoint: .topLeading, endPoint: .bottomTrailing))
        .clipShape(RoundedRectangle(cornerRadius: 30, style: .continuous))
    }
}
