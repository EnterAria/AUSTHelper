import SwiftUI
import WidgetKit

@main
struct StudyWidgets: WidgetBundle {
    var body: some Widget {
        ClassWidget()
        ExamWidget()
    }
}

private struct AgendaEntry: TimelineEntry {
    let date: Date
    let event: StudyEvent?
    let hasSchedule: Bool
}

private struct AgendaProvider: TimelineProvider {
    let exams: Bool

    func placeholder(in context: Context) -> AgendaEntry {
        AgendaEntry(date: Date(), event: nil, hasSchedule: true)
    }

    func getSnapshot(in context: Context, completion: @escaping (AgendaEntry) -> Void) {
        completion(entries()[0])
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<AgendaEntry>) -> Void) {
        completion(Timeline(entries: entries(), policy: .after(Date().addingTimeInterval(6 * 3600))))
    }

    private func entries() -> [AgendaEntry] {
        let now = Date()
        guard let file = WidgetSchedule.file,
              let data = try? Data(contentsOf: file),
              let model = try? JSONDecoder().decode(WidgetSchedule.self, from: data) else {
            return [AgendaEntry(date: now, event: nil, hasSchedule: false)]
        }
        let events = (exams ? model.exams : model.classes).filter { $0.isUpcoming(at: now) }
        let boundaries = events.prefix(12).flatMap { [$0.start, $0.end].compactMap { $0 } }.filter { $0 > now }
        return ([now] + Set(boundaries).sorted()).map { date in
            AgendaEntry(date: date, event: events.first { $0.isUpcoming(at: date) }, hasSchedule: true)
        }
    }
}

private struct ClassWidget: Widget {
    var body: some WidgetConfiguration { agendaConfiguration(exams: false) }
}

private struct ExamWidget: Widget {
    var body: some WidgetConfiguration { agendaConfiguration(exams: true) }
}

@MainActor
private func agendaConfiguration(exams: Bool) -> some WidgetConfiguration {
    StaticConfiguration(kind: exams ? "AUSTExams" : "AUSTClasses", provider: AgendaProvider(exams: exams)) { entry in
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Image(systemName: exams ? "calendar.badge.clock" : "book.fill")
                Text(entry.event?.inProgress(at: entry.date) == true ? "进行中" : exams ? "最近考试" : "下一节课")
            }.font(.caption.bold()).foregroundStyle(exams ? Color.orange : Color.blue).widgetAccentable()
            Spacer(minLength: 0)
            if let item = entry.event {
                Text(item.name).font(.headline).lineLimit(2).privacySensitive()
                Text(item.dayLabel).font(.caption)
                Text(item.time).font(.subheadline.monospacedDigit())
                if !item.location.isEmpty { Text(item.location).font(.caption).lineLimit(1).privacySensitive() }
            } else {
                Text(entry.hasSchedule ? exams ? "暂无考试" : "暂无课程" : "打开安理助手同步日程")
                    .font(.subheadline)
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .containerBackground(.background, for: .widget)
        .widgetURL(URL(string: exams ? "austhelper://exams" : "austhelper://classes"))
    }
    .configurationDisplayName(exams ? "考试安排" : "课程表")
    .description(exams ? "显示最近一场考试的时间和地点。" : "显示正在上或即将开始的课程。")
    .supportedFamilies([.systemSmall, .systemMedium])
}
