import Foundation
import CryptoKit

enum Service: String, Identifiable {
    case academic
    case activities
    var id: String { rawValue }
    var name: String { self == .academic ? NSLocalizedString("教务系统", comment: "") : NSLocalizedString("第二课堂", comment: "") }

    func login(account: String, password: String, key: String) async throws -> Session {
        switch self {
        case .academic:
            guard !key.isEmpty else { throw ServiceError.missingKey }
            let fields = ["user_code": account, "passwd": Data(password.utf8).base64EncodedString()]
            let reply = try await MobileAPI.send("/login", fields, token: "", secret: key)
            let data = try Record.object(reply)
            guard let user = data.child("user_info"), let token = data.text("token").nonempty,
                  let secret = data.text("secret").nonempty else { throw ServiceError.malformed }
            var result = Session(account: account, name: user.text("user_name"), token: token)
            result.secret = secret
            result.college = user.text("depart_name")
            let types = user.list("biz_type_infos")
            let identity = data.text("cur_identity").nonempty ?? "0"
            result.business = types.first?.text("id") ?? ""
            result.campus = types.first?.text("campus_id") ?? ""
            if result.business.isEmpty || result.campus.isEmpty {
                let extra = try? await MobileAPI(session: result).rows("/common/get-biz-types", ["identity": identity], business: false).first
                result.business = extra?.text("id").nonempty ?? result.business
                result.campus = extra?.text("campus_id").nonempty ?? result.campus
            }
            return result
        case .activities:
            let data = try await ActivityAPI(token: "").request("token", [
                "schoolCode": "10361", "code": account, "password": password
            ], post: true)
            guard let token = data.text("access_token").nonempty else { throw ServiceError.malformed }
            let info = try? await ActivityAPI(token: token).request("student/user/my/info", ["id": ""])
            return Session(account: account, name: info?.text("name") ?? "", token: token)
        }
    }
}

struct Session: Codable {
    var owner = UUID()
    let account: String
    let name: String
    let token: String
    var secret = ""
    var campus = ""
    var business = ""
    var college = ""
    var savedPassword: String?
}

private enum HTTP {
    static let client: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.urlCache = nil
        configuration.httpCookieStorage = nil
        configuration.urlCredentialStorage = nil
        configuration.timeoutIntervalForRequest = 20
        return URLSession(configuration: configuration)
    }()

    static func send(_ url: String, body: String?, header: String, token: String) async throws -> Record {
        guard let target = URL(string: url) else { throw ServiceError.malformed }
        var request = URLRequest(url: target)
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        if !token.isEmpty { request.setValue(token, forHTTPHeaderField: header) }
        if let body {
            request.httpMethod = "POST"
            request.httpBody = Data(body.utf8)
        }
        let (data, response) = try await client.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw ServiceError.malformed }
        if http.statusCode == 401 && !token.isEmpty { throw ServiceError.expired }
        guard (200...299).contains(http.statusCode) else {
            throw ServiceError.rejected("服务暂不可用（HTTP \(http.statusCode)）。")
        }
        return try Record.object(data)
    }
}

struct MobileAPI {
    let session: Session

    // Match MobileJwClient's sorted UTF-8 values and leading '&' on the wire.
    static func body(_ parameters: [String: String], secret: String, timestamp: Int64, random: Int) -> String {
        let values = parameters.keys.sorted().compactMap { parameters[$0] }
        let signing = ([secret] + values + [String(timestamp), String(random)]).joined(separator: "|")
        let digest = Insecure.MD5.hash(data: Data(signing.utf8))
        var fields = parameters
        fields["sign"] = digest.map { String(format: "%02X", $0) }.joined()
        fields["timestamp"] = String(timestamp)
        fields["random"] = String(random)
        return fields.keys.sorted().map { "&\($0)=\(fields[$0]!)" }.joined()
    }

    static func send(_ path: String, _ fields: [String: String], token: String, secret: String) async throws -> Data {
        let body = body(fields, secret: secret, timestamp: Int64(Date().timeIntervalSince1970 * 1000),
                        random: Int.random(in: 0..<100000))
        let reply = try await HTTP.send("https://jwglyd.aust.edu.cn/app-ws/ws/app-service" + path,
                                        body: body, header: "token", token: token)
        guard reply.text("err_code") == "00000" else {
            throw ServiceError.rejected(reply.text("err_msg"))
        }
        guard let data = Data(base64Encoded: reply.text("business_data"), options: .ignoreUnknownCharacters),
              !data.isEmpty else { throw ServiceError.malformed }
        return data
    }

