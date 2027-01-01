import SwiftUI
import EventKit

struct CalendarButton: View {
    let events: [StudyEvent]
    let exams: Bool
    @State private var working = false
    @State private var result: String?

    var body: some View {
        Button {
            guard !working else { return }
            working = true
            Task {
                defer { working = false }
                do {
                    let count = try await CalendarExport.save(events, exams: exams)
                    result = count > 0 ? String(localized: "已添加或更新 \(count) 项日程。") : String(localized: "没有需要更新的日程。")
                } catch { result = error.localizedDescription }
            }
        } label: {
            if working { ProgressView() }
            else { Label("添加到日历", systemImage: "calendar.badge.plus") }
        }
        .disabled(working || events.isEmpty)
        .alert("系统日历", isPresented: Binding(get: { result != nil }, set: { if !$0 { result = nil } })) {
            Button("好", role: .cancel) {}
        } message: { Text(result ?? "") }
    }
}

@MainActor
private enum CalendarExport {
    static func save(_ events: [StudyEvent], exams: Bool) async throws -> Int {
        let now = Date()
        let pending = events.filter {
            guard let start = $0.start, let end = $0.end else { return false }
            return end > start && (!exams || (!$0.finished && start > now))
        }
        guard let first = pending.compactMap(\.start).min(), let last = pending.compactMap(\.end).max() else { return 0 }
        let store = EKEventStore()
        guard try await store.requestFullAccessToEvents() else {
            throw ServiceError.rejected(String(localized: "请在系统设置中允许访问日历，以便添加和去重。"))
        }
        guard let calendar = store.defaultCalendarForNewEvents, calendar.allowsContentModifications else {
            throw ServiceError.rejected(String(localized: "请先在系统日历中设置可写的默认日历。"))
        }
        let link = URL(string: exams ? "austhelper://exams" : "austhelper://classes")
        let predicate = store.predicateForEvents(withStart: first, end: last, calendars: [calendar])
        let existing = store.events(matching: predicate).filter { $0.url == link }
        let alarms: [TimeInterval] = exams ? [-86400, -3600, -900, -300] : []
        var count = 0
        for item in pending {
            guard let start = item.start, let end = item.end else { continue }
            let title = exams ? "[考试] " + item.name : item.name
            let match = existing.first {
                $0.title == title && $0.startDate == start && $0.endDate == end && (exams || ($0.location ?? "") == item.location)
            }
            if let match, (match.notes ?? "") == item.detail, (match.location ?? "") == item.location,
               !exams || (match.alarms ?? []).map(\.relativeOffset).sorted() == alarms { continue }
            let event = match ?? EKEvent(eventStore: store)
            event.calendar = calendar
            event.title = title
            event.startDate = start
            event.endDate = end
            event.timeZone = CampusTime.calendar.timeZone
            event.url = link
            event.location = item.location
            event.notes = item.detail
            if exams { event.alarms = alarms.map { EKAlarm(relativeOffset: $0) } }
            try store.save(event, span: .thisEvent, commit: false)
            count += 1
        }
        if count > 0 { try store.commit() }
        return count
    }
}
