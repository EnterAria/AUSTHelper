import SwiftUI

struct TodayView: View {
    @Environment(CampusModel.self) private var model
    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric(relativeTo: .subheadline) private var shortcutWidth: CGFloat = 70
    @State private var scan = false

    var body: some View {
        TimelineView(.everyMinute) { clock in
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    TodayCard(now: clock.date)
                    if model.academic.session != nil {
                        SyncStatus(error: model.scheduleError ?? model.examError,
                                   updated: model.scheduleError == nil ? model.cache?.examsUpdated : model.cache?.scheduleUpdated)
                        agenda(clock.date)
                    }
                    services
                    activities
                }
                .frame(maxWidth: 760)
                .padding(.horizontal, 18)
                .padding(.vertical, 10)
                .frame(maxWidth: .infinity)
            }
            .background(Color(uiColor: .systemGroupedBackground))
        }
        .navigationTitle("安理助手")
        .toolbarTitleDisplayMode(.inlineLarge)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { model.tab = .account } label: { AvatarView(size: 32) }.accessibilityLabel("我的账号")
            }
        }
        .sheet(isPresented: $scan) { AttendanceView(expectedID: nil) }
        .refreshable { await model.refresh() }
    }

    @ViewBuilder
    private func agenda(_ now: Date) -> some View {
        let events = model.cache?.schedule?.visible ?? []
        let today = events.filter { $0.date == CampusTime.dateKey(now) && $0.isUpcoming(at: now) }
        if today.count > 1 {
            Button { model.tab = .schedule } label: {
                VStack(alignment: .leading, spacing: 12) {
                    Text("稍后课程").font(.headline)
                    ForEach(today.dropFirst()) { event in
                        Divider()
                        EventRow(event: event, now: now)
                    }
                }.panel()
            }.buttonStyle(.plain)
        }
        if let exam = model.cache?.exams?.first(where: { $0.isUpcoming(at: now) }) {
            NavigationLink {
                ExamsView()
            } label: {
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        Label("最近考试", systemImage: "calendar.badge.clock").font(.headline)
                        Spacer()
                        if let start = exam.start, start > now {
                            Text(start, style: .relative).font(.subheadline).foregroundStyle(.orange)
                        }
                        Image(systemName: "chevron.right").foregroundStyle(.tertiary)
                    }
                    Divider()
                    EventRow(event: exam, exam: true, now: now)
                }.panel()
            }.buttonStyle(.plain)
        }
    }

    private var services: some View {
        VStack(spacing: 10) {
            HStack {
                Text("教务服务").font(.title3.bold())
                Spacer()
                Button { model.showStudy() } label: {
                    HStack(spacing: 4) {
                        Text("全部")
                        Image(systemName: "chevron.right").font(.caption.bold())
                    }
                }.font(.subheadline).frame(minHeight: 36)
            }
            ViewThatFits(in: .horizontal) {
                shortcuts(columns: 4).frame(minWidth: 4 * shortcutWidth)
                shortcuts(columns: typeSize.isAccessibilitySize ? 1 : 2)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 18)
            .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 22))
        }
    }

    private func shortcuts(columns: Int) -> some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 0), count: columns), spacing: 16) {
            ForEach([StudyRoute.grades, .rooms, .plan, .exams], id: \.self) { route in
                NavigationLink {
                    route.destination
                } label: {
                    VStack(spacing: 9) {
                        CampusIcon(symbol: route.icon, color: route.color, size: 46)
                        Text(route.title).font(.subheadline.weight(.medium)).multilineTextAlignment(.center)
                    }
                    .frame(maxWidth: .infinity)
                    .contentShape(Rectangle())
                }.buttonStyle(.plain)
            }
        }
    }

    private var activities: some View {
        VStack(spacing: 10) {
            HStack {
                Text("第二课堂").font(.title3.bold())
                Spacer()
                Button {
                    if model.activities.signedIn { scan = true }
                    else { model.login = .activities }
                } label: {
                    Label("扫码签到", systemImage: "qrcode.viewfinder").font(.subheadline)
                }.frame(minHeight: 36)
            }
            VStack(spacing: 0) {
                Button { model.showSquare() } label: {
                    CampusRow(title: "活动广场", symbol: "safari.fill", color: .blue)
                }
                Divider().padding(.leading, 66)
                NavigationLink {
                    ActivityRecordView().id(model.activities.owner)
                } label: {
                    CampusRow(title: "学时与二课成绩", symbol: "medal.fill", color: .orange)
                }
            }
            .buttonStyle(.plain)
            .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 22))
        }
    }
}

