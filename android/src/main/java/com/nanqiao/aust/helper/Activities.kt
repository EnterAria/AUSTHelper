package com.nanqiao.aust.helper

import java.net.URI
import java.net.URLDecoder
import org.json.JSONObject

enum class ActivityScope { Square, Mine, Homework }

data class ActivityFilter(val scope: ActivityScope, val query: String, val status: String, val sort: Int) {
    val mine get() = scope == ActivityScope.Mine
    val codes get() = status.ifEmpty { if (mine) "1,2,3,4,5,6,7,8,9,10,11,12" else "4,5,6,7" }
}

data class ActivityPage(val items: List<CampusActivity>, val more: Boolean)
data class ActivityRecord(val user: JSONObject, val tags: List<JSONObject>, val marks: List<JSONObject>)

class CampusActivity private constructor(val id: String, val name: String, row: JSONObject) {
    val category = row.text("classifyName")
    val hours = row.number("hours")
    val address = row.text("address")
    val organizer = row.text("organizationName")
    val introduction = row.text("introduce").replace(Regex("<[^>]+>"), "").replace("&nbsp;", " ")
    val contact = listOfNotNull(row.optJSONObject("manager")?.text("name"), row.text("contact")).joinToString(" ").trim()
    val start = row.optLong("startTime")
    val end = row.optLong("endTime")
    val enrollStart = row.optLong("enrollStartTime")
    val enrollEnd = row.optLong("enrollEndTime")
    val count = row.optInt("joinMemberCount", row.optInt("enrollCount"))
    val limit = row.optInt("peopleLimit")
    val status = row.optInt("status").takeIf { it > 0 } ?: row.optInt("activityStatus")
    val cancellation = row.optInt("cancelStatus")
    val rejection = row.text("applyRejectReason", "auditRejectReason")
    // The participant endpoint returns 3 even for visitors without an application.
    val application = row.optInt("applyStatus").let {
        if (it == 3 && rejection.isEmpty() && row.text("applyId").isEmpty()) 0 else it
    }
    val team = row.optInt("signType") == 2
    val materialsRequired = row.optInt("enrollMaterial") == 1
    val attendance = row.optInt("attendanceType")
    val workRequirement = row.optInt("isSubmitWork", 2)
    val submitted = row.optInt("isPostHomework") == 1
    val files = row.rows("attachment")
    val full = row.flag("isfull") == true || (limit > 0 && count >= limit)
    val enrolled = application == 2 && cancellation != 2
    val canScan = enrolled && status in 5..8 && attendance != 4 && row.optInt("signSwitch") != 0 &&
        row.text("signWay").split(',').any { it == "1" || it == "2" }
    val canSubmit = enrolled && status in 7..9 && !submitted && workRequirement != 2
    val canViewWork = enrolled && status > 5 && submitted
    fun canCancel(now: Long) = application in 1..2 && status in 5..6 && cancellation == 0 &&
        !team && start - now >= 3_600_000L
    fun canEnroll(now: Long) = application == 0 && cancellation == 0 && !materialsRequired && !full && status == 5 &&
        now >= enrollStart && (enrollEnd <= 0 || now <= enrollEnd)

    val label: Int get() = when {
        cancellation == 1 -> R.string.cancel_pending
        cancellation == 2 -> R.string.cancelled_label
        cancellation == 3 -> R.string.cancel_denied
        application == 3 -> R.string.enroll_rejected
        application == 1 -> R.string.pending
        enrolled -> R.string.enrolled
        status == 4 -> R.string.wait_enroll
        status == 5 -> if (full) R.string.full else R.string.enrolling
        status == 6 -> R.string.wait_begin
        status == 7 -> R.string.in_progress
        status >= 8 -> R.string.ended
        else -> R.string.closed
    }

    companion object {
        fun parse(row: JSONObject): CampusActivity? {
            val id = row.text("id").ifEmpty { return null }
            val name = row.text("name").ifEmpty { return null }
            return CampusActivity(id, name, row)
        }
    }
}

data class ActivityWork(val text: String = "", val files: List<JSONObject> = emptyList()) {
    val valid get() = text.isNotBlank() && text.length <= 300 && files.size <= 9

    companion object {
        fun parse(id: String, row: JSONObject): ActivityWork {
            require(row.text("activityId") == id && !row.isNull("introduce"))
            val files = row.rows("attachment")
            require(files.size == (row.optJSONArray("attachment")?.length() ?: 0))
            require(files.all { it.text("url").isNotEmpty() } && (files.isNotEmpty() || row.text("attachUrls").isEmpty()))
            return ActivityWork(row.getString("introduce"), files)
        }
    }
}

data class AttendanceCode(val activity: String, val user: String, val type: String, val sp: String) {
    companion object {
        fun parse(input: String): AttendanceCode? = runCatching {
            val url = URI(input.trim().removeSuffix("?yiban=yiban_scan_result"))
            if (url.scheme != "qutuo" || url.rawQuery.isNullOrBlank()) return null
            val action = url.host.orEmpty() + url.path.orEmpty()
            val type = when {
                action.contains("waitSign") -> "1"
                action.contains("sign") -> "2"
                else -> return null
            }
            val values = url.rawQuery.split('&').associate { param ->
                val raw = param.substringAfter('=', "").replace("+", "%2B")
                param.substringBefore('=') to URLDecoder.decode(raw, "UTF-8")
            }
            val id = values["activityId"]?.takeIf { it.isNotBlank() } ?: return null
            AttendanceCode(id, values["userId"].orEmpty(), type, values["sp"].orEmpty())
        }.getOrNull()
    }
}
