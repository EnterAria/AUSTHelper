package com.nanqiao.aust.helper

import androidx.annotation.StringRes
import java.net.URL
import java.net.URLEncoder
import java.security.MessageDigest
import java.util.Base64
import java.util.UUID
import javax.net.ssl.HttpsURLConnection
import kotlin.random.Random
import kotlinx.coroutines.async
import kotlinx.coroutines.awaitAll
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.ensureActive
import kotlinx.serialization.Serializable
import org.json.JSONArray
import org.json.JSONObject

class CampusError(@get:StringRes val resource: Int) : Exception()
class Expired : Exception()
class Rejected(val reason: String) : Exception()

enum class Service(@get:StringRes val label: Int) {
    Academic(R.string.academic), Activities(R.string.activities)
}

@Serializable
data class Session(
    val account: String,
    val name: String,
    val token: String,
    val secret: String = "",
    val business: String = "",
    val campus: String = "",
    val college: String = "",
    val owner: String = UUID.randomUUID().toString(),
    val password: String? = null
)

private fun send(endpoint: String, post: String?, header: String, token: String): JSONObject {
    val connection = URL(endpoint).openConnection() as HttpsURLConnection
    try {
        connection.connectTimeout = 15_000
        connection.readTimeout = 20_000
        connection.instanceFollowRedirects = false
        connection.useCaches = false
        connection.setRequestProperty("Content-Type", "application/x-www-form-urlencoded")
        if (token.isNotEmpty()) connection.setRequestProperty(header, token)
        if (post != null) {
            connection.requestMethod = "POST"
            connection.doOutput = true
            connection.outputStream.use { it.write(post.toByteArray()) }
        }
        if (connection.responseCode == 401 && token.isNotEmpty()) throw Expired()
        if (connection.responseCode !in 200..299) throw CampusError(R.string.service_error)
        return connection.inputStream.bufferedReader().use { JSONObject(it.readText()) }
    } finally {
        connection.disconnect()
    }
}

class MobileApi(private val user: Session) {
    companion object {
        // MobileJwClient signs sorted values before appending metadata to the request.
        fun body(fields: Map<String, String>, key: String, time: Long, random: Int): String {
            val sorted = fields.toSortedMap()
            val input = (listOf(key) + sorted.values + listOf(time.toString(), random.toString())).joinToString("|")
            val digest = MessageDigest.getInstance("MD5").digest(input.toByteArray())
            sorted["sign"] = digest.joinToString("") { "%02X".format(it) }
            sorted["timestamp"] = time.toString()
            sorted["random"] = random.toString()
            return sorted.entries.joinToString("") { "&${it.key}=${it.value}" }
        }

        private fun call(path: String, fields: Map<String, String>, key: String, token: String): String {
            val payload = body(fields, key, System.currentTimeMillis(), Random.nextInt(100000))
            val reply = send("https://jwglyd.aust.edu.cn/app-ws/ws/app-service$path", payload, "token", token)
            if (reply.text("err_code") != "00000") throw Rejected(reply.text("err_msg"))
            return Base64.getMimeDecoder().decode(reply.text("business_data")).toString(Charsets.UTF_8)
        }

        fun login(account: String, password: String, key: String): Session {
            if (key.isBlank()) throw CampusError(R.string.missing_key)
            val params = mapOf("user_code" to account, "passwd" to Base64.getEncoder().encodeToString(password.toByteArray()))
            val data = JSONObject(call("/login", params, key, ""))
            val profile = data.getJSONObject("user_info")
            val session = Session(account, profile.text("user_name"), data.text("token"), data.text("secret"),
                college = profile.text("depart_name"))
            require(session.token.isNotEmpty() && session.secret.isNotEmpty())
            val types = profile.rows("biz_type_infos").firstOrNull()
            var business = types?.text("id").orEmpty()
            var campus = types?.text("campus_id").orEmpty()
            if (business.isEmpty() || campus.isEmpty()) {
                val params = mapOf("identity" to data.text("cur_identity").ifBlank { "0" })
                val extra = MobileApi(session).rows("/common/get-biz-types", params, false).firstOrNull()
                business = extra?.text("id").orEmpty().ifEmpty { business }
                campus = extra?.text("campus_id").orEmpty().ifEmpty { campus }
            }
            return session.copy(business = business, campus = campus)
        }
    }