    private func request(_ path: String, _ fields: [String: String], business: Bool) async throws -> Data {
        var parameters = fields
        parameters["token"] = session.token
        if business { parameters["biz_type_id"] = session.business }
        return try await Self.send(path, parameters, token: session.token, secret: session.secret)
    }

    func rows(_ path: String, _ fields: [String: String] = [:], business: Bool = true) async throws -> [Record] {
        try await Record.array(request(path, fields, business: business))
    }

    func object(_ path: String, _ fields: [String: String] = [:], business: Bool = true) async throws -> Record {
        try await Record.object(request(path, fields, business: business))
    }

    func valid() async throws -> Bool {
        guard let valid = try await object("/check-token", business: false).bool("valid") else { throw ServiceError.malformed }
        return valid
    }

    func semester() async throws -> Semester { try await Semester.current(object("/common/get-semester")) }

    func periods(_ semester: Semester) async throws -> [Period] {
        try await Period.parse(rows("/time/setting/course-unit", ["semester_id": semester.id, "campus_id": session.campus]))
    }

    func schedule(_ semester: Semester) async throws -> Schedule {
        let periods = try await periods(semester)
        var events: [StudyEvent] = []
        // Keep the service's weekly request granularity. A failed week invalidates the entire refresh.
        for batch in stride(from: 1, through: semester.weekCount, by: 3) {
            try Task.checkCancellation()
            let group = try await withThrowingTaskGroup(of: [StudyEvent].self) { tasks in
                for week in batch...min(batch + 2, semester.weekCount) {
                    tasks.addTask {
                        let range = semester.range(week: week)
                        let items = try await rows("/student/course/schedule/get-course-tables", [
                            "semester_id": semester.id, "start_date": CampusTime.dateKey(range.lowerBound),
                            "end_date": CampusTime.dateKey(range.upperBound)
                        ])
                        return try Schedule.lessons(items, range: range, periods: periods)
                    }
                }
                var result: [StudyEvent] = []
                for try await items in tasks { result += items }
                return result
            }
            events += group
        }
        return Schedule(semester: semester, periods: periods, events: StudyEvent.sortedUnique(events))
    }

    func exams(_ semester: Semester) async throws -> [StudyEvent] {
        let items = try await rows("/student/exam/schedule/lesson/get-exam-tasks", ["semester_id": semester.id])
        return try Schedule.exams(items)
    }

    func grades() async throws -> Transcript {
        try await Transcript(object("/student/exam/grade/get-grades", ["kind": "all"]))
    }

    func plan(_ transcript: Transcript) async throws -> AcademicPlan {
        try await AcademicPlan(object("/student/course/plan/my-plan"), transcript: transcript)
    }

    func roomFilters() async throws -> RoomFilters {
        let semester = try await semester()
        async let unitRequest = periods(semester)
        async let buildingRequest = rows("/room/borrow/campus/building/search", business: false)
        async let maxRequest = object("/room/borrow/apply/max-unit", [
            "semester_id": semester.id, "campus_id": session.campus
        ], business: false)
        let buildings = try await Building.parse(buildingRequest)
        guard !buildings.isEmpty else { throw ServiceError.rejected(NSLocalizedString("暂无可查询的教学楼。", comment: "")) }
        let slots = (try? await unitRequest) ?? []
        let maxUnit = (try? await maxRequest.int("max_unit")) ?? 0
        let limit = (1...24).contains(maxUnit) ? maxUnit : min(slots.last?.id ?? 12, 24)
        return RoomFilters(buildings: buildings, periods: slots, limit: limit)
    }

    func rooms(date: String, building: String, limit: Int) async throws -> [Room] {
        let data = try await rows("/room/borrow/occupancy/search", [
            "start_date": date, "end_date": date, "building_id": building
        ], business: false)
        return try Room.parse(data, date: date, periods: limit)
    }

