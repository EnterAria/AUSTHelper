package com.nanqiao.aust.helper

import java.time.LocalDate
import kotlinx.serialization.json.Json
import org.json.JSONObject
import org.junit.Assert.*
import org.junit.Test

class ContractTest {
    @Test fun sortedRequestMatchesExistingClients() {
        assertEquals("&a=alpha&random=305&sign=AB2C23BD8E62B7AD63CDABA262DA5416&timestamp=1700000000000&z=beta",
            MobileApi.body(mapOf("z" to "beta", "a" to "alpha"), "sample", 1700000000000, 305))
    }

    @Test fun partialWeeksDuplicateRowsAndIgnoredSeries() {
        val term = Semester.current(JSONObject("""{"cur_semester_id":"25","semesters":[
            {"id":25,"start_date":"2026-09-02","end_date":"2026-09-16"}]}"""))
        assertEquals(3, term.weeks)
        assertEquals(LocalDate.parse("2026-08-31"), term.monday)
        assertEquals(term.start, term.range(1).start)
        assertEquals(term.end, term.range(3).endInclusive)
        val slots = Period.parse(listOf(
            JSONObject("""{"start_time":"8:00","end_time":"08:45"}"""),
            JSONObject("""{"start_time":"08:55","end_time":"09:40"}""")
        ))
        val row = JSONObject("""{"course_name":"数学","date":"2026-09-02","start_unit":1,"end_unit":2,
            "teachers":[{"name":"李"}],"rooms":[{"room_name":"101"}]}""")
        val lessons = StudyEvent.lessons(listOf(row, row), term.range(1), slots).ordered()
        val event = lessons.single()
        assertEquals("08:00 – 09:40", event.time)
        assertTrue(event.current(event.instant("08:00")!!))
        assertFalse(event.upcoming(event.instant("09:40")!!))
        val schedule = Schedule(term, slots, lessons, setOf(event.series))
        assertTrue(Json.decodeFromString<Schedule>(Json.encodeToString(schedule)).visible.isEmpty())
    }

    @Test fun retakesAndElectiveCreditCap() {
        val grades = Transcript.parse(JSONObject("""{"semester_lessons":[
            {"code":"A","lessons":[{"course_name":"数学（一）","course_credit":"3","score_text":90,"course_gp":"4"}]},
            {"code":"B","lessons":[{"course_name":"数学 (一)","score_text":40,"passed":false}]}]}"""))
        val module = PlanModule(JSONObject("""{"credits":2,"plan_course_groups":[{"plan_courses":[
            {"course_name":"数学(一)","credits":3}]}]}"""), grades.best)
        assertEquals(2.0, module.earned, 0.0)
        assertEquals(1, module.completed)
    }

    @Test fun activityDatesCapacityAndQrFields() {
        assertNull(AttendanceCode.parse("https://example.org/sign?activityId=12"))
        assertNull(AttendanceCode.parse("qutuo://sign?userId=1"))
        assertEquals("1", AttendanceCode.parse("qutuo://waitSign?activityId=12&sp=a=b?yiban=yiban_scan_result")?.type)
        assertEquals("a=b", AttendanceCode.parse("qutuo://sign?activityId=12&userId=1&sp=a=b")?.sp)
        val row = JSONObject("""{"id":1,"name":"活动","activityStatus":5,"peopleLimit":1,"enrollCount":1}""")
        assertFalse(CampusActivity.parse(row)!!.canEnroll(10))
        val visitor = CampusActivity.parse(row.put("applyStatus", 3).put("peopleLimit", 280)
            .put("joinMemberCount", 280).put("enrollCount", 0))!!
        assertEquals(280, visitor.count)
        assertTrue(visitor.full)
        assertFalse(visitor.enrolled || visitor.canScan || visitor.canEnroll(10))
        val approved = CampusActivity.parse(row.put("status", 7).put("applyStatus", 2)
            .put("signSwitch", 1).put("signWay", "1,2").put("isSubmitWork", 0).put("isPostHomework", 0))!!
        assertTrue(approved.canScan && approved.canSubmit && !approved.canCancel(0))
        val posted = CampusActivity.parse(row.put("status", 12).put("isPostHomework", 1))!!
        assertTrue(posted.canViewWork && !posted.canSubmit && !posted.canScan)
        val pending = CampusActivity.parse(row.put("applyStatus", 1).put("status", 5).put("startTime", 7200000))!!
        assertFalse(pending.enrolled || pending.canScan || pending.canEnroll(10))
        assertTrue(pending.canCancel(3600000))
        assertFalse(pending.canCancel(3600001))
    }

    @Test fun workRetainsAttachmentsAndRejectsIncompleteResponses() {
        val row = JSONObject("""{"activityId":2,"introduce":"正文","attachment":[{"id":12,"name":"a.pdf","url":"https://example.org/a.pdf"}]}""")
        val work = ActivityWork.parse("2", row)
        assertTrue(work.valid)
        assertEquals(12, work.files.single().getInt("id"))
        assertFalse(work.copy(text = " ").valid)
        assertTrue(work.copy(text = "文".repeat(300)).valid)
        assertFalse(work.copy(text = "文".repeat(301)).valid)
        assertThrows(IllegalArgumentException::class.java) { ActivityWork.parse("3", row) }
        val incomplete = JSONObject("""{"activityId":2,"introduce":"test","attachUrls":"https://example.org/a.pdf"}""")
        assertThrows(IllegalArgumentException::class.java) { ActivityWork.parse("2", incomplete) }
    }

    @Test fun uploadHeadersUseTheBucketAndTemporaryToken() {
        val sample = JSONObject().put("accessKeyId", "example").put("accessKeySecret", "sample")
            .put("accessSecurityToken", "sample-token")
        val headers = WorkUpload.headers("activity/123/test.pdf", "application/pdf", "20270102T070000Z", sample)
        assertEquals("e618d4cf80544053d0b37dff31f5471eee133519862edaac2597c569c79a820a",
            headers.getValue("Authorization").substringAfter("Signature="))
    }
}
