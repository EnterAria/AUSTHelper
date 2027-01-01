package com.nanqiao.aust.helper

import java.net.URI
import java.net.URLDecoder
import org.json.JSONObject

data class ActivityFilter(val mine: Boolean = false, val query: String = "", val status: String = "", val sort: Int = 1) {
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
    val count = row.optInt("enrollCount")
    val limit = row.optInt("peopleLimit")
    val status = row.optInt("status").takeIf { it > 0 } ?: row.optInt("activityStatus")
    val application = row.optInt("applyStatus")
    val full = row.flag("isfull") == true || (limit > 0 && count >= limit)
    val enrolled = application in 2..3
    val canCancel = enrolled && status in 4..7
    val canScan = enrolled && status in 5..8

    fun canEnroll(now: Long) = !enrolled && !full && status == 5 &&
        now >= enrollStart && (enrollEnd <= 0 || now <= enrollEnd)

    val label: Int get() = when {
        application == 2 -> R.string.pending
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
