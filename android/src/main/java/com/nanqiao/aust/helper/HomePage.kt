package com.nanqiao.aust.helper

import androidx.compose.foundation.layout.*
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import androidx.compose.foundation.Image
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.graphics.ColorFilter
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.text.font.FontWeight

@Composable
fun TodayPage(model: CampusModel, open: (Screen) -> Unit) {
    val now = LocalNow.current
    val today = campusDay(now)
    val table = model.agenda?.schedule
    val lessons = table?.visible.orEmpty().filter { it.upcoming(now) }
    val next = lessons.firstOrNull()
    val signedIn = model.academic.signedIn
    val exam = model.agenda?.exams?.firstOrNull { it.upcoming(now) }
    val colors = MaterialTheme.colorScheme
    Page {
        Surface(shape = MaterialTheme.shapes.extraLarge, color = colors.primaryContainer) {
            Box(Modifier.fillMaxWidth()) {
                Image(painterResource(R.drawable.seal), null, Modifier.size(215.dp)
                    .align(Alignment.BottomEnd).offset(x = 52.dp, y = 42.dp).alpha(0.1f),
                    colorFilter = ColorFilter.tint(colors.onPrimaryContainer))
                Column(Modifier.padding(24.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
                    val week = table?.term?.week(today)
                    val suffix = if (week != null && week > 0 && today <= table.term.end)
                        "   ·   " + stringResource(R.string.week, week) else ""
                    Text(today.label() + suffix, style = MaterialTheme.typography.titleSmall)
                    if (next != null) {
                        Text(stringResource(if (next.current(now)) R.string.in_progress else R.string.next_class),
                            style = MaterialTheme.typography.labelLarge)
                        Text(next.name, style = MaterialTheme.typography.headlineMedium, fontWeight = FontWeight.Bold)
                        Text(listOf(next.day, next.time, next.location).filter(String::isNotEmpty).joinToString("   "),
                            style = MaterialTheme.typography.bodyLarge)
                    } else {
                        Text(stringResource(if (signedIn && table != null) R.string.no_upcoming else R.string.app_name),
                            style = MaterialTheme.typography.headlineLarge, fontWeight = FontWeight.Bold)
                        Text(stringResource(when {
                            !signedIn -> R.string.home_hint
                            model.syncing -> R.string.syncing
                            table == null -> R.string.pending_courses
                            else -> R.string.today_free
                        }), style = MaterialTheme.typography.bodyLarge)
                    }
                    Button(onClick = {
                        if (signedIn) open(Screen.Courses) else model.loginService = Service.Academic
                    }, Modifier.heightIn(min = 48.dp)) {
                        Icon(if (signedIn) Icons.Outlined.CalendarMonth else Icons.Outlined.AccountCircle, null)
                        Spacer(Modifier.width(10.dp))
                        Text(stringResource(if (signedIn) R.string.view_courses else R.string.login_academic))
                    }
                }
            }
        }
        (model.scheduleError ?: model.examError)?.let { Status(it, model::refresh) }
        if (exam != null) {
            SectionTitle(R.string.next_exam)
            EventRow(exam) { open(Screen.Exams) }
        }
        val later = lessons.drop(1).filter { it.day == today.toString() }
        if (later.isNotEmpty()) {
            SectionTitle(R.string.later)
            later.forEach { EventRow(it) { open(Screen.Courses) } }
        }
        SectionTitle(R.string.services)
        BoxWithConstraints {
            val columns = if (maxWidth >= 590.dp) 4 else 2
            val services = listOf(Screen.Grades, Screen.Rooms, Screen.Progress, Screen.Exams)
            Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                services.chunked(columns).forEach { row ->
                    Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                        row.forEach { target ->
                            val primary = target == Screen.Grades || target == Screen.Exams
                            Surface(onClick = { open(target) }, Modifier.weight(1f),
                                color = colors.surfaceContainer, shape = MaterialTheme.shapes.large) {
                                Column(Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
                                    Surface(color = if (primary) colors.secondaryContainer else colors.tertiaryContainer,
                                        shape = CircleShape) {
                                        Icon(target.icon, null, Modifier.padding(10.dp))
                                    }
                                    Text(stringResource(target.title), fontWeight = FontWeight.Medium,
                                        style = MaterialTheme.typography.titleMedium)
                                }
                            }
                        }
                    }
                }
            }
        }
        LinkRow(Screen.Activities.icon, R.string.activities, stringResource(R.string.activities_subtitle)) { open(Screen.Activities) }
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
    Page {
        if (!model.academic.signedIn) LoginPrompt(model)
        listOf(Screen.Courses, Screen.Exams, Screen.Grades, Screen.Progress, Screen.Plan, Screen.Rooms, Screen.Profile)
            .forEach { LinkRow(it.icon, it.title) { open(it) } }
    }
}
