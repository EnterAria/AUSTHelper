import SwiftUI

struct ScheduleView: View {
    @Environment(CampusModel.self) private var model
    @Environment(\.dynamicTypeSize) private var textSize
    @State private var week = 1
    @State private var listMode = false
    @State private var showingPeriods = false
    @State private var selected: StudyEvent?

    var body: some View {
        Group {
            if let schedule = model.cache?.schedule {
                Group {
                    if listMode || textSize.isAccessibilitySize {
                        weeklyList(schedule)
                    } else {
                        TimetableGrid(schedule: schedule, week: $week, selected: $selected)
                    }
                }
                    .safeAreaInset(edge: .top, spacing: 0) {
                        WeekControls(week: $week, semester: schedule.semester)
                    }
                    .onChange(of: schedule.semester, initial: true) {
                        week = min(max(1, schedule.semester.week(of: Date())), schedule.semester.weekCount)
                    }
                    .toolbar {
                        ToolbarItemGroup(placement: .topBarTrailing) {
                            if !textSize.isAccessibilitySize {
                                Button { listMode.toggle() } label: {
                                    Label(listMode ? "周视图" : "列表视图", systemImage: listMode ? "square.grid.3x3" : "list.bullet")
                                }
                            }
                            Button { showingPeriods = true } label: { Label("作息时间", systemImage: "clock") }
                            CalendarButton(events: schedule.visible, exams: false)
                        }
                    }
                    .sheet(isPresented: $showingPeriods) {
                        NavigationStack {
                            List(schedule.periods) { period in
                                LabeledContent("第 \(period.id) 节", value: period.start + " – " + period.end).monospacedDigit()
                            }
                            .navigationTitle("作息时间")
                            .navigationBarTitleDisplayMode(.inline)
                            .toolbar { Button("完成") { showingPeriods = false } }
                        }.presentationDetents([.medium, .large])
                    }
                    .sheet(item: $selected) { event in
                        NavigationStack {
                            List {
                                Section(event.dayLabel + " · 第" + event.periods + "节") { EventRow(event: event) }
                                Section {
                                    Button(schedule.ignored.contains(event.series) ? "恢复课程" : "忽略课程") {
                                        model.toggleIgnored(event)
                                        selected = nil
                                    }
                                } footer: {
                                    Text("本学期相同星期、节次、教师和教室的这门课将同步调整。忽略后，首页、小组件和日历导出会跳过这些课。")
                                }
                            }.navigationTitle("课程详情")
                            .navigationBarTitleDisplayMode(.inline)
                            .toolbar { Button("完成") { selected = nil } }
                        }.presentationDetents([.medium, .large])
                    }
            } else if !model.academic.signedIn {
                SignInPrompt(service: .academic)
            } else if let error = model.scheduleError {
                RetryView(error: error, retry: model.refresh)
            } else { ProgressView("正在同步课表…") }
        }
        .navigationTitle("课程表")
        .toolbarTitleDisplayMode(.inlineLarge)
        .task { await model.refreshIfNeeded() }
    }

    private func weeklyList(_ schedule: Schedule) -> some View {
        let semester = schedule.semester
        let first = CampusTime.offset(semester.monday, days: (week - 1) * 7)
        let grouped = Dictionary(grouping: schedule.events, by: \.date)
        return List {
            Section {
                Text(semester.title).font(.subheadline).foregroundStyle(.secondary)
                SyncStatus(error: model.scheduleError, updated: model.cache?.scheduleUpdated)
            }
            ForEach(0..<7, id: \.self) { offset in
                let day = CampusTime.offset(first, days: offset)
                let events = grouped[CampusTime.dateKey(day)] ?? []
                if day >= semester.start && day <= semester.end {
                    Section {
                        if events.isEmpty {
                            Text("没有课程").font(.subheadline).foregroundStyle(.secondary)
                        }
                        ForEach(events) { event in
                            Button { selected = event } label: {
                                EventRow(event: event, ignored: schedule.ignored.contains(event.series))
                                    .contentShape(Rectangle())
                            }.buttonStyle(.plain)
                                .contextMenu {
                                    Button(schedule.ignored.contains(event.series) ? "恢复课程" : "忽略课程") {
                                        model.toggleIgnored(event)
                                    }
                                }
                        }
                    } header: {
                        let today = CampusTime.calendar.isDateInToday(day)
                        HStack {
                            Text(CampusTime.label(day))
                            if today { Text("今天").foregroundStyle(.tint) }
                        }.font(.subheadline.bold())
                    }
                }
            }
        }
        .refreshable { await model.refresh() }
    }
}

