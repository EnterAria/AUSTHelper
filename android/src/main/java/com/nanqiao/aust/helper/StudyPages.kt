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
import androidx.compose.foundation.clickable
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.annotation.StringRes
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.ui.text.font.FontWeight
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneOffset

@Composable
internal fun StudySearchPage(@StringRes hint: Int, signedIn: Boolean, content: @Composable (String) -> Unit) {
    var query by rememberSaveable { mutableStateOf("") }
    val scroll = rememberScrollState()
    LaunchedEffect(query) { scroll.scrollTo(0) }
    Column(Modifier.fillMaxSize().imePadding().padding(horizontal = 18.dp)) {
        if (signedIn) {
            Spacer(Modifier.height(10.dp))
            SearchField(hint, query) { query = it }
        }
        Column(Modifier.weight(1f).fillMaxWidth().verticalScroll(scroll).padding(vertical = 10.dp),
            verticalArrangement = Arrangement.spacedBy(14.dp)) {
            content(query)
        }
    }
}

@Composable
fun GradesPage(model: CampusModel) {
    StudySearchPage(R.string.search_subject, model.academic.signedIn) { query ->
        Load(model, Unit, fetch = { model.academicRequest { it.grades() } }) { transcript ->
            var selected by rememberSaveable { mutableStateOf<String?>(null) }
            val terms = transcript.grades.map { it.term }.distinct()
            val context = LocalContext.current
            Picker("", selected, listOf(null) + terms, { term ->
                term?.ifBlank { context.getString(R.string.unknown_term) } ?: context.getString(R.string.all_terms)
            }) { selected = it }
            val grades = remember(transcript, query, selected) {
                transcript.grades.filter { (selected == null || it.term == selected) && it.name.contains(query.trim(), true) }
            }
            val values = remember(grades) { Transcript.summary(grades) }
            Summary(listOf(
                R.string.credits to values[0].compact(),
                R.string.weighted_gpa to (values[1].takeIf { it.isFinite() }?.compact() ?: "—"),
                R.string.official_gpa to transcript.officialGpa.ifBlank { "—" }
            ))
            if (grades.isEmpty()) Status(stringResource(R.string.no_results))
            grades.groupBy { it.term }.forEach { (term, items) ->
                Text(term.ifBlank { stringResource(R.string.unknown_term) }, style = MaterialTheme.typography.titleMedium)
                Surface(shape = MaterialTheme.shapes.medium, color = MaterialTheme.colorScheme.surfaceContainerLow) {
                    Column {
                        items.forEachIndexed { index, grade ->
                            if (index != 0) HorizontalDivider(Modifier.padding(horizontal = 16.dp))
                            Row(Modifier.padding(16.dp), verticalAlignment = Alignment.CenterVertically,
                                horizontalArrangement = Arrangement.spacedBy(14.dp)) {
                                Column(Modifier.weight(1f)) {
                                    Text(grade.name, fontWeight = FontWeight.Medium)
                                    Subtle(stringResource(R.string.grade_line, grade.credits.compact(), grade.gpa?.compact() ?: "—"))
                                }
                                Text(grade.score.ifBlank { "—" }, style = MaterialTheme.typography.titleLarge,
                                    color = if (grade.passed == false) MaterialTheme.colorScheme.error else MaterialTheme.colorScheme.primary)
                            }
                        }
                    }
                }
            }
        }
    }
}

@Composable
fun Summary(values: List<Pair<Int, String>>) {
    Surface(shape = MaterialTheme.shapes.large, color = MaterialTheme.colorScheme.primaryContainer) {
        Row(Modifier.fillMaxWidth().padding(18.dp), horizontalArrangement = Arrangement.spacedBy(10.dp)) {
            values.forEach { (label, value) ->
                Column(Modifier.weight(1f)) {
                    Text(value, style = MaterialTheme.typography.headlineSmall, fontWeight = FontWeight.SemiBold)
                    Text(stringResource(label), style = MaterialTheme.typography.labelMedium)
                }
            }
        }
    }
}

@Composable
fun PlanPage(model: CampusModel, progress: Boolean) {
    Page {
        Load(model, Unit, fetch = {
            model.academicRequest { api -> api.plan(api.grades()) }
        }) { modules ->
            if (modules.isEmpty()) Status(stringResource(R.string.no_results))
            if (progress) {
                Summary(listOf(
                    R.string.earned to modules.sumOf { it.earned }.compact(),
                    R.string.required to modules.sumOf { it.required }.compact(),
                    R.string.completed to "${modules.sumOf { it.completed }}/${modules.sumOf { it.count }}"
                ))
            }
            modules.forEach { Module(it, progress) }
        }
    }
}

