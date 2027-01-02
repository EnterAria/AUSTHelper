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
import android.content.Context
import android.widget.Toast
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.ui.text.font.FontWeight
import com.journeyapps.barcodescanner.ScanContract
import com.journeyapps.barcodescanner.ScanOptions
import java.time.Instant
import java.time.format.DateTimeFormatter
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch

private fun Context.interval(start: Long, end: Long): String {
    val times = listOf(start, end).filter { it > 0 }.distinct().map { Instant.ofEpochMilli(it).atZone(campusZone) }
    return times.mapIndexed { index, date ->
        val sameDay = index == 1 && times.first().toLocalDate() == date.toLocalDate()
        date.format(DateTimeFormatter.ofPattern(if (sameDay) "HH:mm" else "yyyy.M.d HH:mm"))
    }.joinToString(" – ").ifBlank { getString(R.string.time_pending) }
}

@Composable
fun ActivitiesPage(model: CampusModel, record: () -> Unit, detail: (String) -> Unit) {
    val context = LocalContext.current
    var mine by rememberSaveable { mutableStateOf(false) }
    var search by rememberSaveable { mutableStateOf("") }
    var status by rememberSaveable { mutableStateOf("") }
    var sort by rememberSaveable { mutableIntStateOf(1) }
    val filter = ActivityFilter(mine, if (mine) "" else search, status, sort)
    val signedIn = model.activities.signedIn
    val revision = model.activityRevision
    var page by remember(filter, revision) { mutableIntStateOf(1) }
    var items by remember(filter, revision) { mutableStateOf<List<CampusActivity>>(emptyList()) }
    var more by remember(filter, revision) { mutableStateOf(false) }
    var error by remember(filter, revision) { mutableStateOf<String?>(null) }
    var loading by remember(filter, revision, page) { mutableStateOf(true) }
    var retry by remember { mutableIntStateOf(0) }

    LaunchedEffect(filter, revision, page, retry, signedIn) {
        if (mine && !signedIn) return@LaunchedEffect
        loading = true
        error = null
        try {
            if (page == 1 && search.isNotEmpty()) delay(400)
            val result = model.activityRequest(guest = !mine) { it.activities(filter, page) }
            items = (if (page == 1) result.items else items + result.items).distinctBy { it.id }
            more = result.more
        } catch (e: Exception) {
            error = context.describe(e)
        } finally {
            loading = false
        }
    }

    LazyColumn(Modifier.fillMaxSize(), contentPadding = PaddingValues(16.dp),
        verticalArrangement = Arrangement.spacedBy(12.dp)) {
        item {
            CampusGroup {
                if (signedIn) {
                    CampusRow(Screen.Record.icon, Screen.Record, stringResource(R.string.hours_record), onClick = record)
                } else {
                    CampusRow(Screen.Activities.icon, Screen.Activities, stringResource(R.string.login_activities)) {
                        model.loginService = Service.Activities
                    }
                }
            }
        }
        if (signedIn) item {
            SingleChoiceSegmentedButtonRow(Modifier.fillMaxWidth()) {
                listOf(R.string.square, R.string.my_activities).forEachIndexed { index, title ->
                    SegmentedButton(shape = SegmentedButtonDefaults.itemShape(index, 2),
                        selected = mine == (index == 1), onClick = {
                            mine = index == 1
                            status = ""
                        }) { Text(stringResource(title)) }
                }
            }
        }
        if (!signedIn) item { SectionTitle(R.string.square) }
        if (!mine) item { SearchField(R.string.search_activity, search) { search = it } }
        item {
            val statusLabels = mapOf(
                "" to if (mine) R.string.all else R.string.active, "5" to R.string.enrolling,
                "4" to R.string.wait_enroll, "6" to R.string.wait_begin, "7" to R.string.in_progress,
                "8,9,10,11,12" to R.string.ended
            )
            val sorts = listOf(R.string.popular, R.string.newest, R.string.starting, R.string.most_hours)
            FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalArrangement = Arrangement.Center) {
                Picker("", status, statusLabels.keys.toList(), { context.getString(statusLabels.getValue(it)) }) { status = it }
                if (!mine) Picker("", sort, listOf(1, 2, 3, 4), { context.getString(sorts[it - 1]) }) { sort = it }
                IconButton(onClick = { page = 1; retry++ }, enabled = !loading) {
                    Icon(Icons.Outlined.Refresh, stringResource(R.string.refresh))
                }
            }
        }
        if (mine && !signedIn) return@LazyColumn
        items(items, key = { it.id }) { activity ->
            Surface(onClick = { detail(activity.id) }, shape = MaterialTheme.shapes.large,
                color = MaterialTheme.colorScheme.surfaceContainerLow) {
                Column(Modifier.fillMaxWidth().padding(18.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Text(stringResource(activity.label), color = MaterialTheme.colorScheme.primary,
                            style = MaterialTheme.typography.labelLarge, modifier = Modifier.weight(1f))
                        Text(stringResource(R.string.hours_value, activity.hours.compact()), style = MaterialTheme.typography.labelLarge)
                    }
                    Text(activity.name, style = MaterialTheme.typography.titleMedium, fontWeight = FontWeight.SemiBold)
                    Subtle(context.interval(activity.start, activity.end))
                    Subtle(listOf(activity.category, activity.address).filter { it.isNotBlank() }.joinToString(" · "))
                }
            }
        }
        item {
            when {
                loading -> LinearProgressIndicator(Modifier.fillMaxWidth())
                error != null -> Status(error.orEmpty()) { retry++ }
                items.isEmpty() -> Status(stringResource(R.string.no_results))
                more -> OutlinedButton(onClick = { page++ }, modifier = Modifier.fillMaxWidth()) {
                    Text(stringResource(R.string.more))
                }
            }
        }
    }
}