    private fun request(path: String, params: Map<String, String>, business: Boolean): String {
        val fields = params.toMutableMap()
        fields["token"] = user.token
        if (business) fields["biz_type_id"] = user.business
        return call(path, fields, user.secret, user.token)
    }

    private fun rows(path: String, params: Map<String, String> = emptyMap(), business: Boolean = true) =
        JSONArray(request(path, params, business)).records()

    private fun data(path: String, params: Map<String, String> = emptyMap(), business: Boolean = true) =
        JSONObject(request(path, params, business))

    fun valid() = data("/check-token", business = false).flag("valid")
    fun semester() = Semester.current(data("/common/get-semester"))

    private fun termParams(term: Semester) = mapOf("semester_id" to term.id, "campus_id" to user.campus)
    private fun periods(term: Semester) = Period.parse(rows("/time/setting/course-unit", termParams(term)))

    suspend fun schedule(term: Semester): Schedule = coroutineScope {
        val periods = periods(term)
        val lessons = mutableListOf<StudyEvent>()
        for (batch in (1..term.weeks).chunked(3)) {
            ensureActive()
            val requests = batch.map { week ->
                async {
                    val range = term.range(week)
                    val params = mapOf("semester_id" to term.id, "start_date" to range.start.toString(),
                        "end_date" to range.endInclusive.toString())
                    val data = rows("/student/course/schedule/get-course-tables", params)
                    StudyEvent.lessons(data, range, periods)
                }
            }
            lessons += requests.awaitAll().flatten()
        }
        Schedule(term, periods, lessons.ordered())
    }

    fun exams(term: Semester) = StudyEvent.exams(
        rows("/student/exam/schedule/lesson/get-exam-tasks", mapOf("semester_id" to term.id))
    )

    fun grades() = Transcript.parse(data("/student/exam/grade/get-grades", mapOf("kind" to "all")))

    fun plan(grades: Transcript): List<PlanModule> = data("/student/course/plan/my-plan")
        .getJSONArray("plan_course_groups").records().map { PlanModule(it, grades.best) }

    fun profile() = rows("/student/user/detail").map { group ->
        group.text("title") to group.rows("content").filter { it.text("content").isNotBlank() }
            .map { it.text("title") to it.text("content") }
    }

    fun filters(): RoomFilters {
        val term = semester()
        val buildings = rows("/room/borrow/campus/building/search", business = false).flatMap { campus ->
            campus.rows("buildings").mapNotNull { item ->
                val id = item.text("id").ifEmpty { return@mapNotNull null }
                val title = item.text("name").ifEmpty { return@mapNotNull null }
                Building(id, listOf(campus.text("name"), title).filter(String::isNotEmpty).joinToString(" · "))
            }
        }
        if (buildings.isEmpty()) throw CampusError(R.string.no_buildings)
        val periods = runCatching { periods(term) }.getOrDefault(emptyList())
        val max = runCatching { data("/room/borrow/apply/max-unit", termParams(term), false).optInt("max_unit") }
            .getOrNull()?.takeIf { it in 1..24 } ?: (periods.lastOrNull()?.number ?: 12).coerceAtMost(24)
        return RoomFilters(buildings, periods, max)
    }

    fun rooms(date: String, building: String, periods: Int): List<Room> {
        val params = mapOf("start_date" to date, "end_date" to date, "building_id" to building)
        return Room.parse(rows("/room/borrow/occupancy/search", params, false), date, periods)
    }
}

class ActivityApi(private val token: String) {
    private fun response(path: String, fields: Map<String, Any>, post: Boolean): JSONObject {
        val encoded = "params=" + URLEncoder.encode(JSONObject(fields).toString(), "UTF-8").replace("+", "%20")
        val url = "https://win.9xueqi.com/api/app/client/v1/$path" + if (post) "" else "?$encoded"
        val root = send(url, if (post) encoded else null, "Authorization", token)
        if (root.text("code") == "10001" && path != "token") throw Expired()
        if (root.text("code") != "0") throw Rejected(root.text("msg"))
        return root
    }

