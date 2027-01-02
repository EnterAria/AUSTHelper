import Foundation
import Observation
import WidgetKit
import UIKit

@MainActor @Observable
final class CampusModel {
    let academic = Account(.academic)
    let activities = Account(.activities)
    var login: Service?
    var tab: CampusTab = .today
    private(set) var squareRequest = 0
    private(set) var studyRequest = 0

    var message: String?
    var activityRevision = 0
    var enableAutoLogin = false
    private(set) var avatar: UIImage?

    private(set) var cache: AgendaCache?
    private(set) var refreshing = false
    private(set) var scheduleError: String?
    private(set) var examError: String?
    private(set) var transcript: Transcript?
    private(set) var plan: AcademicPlan?
    private(set) var diagnostics: [String] = []
    private var syncID = UUID()
    private var gradeID = UUID()

    private let cacheFile = URL.applicationSupportDirectory.appendingPathComponent("agenda.json")

    var canShowGrades: Bool {
        #if DEBUG && targetEnvironment(simulator)
        if previewGrades { return true }
        #endif
        return academic.signedIn
    }

    #if DEBUG && targetEnvironment(simulator)
    private var previewGrades: Bool {
        let route = ProcessInfo.processInfo.environment["AUST_UI_TEST_URL"]
        return route == "austhelper://grade-list" || route == "austhelper://grades"
    }

    func loadTestAgenda() {
        if previewGrades {
            let lessons = (1...24).map { ["course_name": "课程 \($0)", "score_text": "90", "course_credit": "3"] }
            transcript = try? Transcript(Record(["semester_lessons": [["code": "测试学期", "lessons": lessons]]]))
        }
        guard academic.session == nil,
              let data = try? Data(contentsOf: URL.applicationSupportDirectory.appendingPathComponent("ui-test.json"))
        else { return }
        cache = try? JSONDecoder().decode(AgendaCache.self, from: data)
    }
    #endif

    init() {
        if let owner = academic.owner {
            let saved = try? JSONDecoder().decode(AgendaCache.self, from: Data(contentsOf: cacheFile))
            cache = saved?.owner == owner ? saved : AgendaCache(owner: owner)
            avatar = UIImage(contentsOfFile: avatarFile.path)
            publishWidgets()
        }
    }

    func account(for service: Service) -> Account { service == .academic ? academic : activities }

    func showSquare() {
        squareRequest += 1
        tab = .activities
    }

    func showStudy() {
        studyRequest += 1
        tab = .study
    }

    func log(_ operation: String) {
        diagnostics.insert("\(CampusTime.label(Date(), format: "MM-dd HH:mm:ss"))   \(operation)", at: 0)
        diagnostics = Array(diagnostics.prefix(80))
    }

    func didLogin(_ service: Service) {
        login = nil
        log("\(service.name)已登录")
        if service == .activities {
            activityRevision += 1
        } else {
            syncID = UUID()
            refreshing = false
            if cache?.owner != academic.owner { clearAcademicData() }
            if cache == nil, let owner = academic.owner { cache = AgendaCache(owner: owner) }
            Task { await refresh() }
        }
    }

    func logout(_ service: Service) {
        do {
            try account(for: service).logout()
            if service == .academic {
                clearAcademicData()
                tab = .today
            } else {
                activityRevision += 1
            }
            log("\(service.name)已退出")
        } catch { message = error.localizedDescription }
    }

    private func clearAcademicData() {
        syncID = UUID()
        gradeID = UUID()
        refreshing = false
        transcript = nil
        plan = nil
        let previousAvatar = avatarFile
        cache = nil
        avatar = nil
        scheduleError = nil
        examError = nil
        try? FileManager.default.removeItem(at: cacheFile)
        try? FileManager.default.removeItem(at: previousAvatar)
        publishWidgets()
    }

    private var avatarFile: URL {
        URL.applicationSupportDirectory.appendingPathComponent("avatar-\(cache?.owner.uuidString ?? "empty").jpg")
    }