@Composable
private fun Module(module: PlanModule, progress: Boolean) {
    var expanded by rememberSaveable { mutableStateOf(false) }
    Surface(shape = MaterialTheme.shapes.medium, color = MaterialTheme.colorScheme.surfaceContainerLow) {
        Column(Modifier.fillMaxWidth().padding(14.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
            Row(Modifier.fillMaxWidth().clickable { expanded = !expanded }.heightIn(min = 48.dp),
                verticalAlignment = Alignment.CenterVertically) {
                Column(Modifier.weight(1f)) {
                    Text(module.name.ifBlank { stringResource(R.string.module) }, style = MaterialTheme.typography.titleMedium)
                    Subtle(stringResource(R.string.plan_summary, module.earned.compact(), module.required.compact(),
                        module.completed, module.count))
                }
                Icon(if (expanded) Icons.Outlined.ExpandLess else Icons.Outlined.ExpandMore, stringResource(R.string.details))
            }
            if (progress && module.required > 0) LinearProgressIndicator(
                progress = { (module.earned / module.required).toFloat().coerceIn(0f, 1f) }, modifier = Modifier.fillMaxWidth()
            )
            if (expanded) {
                Subtle(module.note)
                module.courses.forEach { course ->
                    HorizontalDivider()
                    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                        Icon(if (course.grade?.passed == true) Icons.Outlined.CheckCircle else Icons.Outlined.RadioButtonUnchecked,
                            stringResource(if (course.grade?.passed == true) R.string.passed else R.string.incomplete),
                            tint = MaterialTheme.colorScheme.primary)
                        Column(Modifier.weight(1f)) {
                            Text(course.name)
                            Subtle(listOf(course.code, course.note).filter(String::isNotEmpty).joinToString(" · "))
                        }
                        Column(horizontalAlignment = Alignment.End) {
                            Text(stringResource(R.string.credits_value, course.credits.compact()))
                            Subtle(course.grade?.score.orEmpty())
                        }
                    }
                }
                module.children.forEach { Module(it, progress) }
            }
        }
    }
}

@Composable
fun ProfilePage(model: CampusModel) {
    Page {
        Load(model, Unit, fetch = { model.academicRequest { it.profile() } }) { groups ->
            if (groups.isEmpty()) Status(stringResource(R.string.no_results))
            groups.forEach { (title, rows) ->
                Text(title, style = MaterialTheme.typography.titleMedium)
                rows.forEach { (label, value) ->
                    Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                        Subtle(label, Modifier.weight(1f))
                        Text(value, Modifier.weight(1.8f))
                    }
                }
                HorizontalDivider()
            }
        }
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun RoomsPage(model: CampusModel) {
    StudySearchPage(R.string.search_room, model.academic.signedIn) { query ->
        Load(model, Unit, fetch = { model.academicRequest { it.filters() } }) { filters ->
            val context = LocalContext.current
            var buildingId by rememberSaveable { mutableStateOf(filters.buildings.first().id) }
            val building = filters.buildings.firstOrNull { it.id == buildingId } ?: filters.buildings.first()
            var date by rememberSaveable { mutableStateOf(LocalDate.now(campusZone).toString()) }
            var pickDate by remember { mutableStateOf(false) }
            var start by rememberSaveable { mutableIntStateOf(1) }
            var end by rememberSaveable { mutableIntStateOf(2.coerceAtMost(filters.limit)) }
            Picker("", building, filters.buildings, { it.title }) { buildingId = it.id }
            OutlinedButton(onClick = { pickDate = true }) {
                Icon(Icons.Outlined.CalendarMonth, null)
                Spacer(Modifier.width(8.dp))
                Text(date)
            }
            if (pickDate) {
                val dateState = rememberDatePickerState(
                    initialSelectedDateMillis = LocalDate.parse(date).atStartOfDay(ZoneOffset.UTC).toInstant().toEpochMilli()
                )
                DatePickerDialog(onDismissRequest = { pickDate = false },
                    confirmButton = {
                        TextButton(onClick = {
                            dateState.selectedDateMillis?.let {
                                date = Instant.ofEpochMilli(it).atZone(ZoneOffset.UTC).toLocalDate().toString()
                            }
                            pickDate = false
                        }) { Text(stringResource(R.string.confirm)) }
                    },
                    dismissButton = { TextButton(onClick = { pickDate = false }) { Text(stringResource(R.string.cancel)) } }) {
                    DatePicker(dateState)
                }
            }
            FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                Picker(stringResource(R.string.from), start, (1..filters.limit).toList(),
                    { context.getString(R.string.period_range, it.toString()) }) {
                    start = it
                    end = maxOf(end, it)
                }
                Picker(stringResource(R.string.until), end, (start..filters.limit).toList(),
                    { context.getString(R.string.period_range, it.toString()) }) { end = it }
            }
            val startTime = filters.periods.firstOrNull { it.number == start }?.start
            val endTime = filters.periods.firstOrNull { it.number == end }?.end
            if (startTime != null && endTime != null) Subtle("$startTime – $endTime")
            Load(model, building.id to date, fetch = {
                model.academicRequest { it.rooms(date, building.id, filters.limit) }
            }) { rooms ->
                val matches = rooms.mapNotNull { room ->
                    room.available(start, end, query.trim())?.let { room to it }
                }
                if (matches.isEmpty()) Status(stringResource(R.string.no_rooms))
                matches.forEach { (room, through) ->
                    Surface(shape = MaterialTheme.shapes.medium, color = MaterialTheme.colorScheme.surfaceContainerLow) {
                        Row(Modifier.fillMaxWidth().padding(16.dp), verticalAlignment = Alignment.CenterVertically) {
                            Column(Modifier.weight(1f)) {
                                Text(room.name, style = MaterialTheme.typography.titleMedium)
                                val floor = room.floor.takeIf { it.isNotEmpty() }?.let { stringResource(R.string.floor, it) }
                                val seats = room.capacity.takeIf { it.isNotEmpty() }?.let { stringResource(R.string.seats, it) }
                                Subtle(listOfNotNull(floor, seats, room.type.ifEmpty { null }).joinToString(" · "))
                            }
                            Column(horizontalAlignment = Alignment.End) {
                                Text(stringResource(R.string.through, through), color = MaterialTheme.colorScheme.primary)
                                Subtle(filters.periods.firstOrNull { it.number == through }?.end.orEmpty())
                            }
                        }
                    }
                }
            }
        }
    }
}