    private fun request(path: String, fields: Map<String, Any>, post: Boolean = false): JSONObject {
        val root = response(path, fields, post)
        return if (post) root.optJSONObject("data") ?: JSONObject() else root.getJSONObject("data")
    }

    fun login(account: String, password: String): Session {
        val fields = mapOf("schoolCode" to "10361", "code" to account, "password" to password)
        val access = request("token", fields, true).text("access_token")
        require(access.isNotEmpty())
        val name = runCatching { ActivityApi(access).request("student/user/my/info", mapOf("id" to "")).text("name") }
            .getOrDefault("")
        return Session(account, name, access)
    }

    fun activities(filter: ActivityFilter, page: Int): ActivityPage {
        val params = mutableMapOf<String, Any>("status" to filter.codes, "pageSize" to 10, "pageNum" to page)
        val path: String
        if (filter.scope == ActivityScope.Homework) {
            path = "activity/submit/homework/list"
            params.remove("status")
        } else if (filter.mine) {
            path = "activity/my-list"
            params["applyStatus"] = ""
            params["queryType"] = ""
        } else {
            path = "page/activity/list"
            params.putAll(mapOf("sortType" to filter.sort, "search" to filter.query.trim(), "classifyId" to 0,
                "level" to 0, "organizationName" to "", "fieldType" to "activity_iseErollment", "keyWord" to "switch"))
        }
        val data = request(path, params)
        val items = data.getJSONArray("list").records().mapNotNull(CampusActivity::parse)
        val total = data.optInt("total")
        val more = if (total > 0) items.isNotEmpty() && page * 10 < total else items.size == 10
        return ActivityPage(items, more)
    }

    fun detail(id: String): CampusActivity {
        val data = request("activity/detail/participant", mapOf("id" to id))
        return requireNotNull(CampusActivity.parse(data)?.takeIf { it.id == id })
    }

    fun work(id: String): ActivityWork {
        val row = request("activity/query/work_3_0_1", mapOf("activityId" to id))
        return ActivityWork.parse(id, row)
    }

    fun submit(id: String, work: ActivityWork, uploads: List<WorkUpload>) {
        require(work.valid && work.files.size + uploads.size <= 9)
        val attachments = JSONArray(work.files)
        if (uploads.isNotEmpty()) {
            val credentials = request("common/aliyun/sts/assume-role", emptyMap())
            for (file in uploads) attachments.put(file.upload(credentials))
        }
        request("activity/submit/work_3_0_1", mapOf("activityId" to id, "introduce" to work.text,
            "attachment" to attachments), post = true)
    }

    fun notices(id: String, page: Int) = request("activity/noticeList",
        mapOf("activityId" to id, "pageNum" to page, "pageSize" to 20))

    fun attendance(id: String): List<JSONObject> {
        val user = request("student/user/my/info", mapOf("id" to "")).text("id")
        require(user.isNotEmpty())
        return response("activity/sign/one/list", mapOf("userId" to user, "activityId" to id), post = true)
            .getJSONArray("data").records()
    }

    fun record(): ActivityRecord {
        val achievement = request("student/achievement/detail-app", mapOf("id" to ""))
        val transcript = request("student/user/transcript", mapOf("pageNum" to 1, "pageSize" to 20, "scoreStatus" to 0))
        return ActivityRecord(achievement.optJSONObject("user") ?: JSONObject(), achievement.rows("tags"), transcript.rows("list"))
    }

    fun enroll(id: String, cancellation: String?) {
        if (cancellation == null) {
            request("activity/enroll/person", mapOf("id" to id), true)
        } else {
            request("activity/enroll/cancel/person", mapOf("id" to id, "applyInfo" to cancellation.trim()), true)
        }
    }

    fun attend(code: AttendanceCode) {
        request("activity/sign/in-out", mapOf("id" to code.activity, "userId" to code.user, "type" to code.type,
            "sp" to code.sp), true)
    }
}