    func profile() async throws -> [ProfileGroup] {
        try await rows("/student/user/detail").map { group in
            let fields = group.list("content").compactMap { row -> ProfileGroup.Field? in
                guard let value = row.text("content").nonempty else { return nil }
                return ProfileGroup.Field(title: row.text("title"), value: value)
            }
            return ProfileGroup(title: group.text("title"), fields: fields)
        }
    }
}

struct ProfileGroup {
    struct Field {
        let title: String
        let value: String
    }
    let title: String
    let fields: [Field]
}

struct ActivityAPI {
    let token: String

    private func response(_ path: String, _ parameters: [String: Any], post: Bool) async throws -> Record {
        let data = try JSONSerialization.data(withJSONObject: parameters, options: .withoutEscapingSlashes)
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-._~"))
        guard let encoded = String(decoding: data, as: UTF8.self).addingPercentEncoding(withAllowedCharacters: allowed)
        else { throw ServiceError.malformed }
        let params = "params=" + encoded
        let url = "https://win.9xueqi.com/api/app/client/v1/" + path + (post ? "" : "?" + params)
        let root = try await HTTP.send(url, body: post ? params : nil, header: "Authorization", token: token)
        if root.text("code") == "10001" && path != "token" { throw ServiceError.expired }
        guard root.text("code") == "0" else { throw ServiceError.rejected(root.text("msg")) }
        return root
    }

    @discardableResult
    func request(_ path: String, _ parameters: [String: Any], post: Bool = false) async throws -> Record {
        let root = try await response(path, parameters, post: post)
        if let result = root.child("data") { return result }
        guard post else { throw ServiceError.malformed }
        return Record([:])
    }

    func activities(_ filter: ActivityFilter, page: Int) async throws -> ActivityPage {
        let pageSize = 10
        var fields: [String: Any] = ["status": filter.codes, "pageSize": pageSize, "pageNum": page]
        let path: String
        if filter.scope == .homework {
            fields.removeValue(forKey: "status")
            path = "activity/submit/homework/list"
        } else if filter.mine {
            path = "activity/my-list"
            fields["applyStatus"] = ""
            fields["queryType"] = ""
        } else {
            path = "page/activity/list"
            fields["sortType"] = filter.sort
            fields["search"] = filter.search.trimmed
            fields["classifyId"] = 0
            fields["level"] = 0
            fields["organizationName"] = ""
            fields["fieldType"] = "activity_iseErollment"
            fields["keyWord"] = "switch"
        }
        let data = try await request(path, fields)
        let items = try data.requireList("list").compactMap(Activity.init)
        let total = data.int("total")
        return ActivityPage(items: items, more: total > 0 ? page * pageSize < total && !items.isEmpty : items.count == pageSize)
    }

    func detail(_ id: String) async throws -> Activity {
        let row = try await request("activity/detail/participant", ["id": id])
        guard let item = Activity(row), item.id == id else { throw ServiceError.malformed }
        return item
    }

    func work(_ id: String) async throws -> ActivityWork {
        let data = try await request("activity/query/work_3_0_1", ["activityId": id])
        guard data.text("activityId") == id, let text = data.rawText("introduce") else { throw ServiceError.malformed }
        let rows = data.list("attachment")
        let files = rows.compactMap(ActivityFile.init)
        // A partial response must never replace a saved attachment list when editing.
        guard files.count == rows.count, !files.isEmpty || data.text("attachUrls").isEmpty else {
            throw ServiceError.malformed
        }
        return ActivityWork(text: text, files: files)
    }

    func submit(_ id: String, work: ActivityWork, uploads: [WorkUpload]) async throws {
        guard work.valid, work.files.count + uploads.count <= 9 else { throw ServiceError.malformed }
        var attachments = work.files.map(\.fields)
        if !uploads.isEmpty {
            let credentials = try await request("common/aliyun/sts/assume-role", [:])
            for file in uploads {
                try Task.checkCancellation()
                let url = try await upload(file, credentials: credentials)
                attachments.append(["id": 0, "url": url, "type": file.type, "name": file.name, "size": file.data.count])
            }
        }
        try Task.checkCancellation()
        try await request("activity/submit/work_3_0_1",
                          ["activityId": id, "introduce": work.text, "attachment": attachments], post: true)
    }

