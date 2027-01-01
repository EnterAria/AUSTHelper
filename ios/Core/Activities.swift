import Foundation

struct Activity: Identifiable {
    let id: String
    let name: String
    let category: String
    let hours: Double
    let address: String
    let organizer: String
    let introduction: String
    let contact: String
    let start: Date?
    let end: Date?
    let enrollStart: Date?
    let enrollEnd: Date?
    let enrolledCount: Int
    let limit: Int
    let status: Int
    let application: Int
    let full: Bool

    init?(_ row: Record) {
        guard let id = row.text("id").nonempty, let name = row.text("name").nonempty else { return nil }
        self.id = id
        self.name = name
        category = row.text("classifyName")
        hours = row.number("hours")
        address = row.text("address")
        organizer = row.text("organizationName")
        introduction = row.text("introduce").replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression)
            .replacingOccurrences(of: "&nbsp;", with: " ")
        contact = [row.child("manager")?.text("name") ?? "", row.text("contact")].filter { !$0.isEmpty }.joined(separator: "  ")
        start = Self.date(row.number("startTime"))
        end = Self.date(row.number("endTime"))
        enrollStart = Self.date(row.number("enrollStartTime"))
        enrollEnd = Self.date(row.number("enrollEndTime"))
        enrolledCount = row.int("enrollCount")
        limit = row.int("peopleLimit")
        full = row.bool("isfull") == true || (limit > 0 && enrolledCount >= limit)
        status = row.int("status") > 0 ? row.int("status") : row.int("activityStatus")
        application = row.int("applyStatus")
    }

    private static func date(_ milliseconds: Double) -> Date? {
        milliseconds > 0 ? Date(timeIntervalSince1970: milliseconds / 1000) : nil
    }

    var enrolled: Bool { application == 2 || application == 3 }
    var canCancel: Bool { enrolled && (4...7).contains(status) }
    var canScan: Bool { enrolled && (5...8).contains(status) }
    var statusText: String {
        if enrolled { return application == 2 ? NSLocalizedString("待审核", comment: "") : NSLocalizedString("已报名", comment: "") }
        switch status {
        case 4: return NSLocalizedString("待报名", comment: "")
        case 5: return full ? NSLocalizedString("已满员", comment: "") : NSLocalizedString("报名中", comment: "")
        case 6: return NSLocalizedString("待开始", comment: "")
        case 7: return NSLocalizedString("进行中", comment: "")
        case 8...: return NSLocalizedString("已结束", comment: "")
        default: return NSLocalizedString("暂未开放", comment: "")
        }
    }

    func canEnroll(at now: Date) -> Bool {
        !enrolled && !full && status == 5 && (enrollStart ?? .distantPast) <= now && now <= (enrollEnd ?? .distantFuture)
    }

    static func interval(_ start: Date?, _ end: Date?) -> String {
        guard let first = start ?? end else { return NSLocalizedString("时间待定", comment: "") }
        let label = CampusTime.label(first, format: "yyyy.M.d HH:mm")
        guard let end, end != first else { return label }
        let same = CampusTime.calendar.isDate(first, inSameDayAs: end)
        return label + " – " + CampusTime.label(end, format: same ? "HH:mm" : "yyyy.M.d HH:mm")
    }
}

struct ActivityFilter: Equatable {
    var mine = false
    var search = ""
    var status = ""
    var sort = 1

    var codes: String {
        if !status.isEmpty { return status }
        return mine ? "1,2,3,4,5,6,7,8,9,10,11,12" : "4,5,6,7"
    }
}

struct ActivityPage {
    let items: [Activity]
    let more: Bool
}

struct ActivityRecord {
    let name: String
    let organization: String
    let hours: Double
    let score: Double
    let credit: Double
    let tags: [Tag]
    let marks: [Mark]

    struct Tag {
        let category: String
        let display: String
        let hours: Double
        let goal: Double
    }
    struct Mark {
        let category: String
        let type: String
        let hours: Double
        let hoursGoal: Double
        let score: Double
        let scoreGoal: Double
        let passed: Bool
    }

    init(achievement: Record, transcript: Record) {
        let user = achievement.child("user")
        name = user?.text("name") ?? ""
        organization = [user?.text("collegeName"), user?.text("majorName"), user?.text("className")]
            .compactMap { $0?.nonempty }.joined(separator: " · ")
        hours = user?.number("hours") ?? 0
        score = user?.number("score") ?? 0
        credit = user?.number("credit") ?? 0
        tags = achievement.list("tags").map {
            Tag(category: $0.text("name"), display: $0.text("showUserValue"), hours: $0.number("userValue"), goal: $0.number("minHours"))
        }
        marks = transcript.list("list").map {
            Mark(category: $0.text("classifyName"), type: $0.text("name"), hours: $0.number("rtHours"),
                 hoursGoal: $0.number("minHours"), score: $0.number("rtScore"), scoreGoal: $0.number("minScore"),
                 passed: $0.bool("isQualified") == true)
        }
    }
}

struct AttendanceCode {
    let activityID: String
    let userID: String
    let type: String
    let sp: String

    init?(_ raw: String) {
        let text = raw.trimmed.replacingOccurrences(of: "?yiban=yiban_scan_result", with: "")
        guard text.hasPrefix("qutuo://"), let url = URLComponents(string: text),
              let items = url.queryItems else { return nil }
        let action = (url.host ?? "") + url.path
        if action.contains("sign") {
            type = "2"
        } else if action.contains("waitSign") {
            type = "1"
        } else { return nil }
        func value(_ name: String) -> String { items.first { $0.name == name }?.value ?? "" }
        guard !value("activityId").trimmed.isEmpty else { return nil }
        activityID = value("activityId")
        userID = value("userId")
        sp = value("sp")
    }
}