private struct WeekControls: View {
    @Environment(\.accessibilityReduceTransparency) private var solid
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Binding var week: Int
    let semester: Semester

    var body: some View {
        Group {
            if #available(iOS 26, *), !solid {
                GlassEffectContainer(spacing: 12) {
                    controls.buttonStyle(.glass)
                }
            } else {
                controls.buttonStyle(.bordered)
                    .padding(6)
                    .background(Color(uiColor: .secondarySystemGroupedBackground), in: Capsule())
            }
        }.padding(.vertical, 5)
    }

    private var controls: some View {
        HStack(spacing: 12) {
            Button { select(week - 1) } label: { Image(systemName: "chevron.left") }
                .disabled(week <= 1).accessibilityLabel("上一周")
            Menu {
                Button("回到本周") { select(semester.week(of: Date())) }
                Picker("选择周次", selection: $week) {
                    ForEach(1...semester.weekCount, id: \.self) { index in
                        let monday = CampusTime.offset(semester.monday, days: (index - 1) * 7)
                        Text("第 \(index) 周 · \(CampusTime.label(monday, format: "M.d"))").tag(index)
                    }
                }
            } label: {
                HStack {
                    Text("第 \(week) 周").font(.headline.monospacedDigit())
                    Image(systemName: "chevron.down").font(.caption)
                }
            }
            Button { select(week + 1) } label: { Image(systemName: "chevron.right") }
                .disabled(week >= semester.weekCount).accessibilityLabel("下一周")
        }.controlSize(.large)
    }

    private func select(_ index: Int) {
        withAnimation(reduceMotion ? nil : .snappy) { week = max(1, min(index, semester.weekCount)) }
    }
}

struct ExamsView: View {
    @Environment(CampusModel.self) private var model

    var body: some View {
        Group {
            if let exams = model.cache?.exams {
                TimelineView(.everyMinute) { clock in
                    let upcoming = exams.filter { $0.isUpcoming(at: clock.date) }
                    let past = exams.filter { !$0.isUpcoming(at: clock.date) }.reversed()
                    List {
                        SyncStatus(error: model.examError, updated: model.cache?.examsUpdated)
                        if upcoming.isEmpty {
                            ContentUnavailableView("暂无待考科目", systemImage: "calendar.badge.checkmark")
                        } else {
                            Section("即将考试") {
                                ForEach(upcoming) { exam in
                                    VStack(alignment: .leading, spacing: 6) {
                                        EventRow(event: exam, exam: true, now: clock.date)
                                        if let start = exam.start, start > clock.date {
                                            Text("距开考 \(start, style: .relative)").font(.footnote.bold()).foregroundStyle(.orange)
                                        }
                                    }
                                }
                            }
                        }
                        if !past.isEmpty {
                            Section("已结束") {
                                ForEach(past) { exam in EventRow(event: exam, exam: true, now: clock.date) }
                            }
                        }
                    }
                    .refreshable { await model.refresh() }
                    .toolbar { CalendarButton(events: upcoming, exams: true) }
                }
            } else if !model.academic.signedIn {
                SignInPrompt(service: .academic)
            } else if let error = model.examError {
                RetryView(error: error, retry: model.refresh)
            } else { ProgressView("正在同步考试…") }
        }
        .navigationTitle("考试安排")
        .navigationBarTitleDisplayMode(.inline)
        .task { await model.refreshIfNeeded() }
    }
}
