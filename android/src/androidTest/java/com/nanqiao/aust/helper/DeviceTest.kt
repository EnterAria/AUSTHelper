package com.nanqiao.aust.helper

import android.content.Intent
import android.graphics.Bitmap
import androidx.activity.compose.setContent
import androidx.compose.foundation.layout.safeDrawingPadding
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.asAndroidBitmap
import androidx.compose.ui.test.SemanticsNodeInteraction
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.assertIsEnabled
import androidx.compose.ui.test.assertIsNotEnabled
import androidx.compose.ui.test.captureToImage
import androidx.compose.ui.test.hasAnyAncestor
import androidx.compose.ui.test.hasScrollToIndexAction
import androidx.compose.ui.test.hasSetTextAction
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.isDialog
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.test.performScrollToIndex
import androidx.compose.ui.test.performTextInput
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.test.swipeUp
import androidx.compose.ui.test.junit4.createEmptyComposeRule
import androidx.compose.ui.test.onAllNodesWithText
import androidx.compose.ui.test.onNodeWithContentDescription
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
        val image = checkNotNull(InstrumentationRegistry.getInstrumentation().uiAutomation.takeScreenshot())
        saveImage(image, file)
    }

    private fun saveImage(image: Bitmap, file: String) {
        app.openFileOutput("$file.png", 0).use { output ->
            assertTrue(image.compress(Bitmap.CompressFormat.PNG, 100, output))
        }
    }

    private fun preview(destination: String, label: String, file: String) {
        val intent = Intent(app, MainActivity::class.java)
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TASK)
            .putExtra("destination", destination)
        ActivityScenario.launch<MainActivity>(intent).use {
            capture(label, file)
            if (destination == "courses") {
                fun week(index: Int) = compose.onNodeWithText(app.getString(R.string.week, index))
                val previous = compose.onNodeWithContentDescription(app.getString(R.string.previous_week))
                val next = compose.onNodeWithContentDescription(app.getString(R.string.next_week))
                previous.performClick()
                week(9).assertIsDisplayed()
                next.performClick()
                week(10).performClick()
                week(1).performClick()
                previous.assertIsNotEnabled()
                compose.onNodeWithText(app.getString(R.string.home)).performClick()
                compose.onNodeWithText(app.getString(R.string.timetable)).performClick()
                week(1).assertIsDisplayed()
                compose.onNodeWithContentDescription(app.getString(R.string.today)).performClick()
                week(10).assertIsDisplayed()
            }
            if (destination == "today") {
                compose.onNodeWithText(app.getString(R.string.all)).performClick()
                capture(app.getString(R.string.classes_exams), "study")
                compose.onNodeWithText(app.getString(R.string.me)).performClick()
                capture(app.getString(R.string.login_activities), "account")
                compose.onNodeWithText(app.getString(R.string.home)).performClick()
                compose.onNodeWithText(app.getString(R.string.square)).performClick()
                capture(app.getString(R.string.activities_hint), "activities")
                compose.onNodeWithText(app.getString(R.string.home)).performClick()
                compose.onNodeWithText(app.getString(R.string.activities_short)).performClick()
                compose.onNodeWithText(app.getString(R.string.activities_hint)).assertIsDisplayed()
                compose.onNodeWithText(app.getString(R.string.home)).performClick()
                compose.onNodeWithText(app.getString(R.string.login_academic)).performClick()
                val password = app.getString(R.string.academic_password)
                compose.waitUntil(8_000) {
                    compose.onAllNodesWithText(password, useUnmergedTree = true).fetchSemanticsNodes().isNotEmpty()
                }
                compose.onNodeWithText(password).assertIsDisplayed()
                val field = compose.onNodeWithText(app.getString(R.string.api_key))
                val configured = "aust-jw.txt" in app.assets.list("").orEmpty()
                if (InstrumentationRegistry.getArguments().getString("configured") == "true") {
                    assertTrue("Missing login fixture", configured)
                }
                if (configured) {
                    field.assertDoesNotExist()
                    compose.onNodeWithText(app.getString(R.string.import_key)).assertDoesNotExist()
                    val submit = compose.onNodeWithText(app.getString(R.string.login))
                    submit.assertIsNotEnabled()
                    val sheet = compose.onNode(isDialog())
                    sheet.assertIsDisplayed()
                    saveImage(sheet.captureToImage().asAndroidBitmap(), "login")
                    compose.onNodeWithText(app.getString(R.string.student_id)).performTextInput("fixture")
                    compose.onNodeWithText(password).performTextInput("sample")
                    submit.assertIsEnabled()
                } else {
                    field.assertExists()
                }
            }
        }
    }

    private fun assertMatchingButtons(first: SemanticsNodeInteraction, second: SemanticsNodeInteraction) {
        val left = first.fetchSemanticsNode().boundsInRoot
        val right = second.fetchSemanticsNode().boundsInRoot
        assertEquals(left.top, right.top, 1f)
        assertEquals(left.width, right.width, 1f)
        assertEquals(left.height, right.height, 1f)
        assertTrue(left.right < right.left)
    }

    @Test fun activityDescriptionStopsAboveActions() {
        val description = "请提前到场，按照志愿者的指引有序入场。\n".repeat(38) + "感谢参与，期待下次活动再见！"
        val row = JSONObject().put("id", 1).put("name", "校园文化艺术节").put("status", 5)
            .put("startTime", System.currentTimeMillis() + 7_200_000).put("applyStatus", 2)
            .put("signSwitch", 1).put("signWay", "1,2").put("introduce", description)
            .put("isSubmitWork", 1).put("attendanceType", 1).put("hours", 5)
            .put("joinMemberCount", 186).put("peopleLimit", 280)
        withActivity(row) {
            val cancel = app.getString(R.string.cancel_enroll)
            compose.waitUntil(20_000) {
                compose.onAllNodesWithText(cancel).fetchSemanticsNodes().isNotEmpty()
            }
            val body = compose.onNodeWithText(description)
            val button = compose.onNodeWithText(cancel)
            assertMatchingButtons(button, compose.onNodeWithText(app.getString(R.string.scan)))
            val top = button.fetchSemanticsNode().boundsInRoot.top
            repeat(3) {
                body.performTouchInput { swipeUp() }
                compose.waitForIdle()
                assertEquals(top, button.fetchSemanticsNode().boundsInRoot.top, 1f)
                assertTrue(body.fetchSemanticsNode().boundsInRoot.bottom <= top)
            }
            capture(app.getString(R.string.scan), "activity-detail")
        }
    }

    @Test fun assignmentActionsStayVisibleWhileEditing() {
        val row = JSONObject().put("id", 2).put("name", "校园志愿服务 · 活动总结")
            .put("status", 8).put("applyStatus", 2).put("isSubmitWork", 1)
        withActivity(row) {
            val submit = app.getString(R.string.work_submit)
            val attach = app.getString(R.string.work_add)
            compose.waitUntil(20_000) {
                compose.onAllNodesWithText(submit).fetchSemanticsNodes().isNotEmpty()
            }
            compose.onNodeWithText(submit).performScrollTo().performClick()
            compose.waitUntil(10_000) {
                compose.onAllNodesWithText(attach).fetchSemanticsNodes().isNotEmpty()
            }
            val send = compose.onNode(hasText(submit) and hasAnyAncestor(isDialog()))
            send.assertIsDisplayed().assertIsNotEnabled()
            compose.onNode(hasSetTextAction()).performTextInput("这次活动让我学会了更好地配合团队。")
            val add = compose.onNodeWithText(attach).assertIsDisplayed()
            send.assertIsDisplayed().assertIsEnabled()
            assertMatchingButtons(add, send)
            capture(attach, "activity-work")
            send.performClick()
            compose.onNodeWithText(app.getString(R.string.work_confirm)).assertIsDisplayed()
            compose.onNodeWithText(app.getString(R.string.cancel)).performClick()
            compose.onNodeWithContentDescription(app.getString(R.string.back)).performClick()
            compose.waitUntil(10_000) {
                compose.onAllNodesWithText(attach).fetchSemanticsNodes().isEmpty()
            }
        }
    }

    private fun withActivity(row: JSONObject, verify: () -> Unit) {
        val vault = Vault(app)
        val sample = requireNotNull(CampusActivity.parse(row))
        assertNull(vault.account(Service.Activities).session)
        try {
            vault.save(Service.Activities, AccountData(Session("fixture", "测试", "offline")))
            ActivityScenario.launch(MainActivity::class.java).use { scenario ->
                scenario.onActivity { activity ->
                    activity.setContent {
                        CampusTheme {
                            Surface(Modifier.safeDrawingPadding()) {
                                if (activity.model.ready) ActivityDetailContent(activity.model, sample)
                            }
                        }
                    }
                }
                verify()
            }
        } finally {
            vault.save(Service.Activities, AccountData())
        }
    }

    @Test fun squareSearchAndDetail() {
        val activities = (1..30).map { id ->
            checkNotNull(CampusActivity.parse(JSONObject().put("id", id.toString()).put("name", "活动 $id")))
        }
        var opened = ""
        ActivityScenario.launch(MainActivity::class.java).use { scenario ->
            scenario.onActivity { activity ->
                activity.setContent {
                    CampusTheme {
                        Surface(Modifier.safeDrawingPadding()) {
                            ActivityList(0, record = {}, detail = { opened = it }) { filter, _ ->
                                ActivityPage(activities.filter { it.name.contains(filter.query) }, more = false)
                            }
                        }
                    }
                }
            }
            val field = compose.onNode(hasSetTextAction())
            val top = field.assertIsDisplayed().fetchSemanticsNode().boundsInRoot.top
            compose.onNode(hasScrollToIndexAction()).performScrollToIndex(18)
            assertEquals(top, field.assertIsDisplayed().fetchSemanticsNode().boundsInRoot.top, 1f)
            field.performTextInput("24")
            compose.waitUntil(8_000) {
                compose.onAllNodesWithText("活动 24").fetchSemanticsNodes().isNotEmpty()
            }
            compose.onNodeWithText("活动 24").performScrollTo().assertIsDisplayed().performClick()
            compose.runOnIdle { assertEquals("24", opened) }
            compose.onNodeWithContentDescription(app.getString(R.string.clear)).performClick()
            compose.onNodeWithText("活动 1").performScrollTo().assertIsDisplayed()
        }
    }

    @Test fun studySearchStaysPinned() {
        ActivityScenario.launch(MainActivity::class.java).use { scenario ->
            scenario.onActivity { activity ->
                activity.setContent {
                    CampusTheme {
                        Surface(Modifier.safeDrawingPadding()) {
                            StudySearchPage(R.string.search_subject, signedIn = true) { query ->
                                for (index in 1..50) {
                                    if (index.toString().contains(query)) Text("课程 $index")
                                }
                            }
                        }
                    }
                }
            }
            val field = compose.onNode(hasSetTextAction())
            val top = field.assertIsDisplayed().fetchSemanticsNode().boundsInRoot.top
            compose.onNodeWithText("课程 12").performScrollTo().performTouchInput { swipeUp() }
            compose.onNodeWithText("课程 50").performScrollTo().assertIsDisplayed()
            assertEquals(top, field.assertIsDisplayed().fetchSemanticsNode().boundsInRoot.top, 1f)
            field.performTextInput("24")
            compose.onNodeWithText("课程 24").assertIsDisplayed()
            assertEquals(top, field.assertIsDisplayed().fetchSemanticsNode().boundsInRoot.top, 1f)
            compose.onNodeWithContentDescription(app.getString(R.string.clear)).performClick()
            compose.onNodeWithText("课程 1").assertIsDisplayed()
        }
    }

    @Test fun nativeScreensAndAccountIsolation() {
        val vault = Vault(app)
        val now = System.currentTimeMillis()
        val monday = LocalDate.now(campusZone).with(java.time.DayOfWeek.MONDAY)
        val term = Semester("sample", "测试学期", monday.minusWeeks(9).toString(), monday.plusWeeks(1).toString())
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
