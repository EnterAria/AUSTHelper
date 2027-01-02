import Foundation

let term = try Semester.current(Record([
    "cur_semester_id": "25",
    "semesters": [["id": 25, "start_date": "2026-09-02", "end_date": "2026-09-16"]]
]))
precondition(term.weekCount == 3)
precondition(CampusTime.dateKey(term.monday) == "2026-08-31")
precondition(term.range(week: 1).lowerBound == term.start && term.range(week: 3).upperBound == term.end)
precondition(CampusTime.day("2025-02-29") == nil)
let units = try Period.parse([Record(["start_time": "8:00", "end_time": "08:45"]),
                             Record(["start_time": "08:55", "end_time": "09:40"])])
let course = Record(["course_name": "数学", "date": "2026-09-02", "start_unit": 1, "end_unit": 2,
                     "rooms": [["room_name": "101"]], "teachers": [["teacher_name": "李"]]])
let lessons = try Schedule.lessons([course, course], range: term.range(week: 1), periods: units)
precondition(StudyEvent.sortedUnique(lessons).count == 1 && lessons[0].time == "08:00 – 09:40")
precondition(lessons[0].inProgress(at: CampusTime.clock("08:00", on: term.start)!))
precondition(!lessons[0].isUpcoming(at: CampusTime.clock("09:40", on: term.start)!))
var schedule = Schedule(semester: term, periods: units, events: lessons)
schedule.ignored.insert(lessons[0].series)
let cached = try JSONDecoder().decode(Schedule.self, from: JSONEncoder().encode(schedule))
precondition(cached.visible.isEmpty)
let exams = try Schedule.exams([Record(["course_name": "物理", "date": "2026-09-06", "finished": true])])
precondition(!exams[0].isUpcoming(at: term.start))

let transcript = try Transcript(Record(["semester_lessons": [
    ["code": "A", "lessons": [
        ["course_name": "数学（一）", "course_credit": 3, "score_text": "90", "course_gp": "4"],
        ["course_name": "物理", "course_credit": 1, "score_text": 50, "course_gp": 0],
        ["course_name": "英语", "course_credit": 2, "course_gp": ""]
    ]],
    ["code": "B", "lessons": [["course_name": "数学 (一)", "score_text": 40, "passed": false]]]
]]))
let summary = Transcript.summary(transcript.filtered(term: "A", search: ""))
precondition(summary.credits == 6 && summary.gpa == 3)
precondition(Transcript.summary(transcript.filtered(term: "A", search: " 英语 ")).gpa == nil)
let plan = try AcademicPlan(Record(["plan_course_groups": [
    ["credits": 2, "plan_course_groups": [["plan_courses": [["course_name": "数学(一)", "credits": 3]]]]]
]]), transcript: transcript)
precondition(plan.modules.first?.earned == 2 && plan.modules.first?.completed == 1)

let rooms = try Room.parse([Record(["rooms": [
    ["room_name": "A101", "occupy_units": "00100"], ["room_name": "A102", "occupy_units": "0"]
]])], date: "2026-09-02", periods: 5)
precondition(rooms[0].availableThrough(from: 1, to: 2, search: "a1") == 2)
precondition(rooms[0].availableThrough(from: 2, to: 3, search: "") == nil)
precondition(rooms[1].availableThrough(from: 1, to: 2, search: "") == nil)
precondition(AttendanceCode("qutuo://waitSign?activityId=12&sp=a=b?yiban=yiban_scan_result")?.type == "1")
precondition(AttendanceCode("qutuo://sign?activityId=12&userId=1&sp=a=b")?.sp == "a=b")
precondition(AttendanceCode("https://example.org/sign?activityId=12") == nil)
let full = Activity(Record(["id": 1, "name": "活动", "activityStatus": 5, "peopleLimit": 1, "enrollCount": 1]))
precondition(full?.canEnroll(at: Date()) == false)
let visitor = Activity(Record(["id": 1, "name": "活动", "applyStatus": 3, "status": 5,
                               "joinMemberCount": 280, "enrollCount": 0, "peopleLimit": 280]))!
