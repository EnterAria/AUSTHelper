import Foundation

struct Grade: Identifiable {
    let id: String
    let term: String
    let name: String
    let credits: Double
    let score: String
    let points: Double?
    let passed: Bool?

    init?(_ row: Record, term: String, index: Int) {
        guard let name = row.text("course_name").nonempty else { return nil }
        self.name = name
        self.term = term
        id = "\(term)|\(index)|\(row.text("id"))|\(name)"
        score = row.text("score_text")
        credits = max(row.number("course_credit"), 0)
        points = Double(row.text("course_gp")).flatMap { $0.isFinite && $0 >= 0 ? $0 : nil }
        passed = row.bool("passed") ?? Self.check(score)
    }

    private static func check(_ text: String) -> Bool? {
        if let score = Double(text) { return score >= 60 }
        let value = text.lowercased()
        if ["不及格", "不合格", "未通过", "不通过", "未完成", "缺考", "fail", "否"].contains(where: value.contains) {
            return false
        }
        if ["及格", "合格", "通过", "优秀", "良好", "中等", "pass", "是", "完成"].contains(where: value.contains) {
            return true
        }
        return nil
    }

    static func key(_ name: String) -> String {
        name.lowercased().filter { !$0.isWhitespace && !"()（）".contains($0) }
    }

    func preferred(over previous: Grade) -> Bool {
        if (passed == true) != (previous.passed == true) { return passed == true }
        return (Double(score) ?? -.infinity) > (Double(previous.score) ?? -.infinity)
    }
}

struct Transcript {
    let courses: [Grade]
    let officialGPA: String

    init(_ data: Record) throws {
        officialGPA = data.text("total_gp")
        courses = try data.requireList("semester_lessons").flatMap { semester in
            let name = semester.text("code", "id").nonempty ?? NSLocalizedString("未标明学期", comment: "")
            return semester.list("lessons").enumerated().compactMap { Grade($1, term: name, index: $0) }
        }
    }

    var terms: [String] {
        var seen = Set<String>()
        return courses.map(\.term).filter { seen.insert($0).inserted }
    }

    var best: [String: Grade] {
        Dictionary(courses.map { (Grade.key($0.name), $0) }, uniquingKeysWith: { old, new in
            new.preferred(over: old) ? new : old
        })
    }

    func filtered(term: String, search: String) -> [Grade] {
        let keyword = search.trimmed
        return courses.filter {
            (term.isEmpty || $0.term == term) && (keyword.isEmpty || $0.name.localizedCaseInsensitiveContains(keyword))
        }
    }

    static func summary(_ grades: [Grade]) -> (credits: Double, gpa: Double?) {
        let pairs = grades.flatMap { [$0.credits, $0.points ?? .nan] }
        let result = pairs.withUnsafeBufferPointer { aust_summarize($0.baseAddress, $0.count) }
        return (result.credits, result.weighted_gpa.isFinite ? result.weighted_gpa : nil)
    }
}

struct PlanCourse: Identifiable {
    let id: String
    let code: String
    let name: String
    let credits: Double
    let note: String
    let grade: Grade?
    var passed: Bool { grade?.passed == true }
    var earned: Double { passed ? (credits > 0 ? credits : grade?.credits ?? 0) : 0 }
}

struct PlanModule: Identifiable {
    let id: String
    let name: String
    let note: String
    let children: [PlanModule]
    let courses: [PlanCourse]
    let required: Double
    let earned: Double
    let count: Int
    let completed: Int
    var complete: Bool { earned + 0.0001 >= required && completed == count }

    init(_ row: Record, path: String, grades: [String: Grade]) {
        id = path
        name = row.text("name", "course_type_name", "id").nonempty ?? NSLocalizedString("未命名模块", comment: "")
        note = row.text("remark")
        children = row.list("plan_course_groups").enumerated().map {
            PlanModule($1, path: "\(path).\($0)", grades: grades)
        }
        courses = row.list("plan_courses").enumerated().compactMap { index, item in
            guard let subject = item.text("course_name").nonempty else { return nil }
            return PlanCourse(id: "\(path)-\(index)", code: item.text("course_code"), name: subject,
                              credits: item.number("credits"), note: item.text("remark"), grade: grades[Grade.key(subject)])
        }
        let groupCredits = row.number("credits")
        let total = courses.reduce(0) { $0 + $1.credits } + children.reduce(0) { $0 + $1.required }
        required = groupCredits > 0 ? groupCredits : total
        let credit = courses.reduce(0) { $0 + $1.earned } + children.reduce(0) { $0 + $1.earned }
        earned = groupCredits > 0 ? min(groupCredits, credit) : credit
        count = courses.count + children.reduce(0) { $0 + $1.count }
        completed = courses.filter(\.passed).count + children.reduce(0) { $0 + $1.completed }
    }
}

struct AcademicPlan {
    let name: String
    let modules: [PlanModule]

    init(_ data: Record, transcript: Transcript) throws {
        name = data.text("name").nonempty ?? NSLocalizedString("培养方案", comment: "")
        let grades = transcript.best
        modules = try data.requireList("plan_course_groups").enumerated().map {
            PlanModule($1, path: String($0), grades: grades)
        }
    }
}
