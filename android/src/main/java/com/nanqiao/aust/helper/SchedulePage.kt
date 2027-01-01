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
import androidx.compose.foundation.background
import androidx.compose.foundation.pager.HorizontalPager
import androidx.compose.foundation.pager.rememberPagerState
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.sp
import java.time.LocalDate
import java.time.format.TextStyle
import java.util.Locale
import kotlinx.coroutines.launch

@Composable
fun TimetablePage(model: CampusModel) {
    val table = model.agenda?.schedule
    if (table == null) {
        Page {
            if (!model.academic.signedIn) LoginPrompt(model)
            else if (!model.syncing) Status(model.scheduleError ?: stringResource(R.string.pending_courses), model::refresh)
        }
        return
    }
    key(table.term.id) { WeekBrowser(table, model) }
}

@Composable
private fun WeekBrowser(table: Schedule, model: CampusModel) {
    val term = table.term
    val today = campusDay(LocalNow.current)
    val current = term.week(today).coerceIn(1, term.weeks)
    val scope = rememberCoroutineScope()
    val pager = rememberPagerState(initialPage = current - 1) { term.weeks }
    val context = LocalContext.current
    val largeType = LocalDensity.current.fontScale > 1.25f
    var list by rememberSaveable { mutableStateOf(largeType) }
    var showIgnored by rememberSaveable { mutableStateOf(false) }
    var selected by remember { mutableStateOf<List<StudyEvent>>(emptyList()) }
    val visible = remember(table, showIgnored) { if (showIgnored) table.lessons else table.visible }
    Column(Modifier.fillMaxSize().padding(horizontal = 8.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
        if (model.academic.expired) LoginPrompt(model)
        model.scheduleError?.let { Status(it, model::refresh) }
        Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
            IconButton(onClick = { scope.launch { pager.animateScrollToPage(pager.currentPage - 1) } },
                enabled = pager.currentPage > 0) {
                Icon(Icons.Outlined.ChevronLeft, stringResource(R.string.previous_week))
            }
            Picker("", pager.currentPage + 1, (1..term.weeks).toList(), { context.getString(R.string.week, it) }) {
                scope.launch { pager.scrollToPage(it - 1) }
            }
            IconButton(onClick = { scope.launch { pager.animateScrollToPage(pager.currentPage + 1) } },
                enabled = pager.currentPage < term.weeks - 1) {
                Icon(Icons.Outlined.ChevronRight, stringResource(R.string.next_week))
            }
            Spacer(Modifier.weight(1f))
            if (pager.currentPage + 1 != current) IconButton(onClick = { scope.launch { pager.scrollToPage(current - 1) } }) {
                Icon(Icons.Outlined.Today, stringResource(R.string.today))
            }
            if (table.ignored.isNotEmpty()) IconToggleButton(showIgnored, { showIgnored = it }) {
                Icon(if (showIgnored) Icons.Outlined.Visibility else Icons.Outlined.VisibilityOff,
                    stringResource(R.string.ignored))
            }
            IconButton(onClick = { list = !list }) {
                Icon(if (list) Icons.Outlined.GridView else Icons.Outlined.ViewAgenda,
                    stringResource(if (list) R.string.week_view else R.string.list_view))
            }
        }
        HorizontalPager(pager, Modifier.fillMaxWidth().weight(1f), verticalAlignment = Alignment.Top) { page ->
            val monday = term.monday.plusWeeks(page.toLong())
            val days = (0..6).map { monday.plusDays(it.toLong()) }
            val lessons = remember(monday, visible) { visible.filter { it.day in monday.toString()..days.last().toString() } }
            Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                if (showIgnored && table.ignored.isNotEmpty()) Subtle(stringResource(R.string.show_ignored))
                if (list) {
                    if (lessons.isEmpty()) Status(stringResource(R.string.no_course_week))
                    days.forEach { day ->
                        val items = lessons.filter { it.day == day.toString() }
                        if (items.isNotEmpty()) Text(day.label(), style = MaterialTheme.typography.titleMedium)
                        items.forEach { event ->
                            if (event.series in table.ignored) Subtle(stringResource(R.string.ignored))
                            EventRow(event) { selected = listOf(event) }
                        }
                    }
                } else WeekGrid(days, today, table, lessons) { selected = it }
                Spacer(Modifier.height(14.dp))
            }
        }
    }
    if (selected.isNotEmpty()) AlertDialog(
        onDismissRequest = { selected = emptyList() },
        title = { Text(selected.first().day) },
        text = {
            Column(Modifier.verticalScroll(rememberScrollState()), verticalArrangement = Arrangement.spacedBy(10.dp)) {
                selected.forEach { event ->
                    Text(event.name, style = MaterialTheme.typography.titleMedium)
                    Text(event.time + "  ·  " + stringResource(R.string.period_range, event.periods))
                    Subtle(listOf(event.detail, event.location).filter(String::isNotEmpty).joinToString(" · "))
                    FilledTonalButton(onClick = { model.toggleIgnored(event); selected = emptyList() }) {
                        Text(stringResource(if (event.series in table.ignored) R.string.restore_course else R.string.ignore_course))
                    }
                }
            }
        },
        confirmButton = { TextButton(onClick = { selected = emptyList() }) { Text(stringResource(R.string.close)) } }
    )
}