enum class ScanStyle { Filled, Text, Icon }

@Composable
fun ScanButton(model: CampusModel, expected: String?, style: ScanStyle = ScanStyle.Filled) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    var scanned by remember { mutableStateOf<AttendanceCode?>(null) }
    var busy by remember { mutableStateOf(false) }
    val scanner = rememberLauncherForActivityResult(ScanContract()) { result ->
        val raw = result.contents ?: return@rememberLauncherForActivityResult
        val code = AttendanceCode.parse(raw)
        if (code == null || (expected != null && code.activity != expected)) {
            Toast.makeText(context, R.string.wrong_code, Toast.LENGTH_LONG).show()
        } else scanned = code
    }
    val scan = {
        if (!model.activities.signedIn) {
            model.loginService = Service.Activities
        } else {
            scanner.launch(ScanOptions().setDesiredBarcodeFormats(ScanOptions.QR_CODE)
                .setOrientationLocked(false).setBeepEnabled(false).setPrompt(context.getString(R.string.scan)))
        }
    }
    val label: @Composable RowScope.() -> Unit = {
        Icon(Icons.Outlined.QrCodeScanner, null, Modifier.size(if (style == ScanStyle.Text) 18.dp else 24.dp))
        Spacer(Modifier.width(6.dp))
        Text(stringResource(R.string.scan))
    }
    when (style) {
        ScanStyle.Icon -> IconButton(onClick = scan, enabled = !busy) {
            Icon(Icons.Outlined.QrCodeScanner, stringResource(R.string.scan))
        }
        ScanStyle.Text -> TextButton(onClick = scan, enabled = !busy, content = label)
        ScanStyle.Filled -> Button(onClick = scan, enabled = !busy, content = label)
    }
    scanned?.let { code ->
        AlertDialog(onDismissRequest = { scanned = null }, title = { Text(stringResource(R.string.scan)) },
            text = { Text(stringResource(R.string.submit_attendance, code.activity)) },
            confirmButton = {
                TextButton(onClick = {
                    scanned = null
                    busy = true
                    scope.launch {
                        try {
                            model.activityRequest { it.attend(code) }
                            Toast.makeText(context, R.string.attended, Toast.LENGTH_LONG).show()
                            model.activityRevision++
                        } catch (e: Exception) {
                            model.error = context.describe(e)
                        } finally {
                            busy = false
                        }
                    }
                }) { Text(stringResource(R.string.confirm)) }
            }, dismissButton = { TextButton(onClick = { scanned = null }) { Text(stringResource(R.string.cancel)) } })
    }
}