struct CampusIcon: View {
    let symbol: String
    let color: Color
    var size: CGFloat = 38

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: size * 0.49, weight: .semibold))
            .foregroundStyle(color)
            .frame(width: size, height: size)
            .background(color.opacity(0.13), in: RoundedRectangle(cornerRadius: size * 0.34))
            .accessibilityHidden(true)
    }
}

struct CampusRow: View {
    let title: LocalizedStringKey
    let symbol: String
    let color: Color

    var body: some View {
        HStack(spacing: 12) {
            CampusIcon(symbol: symbol, color: color)
            Text(title).font(.body.weight(.medium))
            Spacer()
            Image(systemName: "chevron.right").font(.footnote.bold()).foregroundStyle(.tertiary)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 13)
        .contentShape(Rectangle())
    }
}

private struct TodayCard: View {
    @Environment(CampusModel.self) private var model
    @Environment(\.accessibilityReduceTransparency) private var solid
    let now: Date

    var body: some View {
        let schedule = model.cache?.schedule
        let next = schedule?.visible.first { $0.isUpcoming(at: now) }
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Label(CampusTime.label(now), systemImage: "calendar")
                Spacer()
                if let semester = schedule?.semester, (1...semester.weekCount).contains(semester.week(of: now)) {
                    Text("第 \(semester.week(of: now)) 周")
                }
            }.font(.subheadline.weight(.medium))
            if !model.academic.signedIn {
                VStack(alignment: .leading, spacing: 7) {
                    Text("今日课表").font(.title.bold())
                    Text("登录后查看课程、教室和考试安排。")
                        .font(.subheadline).fixedSize(horizontal: false, vertical: true)
                }
                action(model.academic.expired ? "重新登录" : "登录教务系统") { model.login = .academic }
            } else if let next {
                VStack(alignment: .leading, spacing: 7) {
                    let today = next.date == CampusTime.dateKey(now)
                    Text(next.inProgress(at: now) ? String(localized: "正在上课") : today ? String(localized: "下一节课") : String(localized: "下一次上课") + " · " + next.dayLabel)
                        .font(.subheadline)
                    Text(next.name).font(.title.bold())
                    Text([next.time, next.location].filter { !$0.isEmpty }.joined(separator: "  ·  "))
                        .font(.headline.monospacedDigit())
                    if !next.detail.isEmpty { Text(next.detail).font(.subheadline) }
                }
                action("查看课表") { model.tab = .schedule }
            } else {
                Text(schedule != nil ? "今天没有待上课程" : model.refreshing ? "正在同步课表…" : "课表尚未同步")
                    .font(.title2.bold())
                if schedule != nil {
                    action("查看课表") { model.tab = .schedule }
                } else if !model.refreshing {
                    action("刷新日程") { Task { await model.refresh() } }
                }
            }
        }
        .padding(22)
        .frame(maxWidth: .infinity, alignment: .leading)
        .foregroundStyle(.white)
        .background(alignment: .bottomTrailing) {
            Image("Seal").renderingMode(.template).resizable().scaledToFit().frame(width: 204, height: 204)
                .foregroundStyle(.white).opacity(0.135).offset(x: 42, y: 44).accessibilityHidden(true)
        }
        .background(LinearGradient(colors: [Color(red: 0.10, green: 0.40, blue: 0.84), Color(red: 0.04, green: 0.18, blue: 0.46)],
                                   startPoint: .topLeading, endPoint: .bottomTrailing))
        .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
    }

    private func action(_ title: LocalizedStringKey, perform: @escaping () -> Void) -> some View {
        Button(action: perform) {
            HStack(spacing: 9) {
                Text(title)
                Image(systemName: "arrow.right")
            }.font(.subheadline.bold()).padding(.horizontal, 4)
        }
        .controlSize(.large)
        .prominentAction(solid)
        .tint(.white)
        .foregroundStyle(Color(red: 0.04, green: 0.18, blue: 0.46))
    }
}