precondition(visitor.full && visitor.enrolledCount == 280 && !visitor.enrolled && !visitor.canScan)
let approved = Activity(Record(["id": 1, "name": "活动", "applyStatus": 2, "status": 7,
                               "signSwitch": 1, "signWay": "1,2", "isSubmitWork": 0, "isPostHomework": 0]))!
precondition(approved.canScan && approved.canSubmit && !approved.canCancel(at: Date()))
let posted = Activity(Record(["id": 2, "name": "活动", "applyStatus": 2, "status": 12,
                             "isPostHomework": 1, "isSubmitWork": 1]))!
precondition(posted.canViewWork && !posted.canSubmit && !posted.canScan)
let pending = Activity(Record(["id": 3, "name": "活动", "applyStatus": 1, "status": 5,
                              "startTime": 7200000, "signSwitch": 1, "signWay": "1"]))!
precondition(!pending.enrolled && !pending.canScan && !pending.canEnroll(at: Date()))
precondition(pending.canCancel(at: Date(timeIntervalSince1970: 3600)))
precondition(!pending.canCancel(at: Date(timeIntervalSince1970: 3601)))
precondition(!ActivityWork(text: "  ").valid && ActivityWork(text: String(repeating: "文", count: 300)).valid)
precondition(!ActivityWork(text: String(repeating: "文", count: 301)).valid)
let attachment = ActivityFile(Record(["id": 12, "url": "https://example.org/work.pdf", "name": "作业.pdf",
                                       "size": 4, "type": 5]))!
precondition(attachment.link != nil && attachment.fields["id"] as? Int == 12)
precondition(ActivityFile(Record(["url": "file:///test"]))?.link == nil)
#if canImport(CryptoKit)
let body = MobileAPI.body(["z": "beta", "a": "alpha"], secret: "sample", timestamp: 1700000000000, random: 305)
precondition(body == "&a=alpha&random=305&sign=AB2C23BD8E62B7AD63CDABA262DA5416&timestamp=1700000000000&z=beta")
#endif
print("Swift / Rust contract checks passed.")

// Generate a deterministic class pattern in the current week for the simulator smoke test.
if let path = CommandLine.arguments.dropFirst().first {
    let today = CampusTime.calendar.startOfDay(for: Date())
    let monday = CampusTime.offset(today, days: -CampusTime.weekday(today))
    let session = Semester(id: "sample", title: "测试学期", start: CampusTime.offset(monday, days: -63),
                           end: CampusTime.offset(monday, days: 13))
    let slots = try Period.parse([
        ("08:00", "08:45"), ("08:55", "09:40"), ("10:00", "10:45"), ("10:55", "11:40"),
        ("14:00", "14:45"), ("14:55", "15:40"), ("16:00", "16:45"), ("16:55", "17:40"),
        ("19:00", "19:45"), ("19:55", "20:40")
    ].map { Record(["start_time": $0.0, "end_time": $0.1]) })
    let subjects = ["高等数学", "数据结构", "大学英语", "大学物理", "计算机网络", "工程制图", "线性代数"]
    let pattern = [(0, 1), (0, 5), (1, 3), (1, 7), (2, 1), (2, 5), (3, 3), (3, 9), (4, 1), (4, 7), (5, 3)]
    let rows = pattern.enumerated().map { index, timing in
        Record(["course_name": subjects[index % subjects.count],
                "date": CampusTime.dateKey(CampusTime.offset(monday, days: timing.0)),
                "start_unit": timing.1, "end_unit": timing.1 + 1,
                "rooms": [["name": "A\(201 + index)"]]])
    }
    let events = try Schedule.lessons(rows, range: session.range(week: session.week(of: today)), periods: slots)
    let timetable = Schedule(semester: session, periods: slots, events: events)
    let upcoming = try Schedule.exams([1, 3, 6].enumerated().map { index, offset in
        Record(["course_name": subjects[index], "time_start": "09:00", "time_end": "11:00",
                "date": CampusTime.dateKey(CampusTime.offset(today, days: offset)),
                "place_name": "A\(401 + index)", "exam_type_name": "期末考试"])
    })
    let fixture = AgendaCache(owner: UUID(), schedule: timetable, exams: upcoming)
    try JSONEncoder().encode(fixture).write(to: URL(fileURLWithPath: path))
}
