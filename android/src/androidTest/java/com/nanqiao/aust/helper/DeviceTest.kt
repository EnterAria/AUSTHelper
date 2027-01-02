package com.nanqiao.aust.helper

import android.content.Intent
import android.graphics.Bitmap
import androidx.compose.ui.graphics.asAndroidBitmap
import androidx.compose.ui.test.captureToImage
import androidx.compose.ui.test.junit4.createEmptyComposeRule
import androidx.compose.ui.test.onAllNodesWithText
import androidx.compose.ui.test.onRoot
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.test.core.app.ActivityScenario
import androidx.test.platform.app.InstrumentationRegistry
import java.time.LocalDate
import org.json.JSONObject
import org.junit.Assert.*
import org.junit.Rule
import org.junit.Test

class DeviceTest {
    @get:Rule val compose = createEmptyComposeRule()
    private val app = InstrumentationRegistry.getInstrumentation().targetContext

    @Test fun sharedRustAbi() {
        assertArrayEquals(doubleArrayOf(6.0, 3.0), StudyNative.summarize(
            doubleArrayOf(3.0, 4.0, 1.0, 0.0, 2.0, Double.NaN)), 0.0)
        assertTrue(StudyNative.summarize(doubleArrayOf())[1].isNaN())
        val day = JSONObject("""{"rooms":[{"room_name":"A101","occupy_units":"00100"},
            {"room_name":"A102","occupy_units":"0"}]}""")
        val rooms = Room.parse(listOf(day), "2026-09-02", 5)
        assertEquals(2, rooms[0].available(1, 2, "a1"))
        assertNull(rooms[0].available(2, 3, ""))
        assertNull(rooms[1].available(1, 2, ""))
    }

    private fun capture(label: String, file: String) {
        compose.waitUntil(20_000) {
            compose.onAllNodesWithText(label, useUnmergedTree = true).fetchSemanticsNodes().isNotEmpty()
        }
        compose.waitForIdle()
        val image = compose.onRoot().captureToImage().asAndroidBitmap()
        app.openFileOutput("$file.png", 0).use { output ->
            assertTrue(image.compress(Bitmap.CompressFormat.PNG, 100, output))
        }
    }

    private fun preview(destination: String, label: String, file: String) {
        val intent = Intent(app, MainActivity::class.java)
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            .putExtra("destination", destination)
        ActivityScenario.launch<MainActivity>(intent).use {
            capture(label, file)
            if (destination == "today") {
                compose.onNodeWithText(app.getString(R.string.all)).performClick()
                capture(app.getString(R.string.classes_exams), "study")
                compose.onNodeWithText(app.getString(R.string.me)).performClick()
                capture(app.getString(R.string.login_activities), "account")
                compose.onNodeWithText(app.getString(R.string.home)).performClick()
                compose.onNodeWithText(app.getString(R.string.square)).performClick()
                capture(app.getString(R.string.activities_hint), "activities")
                compose.onNodeWithText(app.getString(R.string.home)).performClick()
                compose.onNodeWithText(app.getString(R.string.login_academic)).performClick()
                compose.waitUntil(8_000) {
                    compose.onAllNodesWithText(app.getString(R.string.api_key), useUnmergedTree = true).fetchSemanticsNodes().isNotEmpty()
                }
            }
        }
    }

    @Test fun nativeScreensAndAccountIsolation() {
        val vault = Vault(app)
        val now = System.currentTimeMillis()
        val monday = LocalDate.now(campusZone).with(java.time.DayOfWeek.MONDAY)
        val term = Semester("sample", "测试学期", monday.minusWeeks(2).toString(), monday.plusWeeks(5).toString())
        val slots = (0..9).map { Period(it + 1, "%02d:00".format(8 + it), "%02d:45".format(8 + it)) }
        val subjects = listOf("高等数学", "大学英语", "数据结构", "线性代数", "计算机网络", "大学物理")
        val lessons = List(12) { index ->
            val slot = (index / 6 * 4) + (index % 2 * 2)
            val day = monday.plusDays((index % 6).toLong()).toString()
            StudyEvent(subjects[index % 6], "A${201 + index}", "", day, slots[slot].start, slots[slot + 1].end,
                "series-$index", slot + 1, slot + 2)
        }
        val exams = subjects.take(3).mapIndexed { index, name ->
            StudyEvent(name, "A${401 + index}", "期末考试", monday.plusDays(7L + index * 2L).toString(),
                "09:00", "11:00", "exam-$index")
        }
        val session = Session("fixture", "测试", "offline")
        assertNull(vault.account(Service.Academic).session)
        preview("today", app.getString(R.string.login_academic), "today")
        try {
            vault.save(Service.Academic, AccountData(session))
            vault.saveAgenda(Agenda(session.owner, Schedule(term, slots, lessons), exams, term.id, now, now))
            assertNull(vault.agenda("another-account"))
            assertEquals(12, vault.agenda(session.owner)?.schedule?.visible?.size)
            preview("courses", subjects.first(), "timetable")
            preview("exams", "09:00", "exams")
        } finally {
            vault.save(Service.Academic, AccountData())
            vault.saveAgenda(null)
        }
    }
}
