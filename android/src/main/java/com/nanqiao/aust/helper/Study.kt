package com.nanqiao.aust.helper

import org.json.JSONObject

object StudyNative {
    init { System.loadLibrary("auststudy") }
    external fun summarize(pairs: DoubleArray): DoubleArray
    external fun roomWindows(cells: CharArray, periods: Int): Boolean
}

private fun courseKey(name: String) = name.lowercase().filterNot { it.isWhitespace() || it in "()（）" }

private fun passed(score: String): Boolean? {
    score.toDoubleOrNull()?.let { return it >= 60 }
    val value = score.lowercase()
    if (listOf("不及格", "不合格", "未通过", "不通过", "未完成", "缺考", "fail", "否").any(value::contains)) return false
    if (listOf("及格", "合格", "通过", "优秀", "良好", "中等", "pass", "是", "完成").any(value::contains)) return true
    return null
}

data class Grade(val term: String, val name: String, val score: String, val credits: Double, val gpa: Double?, val passed: Boolean?)

data class Transcript(val officialGpa: String, val grades: List<Grade>) {
    val best = grades.groupBy { courseKey(it.name) }.mapValues { (_, attempts) ->
        attempts.maxWith(compareBy({ it.passed == true }, { it.score.toDoubleOrNull() ?: Double.NEGATIVE_INFINITY }))
    }

    companion object {
        fun parse(data: JSONObject) = Transcript(data.text("total_gp"), data.getJSONArray("semester_lessons").records().flatMap { term ->
            term.rows("lessons").mapNotNull { row ->
                val name = row.text("course_name").ifEmpty { return@mapNotNull null }
                val score = row.text("score_text")
                Grade(
                    term.text("code", "id"), name, score, row.number("course_credit").coerceAtLeast(0.0),
                    row.text("course_gp").toDoubleOrNull()?.takeIf { it.isFinite() && it >= 0 },
                    row.flag("passed") ?: passed(score)
                )
            }
        })

        fun summary(grades: List<Grade>): DoubleArray {
            val pairs = DoubleArray(grades.size * 2)
            grades.forEachIndexed { index, grade ->
                pairs[index * 2] = grade.credits
                pairs[index * 2 + 1] = grade.gpa ?: Double.NaN
            }
            return StudyNative.summarize(pairs)
        }
    }
}

data class PlanCourse(val name: String, val code: String, val note: String, val credits: Double, val grade: Grade?) {
    val earned get() = if (grade?.passed == true) credits.takeIf { it > 0 } ?: grade.credits else 0.0
}

class PlanModule(item: JSONObject, best: Map<String, Grade>) {
    val name = item.text("name", "course_type_name", "id")
    val note = item.text("remark")
    val children: List<PlanModule> = item.rows("plan_course_groups").map { PlanModule(it, best) }
    val courses = item.rows("plan_courses").mapNotNull {
        val name = it.text("course_name").ifEmpty { return@mapNotNull null }
        PlanCourse(name, it.text("course_code"), it.text("remark"), it.number("credits"), best[courseKey(name)])
    }
    val required: Double = item.number("credits").takeIf { it > 0 }
        ?: (courses.sumOf { it.credits } + children.sumOf { it.required })
    val earned: Double = (courses.sumOf { it.earned } + children.sumOf { it.earned }).coerceAtMost(required)
    val count: Int = courses.size + children.sumOf { it.count }
    val completed: Int = courses.count { it.grade?.passed == true } + children.sumOf { it.completed }
}

data class Building(val id: String, val title: String)
data class RoomFilters(val buildings: List<Building>, val periods: List<Period>, val limit: Int)
data class Room(val name: String, val code: String, val floor: String, val capacity: String, val type: String, val windows: CharArray) {
    fun available(from: Int, to: Int, query: String): Int? {
        val through = windows.getOrNull(from - 1)?.code ?: return null
        if (to < from || to > through) return null
        return through.takeIf { name.contains(query, true) || code.contains(query, true) }
    }

    companion object {
        fun parse(days: List<JSONObject>, date: String, count: Int): List<Room> {
            require(count in 1..24)
            val rows = days.filter { it.text("date").let { d -> d.isEmpty() || d == date } }
                .flatMap { it.rows("rooms") }
                .filter { it.text("room_name", "name").isNotEmpty() && it.text("occupy_units").isNotEmpty() }
            if (rows.isEmpty()) return emptyList()
            val matrix = CharArray(rows.size * count)
            rows.forEachIndexed { index, row ->
                row.text("occupy_units").take(count).toCharArray(matrix, index * count)
            }
            check(StudyNative.roomWindows(matrix, count))
            return rows.mapIndexed { index, row ->
                Room(
                    row.text("room_name", "name"), row.text("room_code", "code"), row.text("floor"),
                    row.text("room_capacity", "capacity"), row.text("room_type", "type"),
                    matrix.copyOfRange(index * count, (index + 1) * count)
                )
            }.sortedBy { it.name }
        }
    }
}