@Composable
fun ActivityDetailPage(model: CampusModel, id: String) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    var cancel by remember { mutableStateOf<Boolean?>(null) }
    var reason by remember { mutableStateOf("") }
    var busy by remember { mutableStateOf(false) }
    Page {
        Load(model, id to model.activityRevision, Service.Activities, guest = true, fetch = {
            model.activityRequest(guest = true) { it.detail(id) }
        }) { activity ->
            Text(activity.name, style = MaterialTheme.typography.headlineSmall, fontWeight = FontWeight.Bold)
            Text(stringResource(activity.label) + "   ·   " + stringResource(R.string.hours_value, activity.hours.compact()),
                color = MaterialTheme.colorScheme.primary)
            Subtle(listOf(activity.category, activity.organizer, activity.address, activity.contact)
                .filter { it.isNotEmpty() }.joinToString("\n"))
            SectionTitle(R.string.activity_time)
            Text(context.interval(activity.start, activity.end))
            SectionTitle(R.string.enroll_time)
            Text(context.interval(activity.enrollStart, activity.enrollEnd))
            val limit = if (activity.limit > 0) " / ${activity.limit}" else ""
            Subtle(stringResource(R.string.enrolled) + "   ${activity.count}$limit")
            if (!model.activities.signedIn) LoginPrompt(model, Service.Activities)
            else {
                if (activity.canEnroll(LocalNow.current)) Button(onClick = { cancel = false }, enabled = !busy) {
                    Text(stringResource(R.string.enroll))
                }
                if (activity.canCancel) OutlinedButton(onClick = { cancel = true }, enabled = !busy) {
                    Text(stringResource(R.string.cancel_enroll))
                }
                if (activity.canScan) ScanButton(model, id)
            }
            if (activity.introduction.isNotBlank()) Text(activity.introduction)
            cancel?.let { cancelling ->
                AlertDialog(onDismissRequest = { cancel = null }, title = { Text(activity.name) },
                    text = {
                        if (cancelling) OutlinedTextField(reason, { reason = it }, label = { Text(stringResource(R.string.reason)) })
                        else Text(stringResource(R.string.confirm_enroll))
                    },
                    confirmButton = {
                        TextButton(onClick = {
                            cancel = null
                            if (!cancelling && !activity.canEnroll(System.currentTimeMillis())) return@TextButton
                            busy = true
                            scope.launch {
                                try {
                                    model.activityRequest { it.enroll(activity.id, reason.takeIf { cancelling }) }
                                    model.activityRevision++
                                    Toast.makeText(context, if (cancelling) R.string.cancelled else R.string.enrolled,
                                        Toast.LENGTH_LONG).show()
                                } catch (e: Exception) {
                                    model.error = context.describe(e)
                                } finally {
                                    busy = false
                                }
                            }
                        }) { Text(stringResource(if (cancelling) R.string.cancel_enroll else R.string.enroll)) }
                    },
                    dismissButton = { TextButton(onClick = { cancel = null }) { Text(stringResource(R.string.back)) } })
            }
        }
    }
}

@Composable
fun RecordPage(model: CampusModel) {
    Page {
        Load(model, model.activityRevision, Service.Activities, fetch = { model.activityRequest { it.record() } }) { record ->
            val user = record.user
            Text(user.text("name"), style = MaterialTheme.typography.headlineSmall)
            Subtle(listOf("collegeName", "majorName", "className").map { user.text(it) }
                .filter(String::isNotEmpty).joinToString(" · "))
            Summary(listOf(R.string.hours to user.number("hours").compact(), R.string.score to user.number("score").compact(),
                R.string.credits to user.number("credit").compact()))
            SectionTitle(R.string.categories)
            record.tags.forEach { tag ->
                Text(tag.text("name") + "   " + tag.text("showUserValue"))
                val goal = tag.number("minHours")
                if (goal > 0) LinearProgressIndicator(progress = { (tag.number("userValue") / goal).toFloat().coerceIn(0f, 1f) },
                    modifier = Modifier.fillMaxWidth())
                Subtle(stringResource(R.string.hours_value, "${tag.number("userValue").compact()} / ${goal.compact()}"))
            }
            SectionTitle(R.string.record)
            record.marks.forEach { mark ->
                Text(mark.text("classifyName") + "  " + mark.text("name"), style = MaterialTheme.typography.titleMedium)
                Text(stringResource(if (mark.flag("isQualified") == true) R.string.passed else R.string.incomplete))
                Subtle(stringResource(R.string.hours) + "  ${mark.number("rtHours").compact()} / ${mark.number("minHours").compact()}" +
                    "    " + stringResource(R.string.score) + "  ${mark.number("rtScore").compact()} / ${mark.number("minScore").compact()}")
                HorizontalDivider()
            }
        }
    }
}
