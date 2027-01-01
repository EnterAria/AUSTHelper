package com.nanqiao.aust.helper

import java.time.LocalDate
import java.time.LocalTime
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.time.temporal.ChronoUnit
import kotlinx.serialization.Serializable
import org.json.JSONArray
import org.json.JSONObject

val campusZone: ZoneId = ZoneId.of("Asia/Shanghai")
private val clockFormat = DateTimeFormatter.ofPattern("HH:mm", java.util.Locale.ROOT)

fun JSONObject.text(vararg names: String): String {
    for (name in names) {
        if (!isNull(name)) optString(name).trim().takeIf { it.isNotEmpty() }?.let { return it }
    }
    return ""
}

fun JSONObject.number(field: String) = text(field).toDoubleOrNull()?.takeIf { it.isFinite() } ?: 0.0

fun JSONObject.flag(field: String): Boolean? = when (text(field).lowercase()) {
    "true", "1" -> true
    "false", "0" -> false
    else -> null
}

fun JSONArray.records() = List(length()) { getJSONObject(it) }
fun JSONObject.rows(name: String) = optJSONArray(name)?.records().orEmpty()

private fun String.clock(): String {
    val fields = split(':')
    val hour = fields.getOrNull(0)?.toIntOrNull() ?: return ""
    val minute = fields.getOrNull(1)?.toIntOrNull() ?: return ""
    if (hour !in 0..23 || minute !in 0..59) return ""
    return LocalTime.of(hour, minute).format(clockFormat)
}

@Serializable
data class Semester(val id: String, val title: String, val firstDay: String, val lastDay: String) {
    val start: LocalDate get() = LocalDate.parse(firstDay)
    val end: LocalDate get() = LocalDate.parse(lastDay)
    val monday: LocalDate get() = start.minusDays(start.dayOfWeek.value - 1L)
    val weeks: Int get() = week(end)

    fun week(date: LocalDate): Int = if (date < monday) 0 else ChronoUnit.WEEKS.between(monday, date).toInt() + 1

    fun range(week: Int): ClosedRange<LocalDate> {
        val from = monday.plusWeeks(week - 1L)
        return maxOf(from, start)..minOf(from.plusDays(6), end)
    }

    companion object {
        fun current(data: JSONObject, today: LocalDate = LocalDate.now(campusZone)): Semester {
            val semesters = data.getJSONArray("semesters").records()
            val id = data.text("cur_semester_id")
            val row = semesters.firstOrNull { id.isNotEmpty() && it.text("id") == id }
                ?: semesters.firstOrNull { today.toString() in it.text("start_date")..it.text("end_date") }
                ?: throw CampusError(R.string.no_term)
            val name = (row.text("year") + row.text("name")).ifBlank { row.text("code", "id") }
            return Semester(row.text("id"), name, row.text("start_date"), row.text("end_date")).also {
                require(it.id.isNotBlank() && it.start <= it.end && it.weeks in 1..53)
            }
        }
    }
}

@Serializable
data class Period(val number: Int, val start: String, val end: String) {
    companion object {
        fun parse(rows: List<JSONObject>) = rows.mapIndexedNotNull { index, row ->
            val start = row.text("start_time").clock()
            val end = row.text("end_time").clock()
            if (start.isBlank() || start >= end) null else Period(index + 1, start, end)
        }.also { require(it.isNotEmpty()) }
    }
}

@Serializable
data class StudyEvent(
    val name: String,
    val location: String,
    val detail: String,
    val day: String,
    val start: String,
    val end: String,
    val series: String,
    val first: Int = 0,
    val last: Int = 0,
    val finished: Boolean = false
) {
    val time get() = listOf(start, end).filter(String::isNotEmpty).joinToString(" – ")
    val key get() = "$day|$series|$time"
    val periods get() = if (first == last) "$first" else "$first–$last"

    fun instant(clock: String): Long? {
        if (day.isEmpty() || clock.isEmpty()) return null
        return runCatching {
            LocalDate.parse(day).atTime(LocalTime.parse(clock)).atZone(campusZone).toInstant().toEpochMilli()
        }.getOrNull()
    }

    fun upcoming(now: Long): Boolean {
        if (finished) return false
        val boundary = instant(end) ?: instant(start)
        if (boundary != null) return boundary > now
        return day.isBlank() || day >= java.time.Instant.ofEpochMilli(now).atZone(campusZone).toLocalDate().toString()
    }

    fun current(now: Long) = !finished && now >= (instant(start) ?: Long.MAX_VALUE) &&
        now < (instant(end) ?: Long.MIN_VALUE)

    companion object {
        fun lessons(rows: List<JSONObject>, range: ClosedRange<LocalDate>, periods: List<Period>): List<StudyEvent> {
            val slots = periods.associateBy { it.number }
            return rows.mapNotNull { row ->
                val name = row.text("course_name").ifEmpty { return@mapNotNull null }
                val day = LocalDate.parse(row.text("date").ifBlank { range.start.toString() })
                if (day !in range) return@mapNotNull null
                val first = row.optInt("start_unit", 1)
                val last = row.optInt("end_unit", first)
                val start = slots[first]?.start ?: row.text("start_time").clock()
                val end = slots[last]?.end ?: row.text("end_time").clock()
                require(first > 0 && last >= first && start.isNotEmpty() && start < end)
                val room = row.rows("rooms").map { it.text("name", "room_name") }.filter { it.isNotEmpty() }.joinToString("、")
                val teacher = row.rows("teachers").map { it.text("name", "teacher_name") }.filter { it.isNotEmpty() }.joinToString("、")
                val series = "$name|$teacher|$room|${day.dayOfWeek.value}|$first-$last"
                StudyEvent(name, room, teacher, day.toString(), start, end, series, first, last)
            }
        }

        fun exams(rows: List<JSONObject>) = rows.mapNotNull { row ->
            val title = row.text("course_name").ifBlank { return@mapNotNull null }
            StudyEvent(
                title, row.text("place_name"), row.text("exam_type_name"), row.text("date"),
                row.text("time_start").clock(), row.text("time_end").clock(),
                row.text("exam_task_id").ifEmpty { title }, finished = row.flag("finished") == true
            )
        }.also { require(rows.isEmpty() || it.isNotEmpty()) }.ordered()
    }
}

fun List<StudyEvent>.ordered() = distinctBy { it.key }.sortedWith(
    compareBy({ it.day.ifBlank { "~" } }, { it.start.ifBlank { "~" } }, { it.name })
)

@Serializable
data class Schedule(
    val term: Semester,
    val periods: List<Period>,
    val lessons: List<StudyEvent>,
    val ignored: Set<String> = emptySet()
) {
    val visible get() = lessons.filterNot { it.series in ignored }
}

@Serializable
data class Agenda(
    val owner: String,
    val schedule: Schedule? = null,
    val exams: List<StudyEvent>? = null,
    val examTerm: String = "",
    val coursesUpdated: Long = 0,
    val examsUpdated: Long = 0
)
