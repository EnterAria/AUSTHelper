import Foundation

struct Semester: Codable, Equatable, Identifiable {
    let id: String
    let title: String
    let start: Date
    let end: Date

    static func current(_ reply: Record, now: Date = Date()) throws -> Semester {
        let all = try reply.requireList("semesters")
        let id = reply.text("cur_semester_id")
        let today = CampusTime.dateKey(now)
        let selected = all.first { !id.isEmpty && $0.text("id") == id } ?? all.first {
            $0.text("start_date") <= today && today <= $0.text("end_date")
        }
        guard let selected, !selected.text("id").isEmpty,
              let start = CampusTime.day(selected.text("start_date")),
              let end = CampusTime.day(selected.text("end_date")), start <= end else {
            throw ServiceError.noSemester
        }
        let name = selected.text("year") + selected.text("name")
        let semester = Semester(id: selected.text("id"), title: name.nonempty ?? selected.text("code", "id"),
                                start: start, end: end)
        guard semester.weekCount <= 53 else { throw ServiceError.malformed }
        return semester
    }

    var monday: Date { CampusTime.offset(start, days: -CampusTime.weekday(start)) }
    var weekCount: Int { week(of: end) }

    func week(of date: Date) -> Int {
        let days = CampusTime.calendar.dateComponents([.day], from: monday, to: CampusTime.calendar.startOfDay(for: date)).day ?? 0
        return days < 0 ? 0 : days / 7 + 1
    }

    func range(week: Int) -> ClosedRange<Date> {
        let day = CampusTime.offset(monday, days: (week - 1) * 7)
        return max(start, day)...min(end, CampusTime.offset(day, days: 6))
    }
}

struct Period: Codable, Identifiable {
    let id: Int
    let start: String
    let end: String

    static func parse(_ records: [Record]) throws -> [Period] {
        let result = records.enumerated().compactMap { index, row -> Period? in
            guard let from = CampusTime.clock(row.text("start_time"), on: Date(timeIntervalSince1970: 0)),
                  let to = CampusTime.clock(row.text("end_time"), on: Date(timeIntervalSince1970: 0)), from < to else { return nil }
            return Period(id: index + 1, start: CampusTime.time(from), end: CampusTime.time(to))
        }
        guard !result.isEmpty else { throw ServiceError.malformed }
        return result
    }
}

struct Schedule: Codable {
    let semester: Semester
    let periods: [Period]
    let events: [StudyEvent]
    var ignored: Set<String> = []
    var visible: [StudyEvent] { events.filter { !ignored.contains($0.series) } }

    static func lessons(_ records: [Record], range: ClosedRange<Date>, periods: [Period]) throws -> [StudyEvent] {
        let slots = Dictionary(uniqueKeysWithValues: periods.map { ($0.id, $0) })
        return try records.compactMap { row in
            let name = row.text("course_name")
            guard !name.isEmpty else { return nil }
            let key = row.text("date").nonempty ?? CampusTime.dateKey(range.lowerBound)
            guard let day = CampusTime.day(key), range.contains(day) else { return nil }
            let first = Int(row.text("start_unit")) ?? 1
            let last = Int(row.text("end_unit")) ?? first
            guard first > 0, first <= last,
                  let start = CampusTime.clock(slots[first]?.start ?? row.text("start_time"), on: day),
                  let end = CampusTime.clock(slots[last]?.end ?? row.text("end_time"), on: day), end > start
            else { throw ServiceError.malformed }
            let room = row.list("rooms").map { $0.text("name", "room_name") }.filter { !$0.isEmpty }.joined(separator: "、")
            let teacher = row.list("teachers").map { $0.text("name", "teacher_name") }.filter { !$0.isEmpty }.joined(separator: "、")
            let periods = first == last ? "\(first)" : "\(first)–\(last)"
            let series = "\(name)|\(teacher)|\(room)|\(CampusTime.weekday(day))|\(periods)"
            return StudyEvent(name: name, location: room, detail: teacher, date: key, start: start, end: end,
                              finished: false, firstPeriod: first, lastPeriod: last, series: series)
        }
    }

    static func exams(_ records: [Record]) throws -> [StudyEvent] {
        let exams = records.compactMap { row -> StudyEvent? in
            guard let name = row.text("course_name").nonempty else { return nil }
            let date = row.text("date")
            let day = CampusTime.day(date)
            let start = day.flatMap { CampusTime.clock(row.text("time_start"), on: $0) }
            let end = day.flatMap { CampusTime.clock(row.text("time_end"), on: $0) }
            return StudyEvent(name: name, location: row.text("place_name"), detail: row.text("exam_type_name"),
                              date: date, start: start, end: end, finished: row.bool("finished") == true,
                              firstPeriod: nil, lastPeriod: nil, series: row.text("exam_task_id").nonempty ?? name)
        }
        guard records.isEmpty || !exams.isEmpty else { throw ServiceError.malformed }
        return StudyEvent.sortedUnique(exams)
    }
}

struct AgendaCache: Codable {
    let owner: UUID
    var schedule: Schedule?
    var scheduleUpdated: Date?
    var exams: [StudyEvent]?
    var examSemester: String?
    var examsUpdated: Date?
}
