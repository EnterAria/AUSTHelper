package com.nanqiao.aust.helper

import androidx.annotation.StringRes
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.outlined.ArrowForward
import androidx.compose.material.icons.automirrored.outlined.KeyboardArrowRight
import androidx.compose.material.icons.outlined.*
import androidx.compose.material3.*
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.ColorFilter
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import java.time.LocalDate

@Composable
fun TodayPage(model: CampusModel, open: (Screen) -> Unit) {
    val now = LocalNow.current
    val today = campusDay(now)
    val lessons = model.agenda?.schedule?.visible.orEmpty().filter { it.upcoming(now) }
    Page(spacing = 20.dp) {
        TodayCard(model, lessons.firstOrNull(), open)
        if (model.academic.signedIn) {
            (model.scheduleError ?: model.examError)?.let { Status(it, model::refresh) }
            val later = lessons.drop(1).filter { it.day == today.toString() }
            if (later.isNotEmpty()) {
                SectionTitle(R.string.later)
                later.forEach { EventRow(it) { open(Screen.Courses) } }
            }
            model.agenda?.exams?.firstOrNull { it.upcoming(now) }?.let { exam ->
                SectionTitle(R.string.next_exam)
                EventRow(exam) { open(Screen.Exams) }
            }
        }
        Column {
            SectionHeading(R.string.study_services) {
                TextButton(onClick = { open(Screen.Academic) }) {
                    Text(stringResource(R.string.all))
                    Icon(Icons.AutoMirrored.Outlined.KeyboardArrowRight, null, Modifier.size(18.dp))
                }
            }
            CampusGroup { ServiceGrid(open) }
        }
        Column {
            SectionHeading(R.string.activities) { ScanButton(model, null, compact = true) }
            CampusGroup {
                CampusRow(Icons.Outlined.Explore, Screen.Activities, stringResource(R.string.square)) {
                    open(Screen.Activities)
                }
                CampusDivider()
                CampusRow(Screen.Record.icon, Screen.Record, stringResource(R.string.hours_record)) {
                    open(Screen.Record)
                }
            }
        }
    }
}

@Composable
private fun TodayCard(model: CampusModel, next: StudyEvent?, open: (Screen) -> Unit) {
    val now = LocalNow.current
    val today = campusDay(now)
    val table = model.agenda?.schedule
    val signedIn = model.academic.signedIn
    val blue = Color(0xFF0A2E75)
    Surface(shape = RoundedCornerShape(26.dp), contentColor = Color.White) {
        Box(Modifier.fillMaxWidth().background(Brush.linearGradient(listOf(Color(0xFF1A66D6), blue)))) {
            Box(Modifier.matchParentSize()) {
                Image(painterResource(R.drawable.seal), null, Modifier.size(204.dp)
                    .align(Alignment.BottomEnd).offset(x = 42.dp, y = 44.dp).alpha(0.135f),
                    colorFilter = ColorFilter.tint(Color.White))
            }
            Column(Modifier.padding(22.dp), verticalArrangement = Arrangement.spacedBy(16.dp)) {
                Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                    Icon(Icons.Outlined.CalendarMonth, null, Modifier.size(18.dp))
                    Spacer(Modifier.width(7.dp))
                    Text(today.label(), Modifier.weight(1f), style = MaterialTheme.typography.titleSmall)
                    val term = table?.term
                    if (signedIn && term != null && today in term.start..term.end) {
                        Text(stringResource(R.string.week, term.week(today)), style = MaterialTheme.typography.titleSmall)
                    }
                }
                Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
                    when {
                        !signedIn -> {
                            Text(stringResource(R.string.day_schedule), style = MaterialTheme.typography.headlineMedium,
                                fontWeight = FontWeight.Bold)
                            Text(stringResource(R.string.day_hint), style = MaterialTheme.typography.bodyMedium)
                        }
                        next != null -> {
                            val label = when {
                                next.current(now) -> stringResource(R.string.in_progress)
                                next.day == today.toString() -> stringResource(R.string.next_class)
                                else -> stringResource(R.string.next_day_class) + " · " + LocalDate.parse(next.day).label()
                            }
                            Text(label, style = MaterialTheme.typography.titleSmall)
                            Text(next.name, style = MaterialTheme.typography.headlineMedium, fontWeight = FontWeight.Bold)
                            Text(listOf(next.time, next.location).filter(String::isNotBlank).joinToString("  ·  "),
                                style = MaterialTheme.typography.titleMedium)
                            if (next.detail.isNotBlank()) Text(next.detail, style = MaterialTheme.typography.bodyMedium)
                        }
                        else -> Text(stringResource(when {
                            table != null -> R.string.today_free
                            model.syncing -> R.string.syncing
                            else -> R.string.pending_courses
                        }), style = MaterialTheme.typography.headlineSmall, fontWeight = FontWeight.Bold)
                    }
                }
                if (!signedIn || table != null || !model.syncing) {
                    Button(onClick = {
                        when {
                            !signedIn -> model.loginService = Service.Academic
                            table == null -> model.refresh()
                            else -> open(Screen.Courses)
                        }
                    }, colors = ButtonDefaults.buttonColors(containerColor = Color.White, contentColor = blue),
                        modifier = Modifier.heightIn(min = 48.dp)) {
                        Text(stringResource(when {
                            !signedIn -> if (model.academic.expired) R.string.relogin else R.string.login_academic
                            table == null -> R.string.refresh_schedule
                            else -> R.string.view_courses
                        }), fontWeight = FontWeight.Bold)
                        Spacer(Modifier.width(9.dp))
                        Icon(Icons.AutoMirrored.Outlined.ArrowForward, null, Modifier.size(18.dp))
                    }
                }
            }
        }
    }
}

