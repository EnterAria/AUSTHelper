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
#if canImport(CryptoKit)
let body = MobileAPI.body(["z": "beta", "a": "alpha"], secret: "sample", timestamp: 1700000000000, random: 305)
precondition(body == "&a=alpha&random=305&sign=AB2C23BD8E62B7AD63CDABA262DA5416&timestamp=1700000000000&z=beta")
#endif
print("Swift / Rust contract checks passed.")