    func setAvatar(_ image: UIImage?) {
        do {
            if let image, let data = image.jpegData(compressionQuality: 0.88) {
                try FileManager.default.createDirectory(at: .applicationSupportDirectory, withIntermediateDirectories: true)
                try data.write(to: avatarFile, options: [.atomic, .completeFileProtection])
            } else {
                try FileManager.default.removeItem(at: avatarFile)
            }
            avatar = image
        } catch { message = String(localized: "头像保存失败，请重试。") }
    }

    func toggleIgnored(_ event: StudyEvent) {
        guard var schedule = cache?.schedule else { return }
        if !schedule.ignored.insert(event.series).inserted { schedule.ignored.remove(event.series) }
        cache?.schedule = schedule
        persist()
    }

    private func persist() {
        guard let cache, cache.owner == academic.owner else { return }
        do {
            try FileManager.default.createDirectory(at: cacheFile.deletingLastPathComponent(), withIntermediateDirectories: true)
            try JSONEncoder().encode(cache).write(to: cacheFile, options: [.atomic, .completeFileProtection])
        } catch { message = String(localized: "本次日程未能保存到设备。") }
        publishWidgets()
    }

    private func publishWidgets() {
        guard let url = WidgetSchedule.file else { return }
        if let cache {
            let model = WidgetSchedule(classes: cache.schedule?.visible ?? [], exams: cache.exams ?? [])
            do {
                try JSONEncoder().encode(model).write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
            } catch { log("小组件更新失败") }
        } else {
            try? FileManager.default.removeItem(at: url)
        }
        WidgetCenter.shared.reloadAllTimelines()
    }

    func refreshIfNeeded() async {
        guard academic.signedIn else { return }
        let oldest = min(cache?.scheduleUpdated ?? .distantPast, cache?.examsUpdated ?? .distantPast)
        if !(0..<1800).contains(Date().timeIntervalSince(oldest)) { await refresh() }
    }

    func refresh() async {
        guard academic.signedIn, !refreshing, let owner = academic.owner, owner == cache?.owner else { return }
        let id = UUID()
        syncID = id
        refreshing = true
        defer { if syncID == id { refreshing = false } }
        do {
            let semester = try await academic.perform { try await MobileAPI(session: $0).semester() }
            guard id == syncID else { return }
            async let lessons: Void = updateSchedule(semester, id: id)
            async let exams: Void = updateExams(semester, id: id)
            _ = await (lessons, exams)
        } catch {
            guard syncID == id, !Task.isCancelled else { return }
            scheduleError = error.localizedDescription
            examError = error.localizedDescription
            log("学期同步失败")
        }
    }

    private func updateSchedule(_ semester: Semester, id: UUID) async {
        do {
            var latest = try await academic.perform { try await MobileAPI(session: $0).schedule(semester) }
            guard syncID == id else { return }
            if let old = cache?.schedule, old.semester.id == semester.id { latest.ignored = old.ignored }
            cache?.schedule = latest
            cache?.scheduleUpdated = Date()
            scheduleError = nil
            persist()
            log("课表同步成功")
        } catch {
            guard id == syncID, !Task.isCancelled else { return }
            scheduleError = error.localizedDescription
            log("课表同步失败")
        }
    }

    private func updateExams(_ semester: Semester, id: UUID) async {
        do {
            let result = try await academic.perform { try await MobileAPI(session: $0).exams(semester) }
            guard syncID == id else { return }
            cache?.exams = result
            cache?.examSemester = semester.id
            cache?.examsUpdated = Date()
            examError = nil
            persist()
            log("考试同步成功")
        } catch {
            guard id == syncID, !Task.isCancelled else { return }
            examError = error.localizedDescription
            log("考试同步失败")
        }
    }

    func loadGrades(includingPlan: Bool) async throws {
        let id = UUID()
        gradeID = id
        let grades = try await academic.perform { try await MobileAPI(session: $0).grades() }
        guard id == gradeID else { throw CancellationError() }
        transcript = grades
        plan = nil
        if includingPlan {
            let result = try await academic.perform { try await MobileAPI(session: $0).plan(grades) }
            guard id == gradeID else { throw CancellationError() }
            plan = result
        }
    }
}

enum CampusTab: Hashable {
    case today, schedule, study, activities, account
}