@Composable
private fun WeekGrid(days: List<LocalDate>, today: LocalDate, table: Schedule,
                     lessons: List<StudyEvent>, select: (List<StudyEvent>) -> Unit) {
    val colors = MaterialTheme.colorScheme
    val fills = listOf(colors.primaryContainer, colors.tertiaryContainer, colors.secondaryContainer)
    val labels = listOf(colors.onPrimaryContainer, colors.onTertiaryContainer, colors.onSecondaryContainer)
    val height = 68.dp
    val rows = maxOf(table.periods.maxOf { it.number }, lessons.maxOfOrNull { it.last } ?: 0).coerceAtMost(32)
    Row(horizontalArrangement = Arrangement.spacedBy(3.dp)) {
        Column(Modifier.width(36.dp), horizontalAlignment = Alignment.CenterHorizontally) {
            Spacer(Modifier.height(52.dp))
            (1..rows).forEach { id ->
                val period = table.periods.firstOrNull { it.number == id }
                Column(Modifier.height(height), horizontalAlignment = Alignment.CenterHorizontally,
                    verticalArrangement = Arrangement.Center) {
                    Text("$id", style = MaterialTheme.typography.labelMedium)
                    period?.let {
                        Text(it.start, fontSize = 10.sp, color = colors.onSurfaceVariant, maxLines = 1)
                        Text(it.end, fontSize = 10.sp, color = colors.onSurfaceVariant, maxLines = 1)
                    }
                }
            }
        }
        days.forEach { day ->
            val items = lessons.filter { it.day == day.toString() }
            Column(Modifier.weight(1f), horizontalAlignment = Alignment.CenterHorizontally) {
                Surface(Modifier.height(49.dp).fillMaxWidth(),
                    shape = MaterialTheme.shapes.medium, color = if (today == day) colors.primary else colors.surface) {
                    Column(verticalArrangement = Arrangement.Center, horizontalAlignment = Alignment.CenterHorizontally) {
                        Text(day.dayOfWeek.getDisplayName(TextStyle.NARROW, Locale.getDefault()), style = MaterialTheme.typography.labelSmall)
                        Text(day.dayOfMonth.toString(), fontWeight = FontWeight.Bold)
                    }
                }
                Spacer(Modifier.height(3.dp))
                Box(Modifier.fillMaxWidth().height(height * rows)) {
                    Column {
                        repeat(rows) {
                            Box(Modifier.fillMaxWidth().height(height).padding(bottom = 3.dp)
                                .background(colors.surfaceContainerLow, RoundedCornerShape(9.dp)))
                        }
                    }
                    var previous = 0
                    for (event in items.sortedBy { it.first }) {
                        if (event.first <= previous) continue
                        var last = event.last
                        val group = items.sortedBy { it.first }.filter { other ->
                            val intersects = other.first in event.first..last
                            if (intersects) last = maxOf(last, other.last)
                            intersects
                        }
                        previous = last
                        val index = Math.floorMod(event.name.hashCode(), fills.size)
                        val ignored = event.series in table.ignored
                        val description = listOf(event.name, event.time, event.location).joinToString(" ")
                        Surface(onClick = { select(group) },
                            modifier = Modifier.offset(y = height * (event.first - 1)).fillMaxWidth()
                                .height(height * (last - event.first + 1) - 3.dp).semantics { contentDescription = description },
                            shape = RoundedCornerShape(10.dp),
                            color = if (ignored) colors.surfaceContainerHighest else fills[index],
                            contentColor = if (ignored) colors.onSurfaceVariant else labels[index]) {
                            Column(Modifier.padding(horizontal = 3.dp, vertical = 5.dp)) {
                                if (group.size > 1) Text("+${group.size - 1}", style = MaterialTheme.typography.labelSmall)
                                Text(event.name, fontSize = 12.sp, lineHeight = 15.sp, fontWeight = FontWeight.SemiBold,
                                    maxLines = if (last == event.first) 2 else 5, overflow = TextOverflow.Ellipsis)
                                Text(event.location, fontSize = 11.sp, lineHeight = 14.sp,
                                    maxLines = 2, overflow = TextOverflow.Ellipsis)
                            }
                        }
                    }
                }
            }
        }
    }
}

@Composable
fun ExamsPage(model: CampusModel) {
    val now = LocalNow.current
    var chosen by remember { mutableStateOf<StudyEvent?>(null) }
    Page {
        if (!model.academic.signedIn) LoginPrompt(model)
        model.examError?.let { Status(it, model::refresh) }
        val exams = model.agenda?.exams
        if (exams != null) {
            if (exams.isEmpty()) Status(stringResource(R.string.no_exams))
            listOf(true, false).forEach { future ->
                val items = exams.filter { it.upcoming(now) == future }
                if (items.isNotEmpty()) SectionTitle(if (future) R.string.upcoming else R.string.finished)
                items.forEach { event -> EventRow(event) { chosen = event } }
            }
        }
    }
    chosen?.let { event ->
        AlertDialog(onDismissRequest = { chosen = null }, title = { Text(event.name) }, text = {
            Text(listOf(event.day, event.time, event.location, event.detail).filter(String::isNotBlank).joinToString("\n"))
        }, confirmButton = { TextButton(onClick = { chosen = null }) { Text(stringResource(R.string.close)) } })
    }
}