@Composable
private fun SectionHeading(@StringRes title: Int, action: @Composable () -> Unit = {}) {
    Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
        Text(stringResource(title), Modifier.weight(1f), style = MaterialTheme.typography.titleLarge,
            fontWeight = FontWeight.Bold)
        action()
    }
}

@Composable
private fun CampusGroup(content: @Composable ColumnScope.() -> Unit) {
    val colors = MaterialTheme.colorScheme
    Surface(shape = RoundedCornerShape(22.dp),
        color = if (isSystemInDarkTheme()) colors.surfaceContainer else colors.surfaceContainerLowest) {
        Column(Modifier.fillMaxWidth(), content = content)
    }
}

@Composable
private fun ServiceGrid(open: (Screen) -> Unit) {
    val scale = LocalDensity.current.fontScale
    BoxWithConstraints(Modifier.fillMaxWidth().padding(horizontal = 8.dp, vertical = 14.dp)) {
        val columns = when {
            maxWidth >= 280.dp * scale -> 4
            maxWidth >= 140.dp * scale -> 2
            else -> 1
        }
        val services = listOf(Screen.Grades, Screen.Rooms, Screen.Progress, Screen.Exams)
        Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
            services.chunked(columns).forEach { row ->
                Row(Modifier.fillMaxWidth()) {
                    row.forEach { target ->
                        Column(Modifier.weight(1f).clickable { open(target) }.padding(vertical = 4.dp),
                            horizontalAlignment = Alignment.CenterHorizontally,
                            verticalArrangement = Arrangement.spacedBy(9.dp)) {
                            CampusIcon(target.icon, target, large = true)
                            Text(stringResource(target.title), style = MaterialTheme.typography.labelLarge,
                                textAlign = TextAlign.Center)
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun CampusIcon(icon: ImageVector, target: Screen, large: Boolean = false) {
    val dark = isSystemInDarkTheme()
    val tint = when (target) {
        Screen.Rooms, Screen.Plan -> if (dark) Color(0xFF57DAC2) else Color(0xFF008B79)
        Screen.Progress -> if (dark) Color(0xFFB6A7FF) else Color(0xFF6054D9)
        Screen.Exams, Screen.Record -> if (dark) Color(0xFFFFB762) else Color(0xFFE37B05)
        else -> if (dark) Color(0xFF87BCFF) else Color(0xFF126FE5)
    }
    val size = if (large) 46.dp else 38.dp
    Box(Modifier.size(size).background(tint.copy(alpha = 0.13f), RoundedCornerShape(34)),
        contentAlignment = Alignment.Center) {
        Icon(icon, null, Modifier.size(size * 0.55f), tint = tint)
    }
}

@Composable
private fun CampusDivider() {
    HorizontalDivider(Modifier.padding(start = 66.dp), color = MaterialTheme.colorScheme.outlineVariant.copy(alpha = 0.55f))
}

@Composable
fun CampusRow(icon: ImageVector, target: Screen, title: String, subtitle: String = "", onClick: () -> Unit) {
    Row(Modifier.fillMaxWidth().clickable(onClick = onClick).padding(horizontal = 16.dp, vertical = 13.dp),
        verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
        CampusIcon(icon, target)
        Column(Modifier.weight(1f)) {
            Text(title, style = MaterialTheme.typography.titleMedium)
            Subtle(subtitle)
        }
        Icon(Icons.AutoMirrored.Outlined.KeyboardArrowRight, null, tint = MaterialTheme.colorScheme.outline)
    }
}

@Composable
fun EventRow(event: StudyEvent, onClick: () -> Unit) {
    Surface(onClick = onClick, shape = MaterialTheme.shapes.medium,
        color = if (event.current(LocalNow.current)) MaterialTheme.colorScheme.tertiaryContainer
            else MaterialTheme.colorScheme.surfaceContainerLow) {
        Row(Modifier.fillMaxWidth().padding(16.dp), verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(16.dp)) {
            Column {
                Text(event.start.ifBlank { "—" }, style = MaterialTheme.typography.titleMedium,
                    color = MaterialTheme.colorScheme.primary)
                Subtle(event.end)
            }
            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(3.dp)) {
                Text(event.name, style = MaterialTheme.typography.titleMedium)
                Subtle(listOf(event.day, event.location).filter(String::isNotBlank).joinToString(" · "))
                Subtle(event.detail)
            }
        }
    }
}

@Composable
fun AcademicPage(model: CampusModel, open: (Screen) -> Unit) {
    Page(spacing = 20.dp) {
        CampusGroup {
            val session = model.academic.session
            if (model.academic.signedIn && session != null) {
                CampusRow(Screen.Profile.icon, Screen.Profile, session.name.ifBlank { session.account },
                    model.agenda?.schedule?.term?.title ?: session.account) { open(Screen.Profile) }
            } else {
                CampusRow(Screen.Account.icon, Screen.Account, stringResource(R.string.login_academic)) {
                    model.loginService = Service.Academic
                }
            }
        }
        StudyGroup(R.string.classes_exams, listOf(Screen.Courses, Screen.Exams, Screen.Rooms), open)
        StudyGroup(R.string.study_grades, listOf(Screen.Grades, Screen.Progress, Screen.Plan), open)
    }
}

@Composable
private fun StudyGroup(@StringRes title: Int, targets: List<Screen>, open: (Screen) -> Unit) {
    Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
        SectionHeading(title)
        CampusGroup {
            targets.forEachIndexed { index, target ->
                if (index > 0) CampusDivider()
                val label = if (target == Screen.Courses) R.string.schedule_title else target.title
                CampusRow(target.icon, target, stringResource(label)) { open(target) }
            }
        }
    }
}
