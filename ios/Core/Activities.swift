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
    let cancellation: Int
    let rejection: String
    let team: Bool
    let materialsRequired: Bool
    let attendance: Int
    let scanEnabled: Bool
    let workRequirement: Int
    let submitted: Bool
    let files: [ActivityFile]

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
        enrolledCount = Int(row.text("joinMemberCount", "enrollCount")) ?? 0
        limit = row.int("peopleLimit")
        full = row.bool("isfull") == true || (limit > 0 && enrolledCount >= limit)
        status = row.int("status") > 0 ? row.int("status") : row.int("activityStatus")
        cancellation = row.int("cancelStatus")
        rejection = row.text("applyRejectReason", "auditRejectReason")
        // Participant detail also returns 3 for visitors with no application.
        let state = row.int("applyStatus")
        application = state == 3 && rejection.isEmpty && row.text("applyId").isEmpty ? 0 : state
        team = row.int("signType") == 2
        materialsRequired = row.int("enrollMaterial") == 1
        attendance = row.int("attendanceType")
        let ways = row.text("signWay").split(separator: ",")
        scanEnabled = row.int("signSwitch") != 0 && (ways.contains("1") || ways.contains("2"))
        workRequirement = Int(row.text("isSubmitWork")) ?? 2
        submitted = row.int("isPostHomework") == 1
        files = row.list("attachment").compactMap(ActivityFile.init)
    }

    private static func date(_ milliseconds: Double) -> Date? {
        milliseconds > 0 ? Date(timeIntervalSince1970: milliseconds / 1000) : nil
    }

    var enrolled: Bool { application == 2 && cancellation != 2 }
    var canScan: Bool { enrolled && (5...8).contains(status) && scanEnabled && attendance != 4 }
    var canSubmit: Bool { enrolled && (7...9).contains(status) && !submitted && workRequirement != 2 }
    var canViewWork: Bool { enrolled && status > 5 && submitted }
    func canCancel(at now: Date) -> Bool {
        (1...2).contains(application) && cancellation == 0 && !team && (5...6).contains(status)
            && (start?.timeIntervalSince(now) ?? 0) >= 3600
    }
    var statusText: String {
        if cancellation == 1 { return NSLocalizedString("取消报名待审核", comment: "") }
        if cancellation == 2 { return NSLocalizedString("已取消报名", comment: "") }
        if cancellation == 3 { return NSLocalizedString("取消申请被驳回", comment: "") }
        if application == 1 { return NSLocalizedString("待审核", comment: "") }
        if enrolled { return NSLocalizedString("已报名", comment: "") }
        if application == 3 { return NSLocalizedString("报名被驳回", comment: "") }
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
        application == 0 && cancellation == 0 && !materialsRequired && !full && status == 5 && (enrollStart ?? .distantPast) <= now && now <= (enrollEnd ?? .distantFuture)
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
    enum Scope { case square, mine, homework }
    var scope: Scope = .square
    var mine: Bool { scope == .mine }
    var search = ""
    var status = ""
    var sort = 1

    var codes: String {
        if !status.isEmpty { return status }
        return mine ? "1,2,3,4,5,6,7,8,9,10,11,12" : "4,5,6,7"
    }
}

struct ActivityFile {
    let id: Int
    let name: String
    let url: String
    let size: Int
    let type: Int

    init?(_ row: Record) {
        guard let url = row.text("url").nonempty else { return nil }
        self.url = url
        id = row.int("id")
        name = row.text("name").nonempty ?? NSLocalizedString("附件", comment: "")
        size = row.int("size")
        type = row.int("type")
    }

    var link: URL? {
        guard let link = URL(string: url), link.scheme?.lowercased() == "https",
              link.host != nil, link.user == nil, link.password == nil else { return nil }
        return link
    }

    var fields: [String: Any] { ["id": id, "name": name, "url": url, "size": size, "type": type] }
}

struct ActivityWork {
    var text = ""
    var files: [ActivityFile] = []
    var valid: Bool { !text.trimmed.isEmpty && text.utf16.count <= 300 && files.count <= 9 }
}

struct WorkUpload {
    let name: String
    let data: Data
    let type: Int
    let path: String
    let contentType: String

    init(_ url: URL) throws {
        let suffix = url.pathExtension.lowercased()
        let error = ServiceError.rejected(NSLocalizedString("请检查文件类型和大小，最多可添加 9 个附件。", comment: ""))
        guard url.isFileURL, !["php", "html", "py", "js", "ts", "apk"].contains(suffix),
              suffix.range(of: "^[a-z0-9]{0,12}$", options: .regularExpression) != nil else { throw error }
        let access = url.startAccessingSecurityScopedResource()
        defer { if access { url.stopAccessingSecurityScopedResource() } }
        let file = try FileHandle(forReadingFrom: url)
        defer { try? file.close() }
        let limit = 5 * 1024 * 1024
        guard let bytes = try file.read(upToCount: limit + 1), !bytes.isEmpty, bytes.count <= limit else { throw error }
        data = bytes
        name = url.lastPathComponent
        let ext = suffix.isEmpty ? "" : "." + suffix
        path = "activity/\(Int(Date().timeIntervalSince1970 * 1000))/\(UUID().uuidString)\(ext)"
        switch suffix {
        case "png", "gif", "jpg", "jpeg", "heic", "webp":
            type = 1
            contentType = "image/" + (suffix == "jpg" ? "jpeg" : suffix)
        case "doc", "docx": type = 3; contentType = "application/octet-stream"
        case "xls", "xlsx": type = 4; contentType = "application/octet-stream"
        case "pdf": type = 5; contentType = "application/pdf"
        default: type = 6; contentType = "application/octet-stream"
        }
    }
}

struct ActivityNotice {
    let text: String
    let date: Date?
}

struct AttendanceEntry {
    let checkIn: Bool
    let added: Bool
    let date: Date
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
