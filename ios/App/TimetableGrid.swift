import SwiftUI

struct TimetableGrid: View {
    @Environment(CampusModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ScaledMetric(relativeTo: .caption) private var rowHeight: CGFloat = 68
    let schedule: Schedule
    @Binding var week: Int
    @Binding var selected: StudyEvent?

    private var first: Date { CampusTime.offset(schedule.semester.monday, days: (week - 1) * 7) }
    private var dates: [Date] { (0..<7).map { CampusTime.offset(first, days: $0) } }

    var body: some View {
        let grouped = Dictionary(grouping: schedule.events, by: \.date)
        VStack(spacing: 6) {
            SyncStatus(error: model.scheduleError, updated: model.cache?.scheduleUpdated)
                .padding(.horizontal)
            HStack(spacing: 3) {
                Text(CampusTime.label(first, format: "MMM"))
                    .font(.caption.bold()).foregroundStyle(.secondary).frame(width: 42)
                ForEach(dates, id: \.self) { date in
                    let isToday = CampusTime.calendar.isDateInToday(date)
                    VStack(spacing: 4) {
                        Text(CampusTime.label(date, format: "EEEEE")).font(.caption2)
                        Text(String(CampusTime.calendar.component(.day, from: date))).font(.subheadline.bold())
                    }
                    .foregroundStyle(isToday ? Color.white : Color.primary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 7)
                    .background(isToday ? Color.accentColor : Color.clear, in: Capsule())
                    .accessibilityLabel(CampusTime.label(date))
                }
            }
            ScrollView {
                HStack(alignment: .top, spacing: 3) {
                    VStack(spacing: 0) {
                        ForEach(schedule.periods) { period in
                            VStack(spacing: 4) {
                                Text(String(period.id)).font(.caption.bold())
                                Text(period.start).foregroundStyle(.secondary)
                                Text(period.end).foregroundStyle(.secondary)
                            }
                            .font(.caption2.monospacedDigit()).minimumScaleFactor(0.7)
                            .frame(width: 42, height: rowHeight)
                        }
                    }
                    ForEach(dates, id: \.self) { date in
                        column(grouped[CampusTime.dateKey(date)] ?? [])
                    }
                }
            }.refreshable { await model.refresh() }
        }
        .padding(.horizontal, 5)
        .background(Color(uiColor: .systemGroupedBackground))
        .simultaneousGesture(DragGesture(minimumDistance: 32).onEnded { drag in
            let delta = drag.translation
            guard abs(delta.width) > 60, abs(delta.width) > abs(delta.height) * 2 else { return }
            let target = week + (delta.width < 0 ? 1 : -1)
            guard (1...schedule.semester.weekCount).contains(target) else { return }
            withAnimation(reduceMotion ? nil : .snappy) { week = target }
        })
    }

    // Overlay events on the period rows. Conflicting classes stay accessible in a shared menu.
    private func column(_ events: [StudyEvent]) -> some View {
        let blocks = ClassBlock.group(events, periods: schedule.periods)
        return VStack(spacing: 0) {
            ForEach(schedule.periods) { _ in
                RoundedRectangle(cornerRadius: 9)
                    .fill(Color(uiColor: .secondarySystemGroupedBackground))
                    .padding(.vertical, 1.5)
                    .frame(height: rowHeight)
            }
        }
        .frame(maxWidth: .infinity)
        .overlay(alignment: .top) {
            ForEach(blocks, id: \.first) { block in
                Group {
                    if block.events.count == 1 {
                        let item = block.events[0]
                        Button { selected = item } label: { card(item, count: 1) }
                            .contextMenu {
                                Button(schedule.ignored.contains(item.series) ? "恢复课程" : "忽略课程") {
                                    model.toggleIgnored(item)
                                }
                            }
                    } else {
                        Menu {
                            ForEach(block.events) { item in
                                Button(item.name + " · " + item.time) { selected = item }
                            }
                        } label: { card(block.events[0], count: block.events.count) }
                    }
                }
                .buttonStyle(.plain)
                .frame(height: rowHeight * CGFloat(block.last - block.first + 1) - 3)
                .offset(y: rowHeight * CGFloat(block.first) + 1.5)
            }
        }
    }

    private func card(_ item: StudyEvent, count: Int) -> some View {
        let ignored = schedule.ignored.contains(item.series)
        let palette: [Color] = [.blue, .teal, .indigo, .purple, .orange]
        let color = ignored ? Color.secondary : palette[item.name.utf8.reduce(0) { $0 + Int($1) } % palette.count]
        return VStack(alignment: .leading, spacing: 3) {
            Text(item.name).font(.caption.bold()).lineLimit(4).strikethrough(ignored)
            if count > 1 { Text("+\(count - 1)").bold().foregroundStyle(color) }
            if !item.location.isEmpty { Text(item.location).lineLimit(3) }
            if !item.detail.isEmpty { Text(item.detail).lineLimit(2).foregroundStyle(.secondary) }
        }
        .font(.caption2)
        .minimumScaleFactor(0.85)
        .padding(.vertical, 5).padding(.horizontal, 3)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(color.opacity(0.20), in: RoundedRectangle(cornerRadius: 9))
        .clipped()
        .accessibilityLabel([item.name, item.dayLabel, item.time, item.location, item.detail].joined(separator: " "))
    }
}

private struct ClassBlock {
    let first: Int
    var last: Int
    var events: [StudyEvent]

    static func group(_ events: [StudyEvent], periods: [Period]) -> [ClassBlock] {
        var blocks: [ClassBlock] = []
        for item in events.sorted(by: { ($0.firstPeriod ?? 0) < ($1.firstPeriod ?? 0) }) {
            guard let first = periods.firstIndex(where: { $0.id == item.firstPeriod }),
                  let last = periods.firstIndex(where: { $0.id == item.lastPeriod }) else { continue }
            let tail = blocks.count - 1
            if tail >= 0, blocks[tail].last >= first {
                blocks[tail].last = max(blocks[tail].last, last)
                blocks[tail].events.append(item)
            } else {
                blocks.append(ClassBlock(first: first, last: last, events: [item]))
            }
        }
        return blocks
    }
}
