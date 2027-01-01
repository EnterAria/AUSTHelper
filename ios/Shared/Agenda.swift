import Foundation

enum CampusTime {
    static let calendar: Calendar = {
        var value = Calendar(identifier: .gregorian)
        value.timeZone = TimeZone(identifier: "Asia/Shanghai")!
        value.firstWeekday = 2
        return value
    }()

    static func day(_ text: String) -> Date? {
        let parts = text.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3, text.count == 10,
              let date = calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2])),
              dateKey(date) == text else { return nil }
        return date
    }

    static func dateKey(_ date: Date) -> String {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", parts.year!, parts.month!, parts.day!)
    }

    static func weekday(_ date: Date) -> Int {
        (calendar.component(.weekday, from: date) + 5) % 7
    }

    static func offset(_ date: Date, days: Int) -> Date {
        calendar.date(byAdding: .day, value: days, to: date)!
    }

    static func clock(_ text: String, on date: Date) -> Date? {
        let fields = text.split(separator: ":")
        guard fields.count >= 2, let hour = Int(fields[0]), let minute = Int(fields[1]),
              (0..<24).contains(hour), (0..<60).contains(minute) else { return nil }
        return calendar.date(bySettingHour: hour, minute: minute, second: 0, of: date)
    }

    static func time(_ date: Date) -> String {
        String(format: "%02d:%02d", calendar.component(.hour, from: date), calendar.component(.minute, from: date))
    }

    static func label(_ date: Date, format: String = "M月d日 EEEE") -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale.current
        formatter.timeZone = calendar.timeZone
        if format == "M月d日 EEEE" {
            formatter.setLocalizedDateFormatFromTemplate("MMMMdEEEE")
        } else if format == "M月d日 HH:mm" {
            formatter.setLocalizedDateFormatFromTemplate("MdHHmm")
        } else {
            formatter.dateFormat = format
        }
        return formatter.string(from: date)
    }
}

struct StudyEvent: Codable, Identifiable, Hashable {
    let name: String
    let location: String
    let detail: String
    let date: String
    let start: Date?
    let end: Date?
    let finished: Bool
    let firstPeriod: Int?
    let lastPeriod: Int?
    let series: String

    var periods: String {
        guard let firstPeriod, let lastPeriod else { return "" }
        return firstPeriod == lastPeriod ? String(firstPeriod) : "\(firstPeriod)–\(lastPeriod)"
    }

    var id: String { "\(date)|\(series)|\(time)" }
    var time: String {
        guard let start else { return NSLocalizedString("时间待定", comment: "") }
        return CampusTime.time(start) + (end.map { " – " + CampusTime.time($0) } ?? "")
    }
    var dayLabel: String {
        guard let day = CampusTime.day(date) else { return NSLocalizedString("日期待定", comment: "") }
        return CampusTime.label(day)
    }
    func isUpcoming(at now: Date) -> Bool {
        guard !finished else { return false }
        if let boundary = end ?? start { return boundary > now }
        return date.isEmpty || date >= CampusTime.dateKey(now)
    }
    func inProgress(at now: Date) -> Bool {
        guard let start, let end else { return false }
        return !finished && start <= now && now < end
    }

    static func sortedUnique(_ events: [StudyEvent]) -> [StudyEvent] {
        var seen = Set<String>()
        return events.filter { seen.insert($0.id).inserted }.sorted {
            if $0.date.isEmpty != $1.date.isEmpty { return $1.date.isEmpty }
            return ($0.date, $0.start ?? .distantFuture, $0.name) < ($1.date, $1.start ?? .distantFuture, $1.name)
        }
    }
}

struct WidgetSchedule: Codable {
    let classes: [StudyEvent]
    let exams: [StudyEvent]

    static var file: URL? {
        #if os(iOS)
        guard let group = Bundle.main.object(forInfoDictionaryKey: "AUSTAppGroup") as? String,
              !group.isEmpty else { return nil }
        return FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group)?
            .appendingPathComponent("next-events.json")
        #else
        return nil
        #endif
    }
}