    private func upload(_ file: WorkUpload, credentials: Record) async throws -> String {
        let failure = ServiceError.rejected(NSLocalizedString("附件上传失败，请重试。", comment: ""))
        guard let access = credentials.text("accessKeyId").nonempty,
              let secret = credentials.text("accessKeySecret").nonempty,
              let ticket = credentials.text("accessSecurityToken").nonempty,
              let url = URL(string: "https://gytx-2ketang.oss-cn-hangzhou.aliyuncs.com/" + file.path)
        else { throw failure }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.dateFormat = "yyyyMMdd'T'HHmmss'Z'"
        let time = formatter.string(from: Date())
        let day = String(time.prefix(8))
        let scope = day + "/cn-hangzhou/oss/aliyun_v4_request"
        let headers = ["content-type": file.contentType, "x-oss-content-sha256": "UNSIGNED-PAYLOAD",
                       "x-oss-date": time, "x-oss-security-token": ticket]
        var request = URLRequest(url: url)
        request.httpMethod = "PUT"
        var canonical = "PUT\n/gytx-2ketang/\(file.path)\n\n"
        for (key, value) in headers.sorted(by: { $0.key < $1.key }) {
            request.setValue(value, forHTTPHeaderField: key)
            canonical += "\(key):\(value)\n"
        }
        canonical += "\n\nUNSIGNED-PAYLOAD"
        let digest = SHA256.hash(data: Data(canonical.utf8)).map { String(format: "%02x", $0) }.joined()
        let message = "OSS4-HMAC-SHA256\n\(time)\n\(scope)\n\(digest)"
        var key = Data(("aliyun_v4" + secret).utf8)
        for value in [day, "cn-hangzhou", "oss", "aliyun_v4_request", message] {
            key = Data(HMAC<SHA256>.authenticationCode(for: Data(value.utf8), using: SymmetricKey(data: key)))
        }
        let signature = key.map { String(format: "%02x", $0) }.joined()
        request.setValue("OSS4-HMAC-SHA256 Credential=\(access)/\(scope),Signature=\(signature)",
                         forHTTPHeaderField: "Authorization")
        let (_, response) = try await HTTP.client.upload(for: request, from: file.data, delegate: UploadDelegate())
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw failure }
        return url.absoluteString
    }

    private final class UploadDelegate: NSObject, URLSessionTaskDelegate {
        func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                        newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) {
            completionHandler(nil)
        }
    }

    func notices(_ id: String, page: Int) async throws -> ([ActivityNotice], Bool) {
        let data = try await request("activity/noticeList", ["activityId": id, "pageNum": page, "pageSize": 20])
        let items = try data.requireList("list").map { row in
            let time = row.number("ctime")
            return ActivityNotice(text: row.text("content"), date: time > 0 ? Date(timeIntervalSince1970: time / 1000) : nil)
        }
        return (items, !items.isEmpty && page * 20 < data.int("total"))
    }

    func attendance(_ id: String) async throws -> [AttendanceEntry] {
        let info = try await request("student/user/my/info", ["id": ""])
        guard let user = info.text("id").nonempty else { throw ServiceError.malformed }
        let root = try await response("activity/sign/one/list", ["activityId": id, "userId": user], post: true)
        return try root.requireList("data").compactMap { row in
            guard row.number("signTime") > 0 else { return nil }
            return AttendanceEntry(checkIn: row.int("type") == 1, added: row.int("isSupplement") == 1,
                                   date: Date(timeIntervalSince1970: row.number("signTime") / 1000))
        }
    }

    func record() async throws -> ActivityRecord {
        async let achievement = request("student/achievement/detail-app", ["id": ""])
        async let transcript = request("student/user/transcript", ["pageNum": 1, "pageSize": 20, "scoreStatus": 0])
        return try await ActivityRecord(achievement: achievement, transcript: transcript)
    }

    func enroll(_ id: String, cancellation: String?) async throws {
        if let cancellation {
            try await request("activity/enroll/cancel/person", ["id": id, "applyInfo": cancellation.trimmed], post: true)
        } else {
            try await request("activity/enroll/person", ["id": id], post: true)
        }
    }

    func attend(_ code: AttendanceCode) async throws {
        try await request("activity/sign/in-out", [
            "id": code.activityID, "userId": code.userID, "type": code.type, "sp": code.sp
        ], post: true)
    }
}
