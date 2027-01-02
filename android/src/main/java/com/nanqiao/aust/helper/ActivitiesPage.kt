package com.nanqiao.aust.helper

import androidx.compose.foundation.layout.*
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.layout.Layout
import androidx.compose.ui.unit.Constraints
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.widget.Toast
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import org.json.JSONObject
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.rememberLazyListState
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
    if (!model.activities.signedIn) {
        AccountGate(model, Service.Activities)
        return
    }
    ActivityList(model.activityRevision, record, detail) { filter, page ->
        model.activityRequest { it.activities(filter, page) }
    }
}

@Composable
internal fun ActivityList(
    revision: Int,
    record: () -> Unit,
    detail: (String) -> Unit,
    loadPage: suspend (ActivityFilter, Int) -> ActivityPage
) {
    val context = LocalContext.current
    var selection by rememberSaveable { mutableStateOf(ActivityScope.Square) }
    val mine = selection == ActivityScope.Mine
    val homework = selection == ActivityScope.Homework
    var search by rememberSaveable { mutableStateOf("") }
    var status by rememberSaveable { mutableStateOf("") }
    var sort by rememberSaveable { mutableIntStateOf(1) }
    val filter = ActivityFilter(selection, if (selection == ActivityScope.Square) search else "", status, sort)
    val listState = rememberLazyListState()
    var page by remember(filter, revision) { mutableIntStateOf(1) }
    var items by remember(filter, revision) { mutableStateOf<List<CampusActivity>>(emptyList()) }
    var more by remember(filter, revision) { mutableStateOf(false) }
    var error by remember(filter, revision) { mutableStateOf<String?>(null) }
    var loading by remember(filter, revision, page) { mutableStateOf(true) }
    var retry by remember { mutableIntStateOf(0) }

    LaunchedEffect(filter, revision, page, retry) {
        loading = true
        error = null
        try {
            if (page == 1 && filter.query.isNotEmpty()) delay(400)
            val result = loadPage(filter, page)
            items = (if (page == 1) result.items else items + result.items).distinctBy { it.id }
            more = result.more
        } catch (e: Exception) {
            error = context.describe(e)
        } finally {
            loading = false
        }
    }

    Column(Modifier.fillMaxSize().imePadding()) {
        if (selection == ActivityScope.Square) {
            Box(Modifier.padding(start = 16.dp, end = 16.dp, top = 10.dp)) {
                SearchField(R.string.search_activity, search) {
                    search = it
                    listState.requestScrollToItem(0)
                }
            }
        }
        LazyColumn(Modifier.weight(1f).fillMaxWidth(), state = listState, contentPadding = PaddingValues(16.dp),
            verticalArrangement = Arrangement.spacedBy(12.dp)) {
            item {
                CampusGroup {
                    CampusRow(Screen.Record.icon, Screen.Record, stringResource(R.string.hours_record), onClick = record)
                }
            }
            item {
                SingleChoiceSegmentedButtonRow(Modifier.fillMaxWidth()) {
                    listOf(R.string.square, R.string.my_activities, R.string.pending_work).forEachIndexed { index, title ->
                        SegmentedButton(shape = SegmentedButtonDefaults.itemShape(index, 3),
                            selected = selection.ordinal == index, onClick = {
                                selection = ActivityScope.entries[index]
                                status = ""
                            }) { Text(stringResource(title)) }
                    }
                }
            }
            item {
                val statusLabels = mapOf(
                    "" to if (mine) R.string.all else R.string.active, "5" to R.string.enrolling,
                    "4" to R.string.wait_enroll, "6" to R.string.wait_begin, "7" to R.string.in_progress,
                    "8,9,10,11,12" to R.string.ended
                )
                val sorts = listOf(R.string.popular, R.string.newest, R.string.starting, R.string.most_hours)
                FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalArrangement = Arrangement.Center) {
                    if (!homework) Picker("", status, statusLabels.keys.toList(), { context.getString(statusLabels.getValue(it)) }) { status = it }
                    if (selection == ActivityScope.Square) Picker("", sort, listOf(1, 2, 3, 4), { context.getString(sorts[it - 1]) }) { sort = it }
                    IconButton(onClick = { page = 1; retry++ }, enabled = !loading) {
                        Icon(Icons.Outlined.Refresh, stringResource(R.string.refresh))
                    }
                }
            }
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
                        if (activity.submitted) Subtle(stringResource(R.string.work_posted))
                        Subtle(context.interval(activity.start, activity.end))
                        Subtle(listOf(activity.category, activity.address).filter { it.isNotBlank() }.joinToString(" · "))
                    }
                }
            }
            item {
                when {
                    loading -> LinearProgressIndicator(Modifier.fillMaxWidth())
                    error != null -> Status(error.orEmpty()) { retry++ }
                    items.isEmpty() -> Status(stringResource(if (homework) R.string.no_work else R.string.no_results))
                    more -> OutlinedButton(onClick = { page++ }, modifier = Modifier.fillMaxWidth()) {
                        Text(stringResource(R.string.more))
                    }
                }
            }
        }
    }
}

@Composable
private fun FloatingActions(actions: @Composable () -> Unit) {
    Layout(content = actions, modifier = Modifier.fillMaxWidth().padding(horizontal = 16.dp)) { buttons, constraints ->
        val width = constraints.maxWidth
        val gap = 12.dp.roundToPx()
        val available = minOf(width, 420.dp.roundToPx())
        val half = ((available - gap) / 2).coerceAtLeast(0)
        // Measure the entire Material button, including icons, text and content padding.
        val widest = buttons.maxOfOrNull { it.maxIntrinsicWidth(Constraints.Infinity) } ?: 0
        val stacked = buttons.size > 1 && widest > half
        val buttonWidth = when {
            stacked -> available
            buttons.size == 1 -> maxOf(half, widest).coerceAtMost(available)
            else -> half
        }
        val buttonHeight = maxOf(48.dp.roundToPx(), buttons.maxOfOrNull { it.minIntrinsicHeight(buttonWidth) } ?: 0)
        val children = buttons.map { it.measure(Constraints.fixed(buttonWidth, buttonHeight)) }
        val rows = if (stacked) children.size else 1
        val columns = if (stacked) 1 else children.size
        val lineGap = 8.dp.roundToPx()
        val start = (width - columns * buttonWidth - (columns - 1) * gap) / 2
        layout(width, rows * buttonHeight + (rows - 1) * lineGap) {
            children.forEachIndexed { index, button ->
                val x = if (stacked) start else start + index * (buttonWidth + gap)
                val y = if (stacked) index * (buttonHeight + lineGap) else 0
                button.placeRelative(x, y)
            }
        }
    }
    Spacer(Modifier.height(12.dp))
}

@Composable
private fun PrimaryAction(onClick: () -> Unit, enabled: Boolean, content: @Composable RowScope.() -> Unit) {
    Button(onClick = onClick, enabled = enabled, modifier = Modifier.heightIn(min = 48.dp),
        elevation = ButtonDefaults.buttonElevation(defaultElevation = 4.dp), content = content)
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
        ScanStyle.Filled -> PrimaryAction(onClick = scan, enabled = !busy, content = label)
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
    Load(model, id to model.activityRevision, Service.Activities, guest = true, fetch = {
        model.activityRequest(guest = true) { it.detail(id) }
    }) { activity ->
        ActivityDetailContent(model, activity)
    }
}

@Composable
internal fun ActivityDetailContent(model: CampusModel, activity: CampusActivity) {
    val id = activity.id
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    var cancel by remember { mutableStateOf<Boolean?>(null) }
    var reason by remember { mutableStateOf("") }
    var busy by remember { mutableStateOf(false) }
    var workDialog by rememberSaveable { mutableStateOf(false) }
    Column(Modifier.fillMaxSize()) {
        val now = LocalNow.current
        Box(Modifier.weight(1f)) {
            Page {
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
                Subtle(activity.rejection)
                if (!model.activities.signedIn) {
                    LoginPrompt(model, Service.Activities)
                } else {
                    if (activity.materialsRequired && activity.application == 0 && activity.status == 5) {
                        TextButton(onClick = { context.openFile("https://win.9xueqi.com/#/ActivityShow/${activity.id}") }) {
                            Text(stringResource(R.string.enroll_material))
                        }
                    }
                    ActivityTools(model, activity) { workDialog = true }
                }
                if (activity.files.isNotEmpty()) {
                    SectionTitle(R.string.activity_files)
                    activity.files.forEach { FileRow(it) }
                }
                if (activity.introduction.isNotBlank()) Text(activity.introduction)
            }
        }
        if (workDialog && model.activities.signedIn && (activity.canSubmit || activity.canViewWork)) {
            WorkDialog(model, activity) { workDialog = false }
        }
        if (model.activities.signedIn && (activity.canEnroll(now) || activity.canCancel(now) || activity.canScan)) {
            FloatingActions {
                if (activity.canEnroll(now)) PrimaryAction(onClick = { cancel = false }, enabled = !busy) {
                    Text(stringResource(R.string.enroll))
                }
                if (activity.canCancel(now)) ElevatedButton(onClick = {
                    reason = ""
                    cancel = true
                }, enabled = !busy, modifier = Modifier.heightIn(min = 48.dp),
                    colors = ButtonDefaults.elevatedButtonColors(contentColor = MaterialTheme.colorScheme.error),
                    elevation = ButtonDefaults.elevatedButtonElevation(defaultElevation = 4.dp)) {
                    Text(stringResource(R.string.cancel_enroll))
                }
                if (activity.canScan) ScanButton(model, id)
            }
        }
        cancel?.let { cancelling ->
            AlertDialog(onDismissRequest = { cancel = null }, title = { Text(activity.name) },
                text = {
                    if (cancelling && activity.enrolled) {
                        OutlinedTextField(reason, { reason = it }, label = { Text(stringResource(R.string.reason)) })
                    } else Text(stringResource(if (cancelling) R.string.cancel_enroll else R.string.confirm_enroll))
                },
                confirmButton = {
                    TextButton(enabled = !busy && (!cancelling || !activity.enrolled || reason.isNotBlank()), onClick = {
                        cancel = null
                        val time = System.currentTimeMillis()
                        if (busy || !(if (cancelling) activity.canCancel(time) else activity.canEnroll(time))) return@TextButton
                        busy = true
                        scope.launch {
                            try {
                                model.activityRequest { it.enroll(activity.id, reason.takeIf { cancelling }) }
                                model.activityRevision++
                                val message = when {
                                    !cancelling -> R.string.enroll_sent
                                    activity.enrolled -> R.string.cancel_sent
                                    else -> R.string.cancelled
                                }
                                Toast.makeText(context, message, Toast.LENGTH_LONG).show()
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

private fun Context.openFile(raw: String) {
    try {
        val uri = Uri.parse(raw)
        require(uri.scheme == "https" && !uri.host.isNullOrEmpty() && uri.userInfo == null)
        startActivity(Intent(Intent.ACTION_VIEW, uri).addCategory(Intent.CATEGORY_BROWSABLE))
    } catch (_: Exception) {
        Toast.makeText(this, R.string.work_open_error, Toast.LENGTH_SHORT).show()
    }
}

@Composable
private fun FileRow(file: JSONObject, remove: (() -> Unit)? = null) {
    val context = LocalContext.current
    Row(verticalAlignment = Alignment.CenterVertically) {
        TextButton(onClick = { context.openFile(file.text("url")) }, modifier = Modifier.weight(1f)) {
            Icon(Icons.Outlined.AttachFile, null, Modifier.size(18.dp))
            Text(file.text("name").ifEmpty { stringResource(R.string.work_attachment) })
        }
        if (remove != null) RemoveFile(remove)
    }
}

@Composable
private fun RemoveFile(remove: () -> Unit) {
    IconButton(onClick = remove) { Icon(Icons.Outlined.Close, stringResource(R.string.work_remove)) }
}

@Composable
private fun ActivityTools(model: CampusModel, activity: CampusActivity, openWork: () -> Unit) {
    val context = LocalContext.current
    var showNotices by rememberSaveable { mutableStateOf(false) }
    var showAttendance by rememberSaveable { mutableStateOf(false) }
    val work = when {
        activity.submitted -> R.string.work_posted
        activity.workRequirement == 1 -> R.string.work_required
        activity.workRequirement == 0 -> R.string.work_optional
        else -> R.string.work_none
    }
    CampusGroup {
        Column(Modifier.fillMaxWidth().padding(16.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
            Text(stringResource(R.string.work) + " · " + stringResource(work),
                style = MaterialTheme.typography.titleMedium)
            if (activity.canViewWork || activity.canSubmit) {
                FilledTonalButton(onClick = openWork, modifier = Modifier.fillMaxWidth()) {
                    Text(stringResource(if (activity.submitted) R.string.work_view else R.string.work_submit))
                }
            }
            val requirement = when (activity.attendance) {
                1 -> R.string.attend_both
                2 -> R.string.attend_in
                3 -> R.string.attend_out
                4 -> R.string.attend_none
                else -> null
            }
            if (requirement != null) Subtle(stringResource(R.string.attendance_kind) + " · " + stringResource(requirement))
            if (activity.enrolled && activity.attendance != 4) {
                TextButton(onClick = { showAttendance = !showAttendance }) {
                    Text(stringResource(R.string.attendance_log))
                    Icon(if (showAttendance) Icons.Outlined.ExpandLess else Icons.Outlined.ExpandMore, null)
                }
                if (showAttendance) {
                    Load(model, activity.id, Service.Activities, fetch = { model.activityRequest { it.attendance(activity.id) } }) { rows ->
                        if (rows.isEmpty()) Subtle(stringResource(R.string.no_attendance))
                        rows.forEach { row ->
                            val type = if (row.optInt("type") == 1) R.string.attend_in else R.string.attend_out
                            val extra = if (row.optInt("isSupplement") == 1) " · " + stringResource(R.string.attend_extra) else ""
                            Text(stringResource(type) + extra + "  " + context.interval(row.optLong("signTime"), 0))
                        }
                    }
                }
            }
            TextButton(onClick = { showNotices = !showNotices }) {
                Text(stringResource(R.string.activity_notices))
                Icon(if (showNotices) Icons.Outlined.ExpandLess else Icons.Outlined.ExpandMore, null)
            }
            if (showNotices) {
                var pages by remember { mutableIntStateOf(1) }
                for (page in 1..pages) {
                    Load(model, activity.id to page, Service.Activities, fetch = {
                        model.activityRequest { it.notices(activity.id, page) }
                    }) { notices ->
                        val rows = notices.rows("list")
                        if (page == 1 && rows.isEmpty()) Subtle(stringResource(R.string.no_notices))
                        rows.forEach { row ->
                            if (row.optLong("ctime") > 0) Subtle(context.interval(row.optLong("ctime"), 0))
                            Text(row.text("content"))
                        }
                        if (rows.isNotEmpty() && page == pages && page * 20 < notices.optInt("total")) {
                            TextButton(onClick = { pages++ }) { Text(stringResource(R.string.more)) }
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun WorkDialog(model: CampusModel, activity: CampusActivity, dismiss: () -> Unit) {
    var busy by remember { mutableStateOf(false) }
    Dialog(onDismissRequest = { if (!busy) dismiss() },
        properties = DialogProperties(usePlatformDefaultWidth = false, dismissOnClickOutside = false)) {
        Surface(Modifier.widthIn(max = 600.dp).fillMaxWidth(0.96f).fillMaxHeight(0.94f).imePadding(),
            shape = MaterialTheme.shapes.extraLarge) {
            Column(Modifier.fillMaxSize()) {
                Row(Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 8.dp),
                    verticalAlignment = Alignment.CenterVertically) {
                    Text(stringResource(R.string.work), style = MaterialTheme.typography.titleLarge,
                        modifier = Modifier.weight(1f))
                    IconButton(onClick = dismiss, enabled = !busy) {
                        Icon(Icons.Outlined.Close, stringResource(R.string.back))
                    }
                }
                Load(model, activity.id, Service.Activities, fetch = {
                    if (activity.submitted) model.activityRequest { it.work(activity.id) } else ActivityWork()
                }) { initial ->
                    WorkForm(model, activity, initial, busy, { busy = it }, dismiss)
                }
            }
        }
    }
}

@Composable
private fun WorkForm(model: CampusModel, activity: CampusActivity, initial: ActivityWork,
                     busy: Boolean, setBusy: (Boolean) -> Unit, dismiss: () -> Unit) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    var editing by remember { mutableStateOf(!activity.submitted) }
    var work by remember { mutableStateOf(initial) }
    var uploads by remember { mutableStateOf<List<WorkUpload>>(emptyList()) }
    var confirm by remember { mutableStateOf(false) }
    var error by remember { mutableStateOf<String?>(null) }
    val picker = rememberLauncherForActivityResult(ActivityResultContracts.OpenMultipleDocuments()) { uris ->
        if (uris.isEmpty() || busy) return@rememberLauncherForActivityResult
        setBusy(true)
        scope.launch {
            try {
                require(work.files.size + uploads.size + uris.size <= 9)
                val files = withContext(Dispatchers.IO) { uris.map { WorkUpload.read(context.contentResolver, it) } }
                uploads += files
                error = null
            } catch (_: Exception) {
                error = context.getString(R.string.work_file_error)
            } finally { setBusy(false) }
        }
    }

    Column(Modifier.fillMaxSize()) {
        Box(Modifier.weight(1f)) {
            Page {
                Text(activity.name, style = MaterialTheme.typography.titleMedium)
                if (editing) {
                    OutlinedTextField(work.text, { work = work.copy(text = it) }, enabled = !busy, modifier = Modifier.fillMaxWidth(),
                        label = { Text(stringResource(R.string.work_body)) }, minLines = 5, maxLines = 12,
                        isError = work.text.length > 300, supportingText = { Text("${work.text.length} / 300") })
                    Subtle(stringResource(R.string.work_limit))
                } else {
                    Text(work.text)
                }
                work.files.forEachIndexed { index, file ->
                    if (editing && !busy) FileRow(file) {
                        work = work.copy(files = work.files.filterIndexed { i, _ -> i != index })
                    } else FileRow(file)
                }
                uploads.forEachIndexed { index, file ->
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Text(file.name, Modifier.weight(1f))
                        if (!busy) RemoveFile { uploads = uploads.filterIndexed { i, _ -> i != index } }
                    }
                }
                error?.let { Text(it, color = MaterialTheme.colorScheme.error) }
            }
        }
        if (busy) {
            CircularProgressIndicator(Modifier.align(Alignment.CenterHorizontally).size(48.dp))
            Spacer(Modifier.height(12.dp))
        } else FloatingActions {
            if (editing) {
                ElevatedButton(onClick = { picker.launch(arrayOf("*/*")) },
                    enabled = work.files.size + uploads.size < 9, modifier = Modifier.heightIn(min = 48.dp),
                    elevation = ButtonDefaults.elevatedButtonElevation(defaultElevation = 4.dp)) {
                    Icon(Icons.Outlined.AttachFile, null, Modifier.size(20.dp))
                    Spacer(Modifier.width(6.dp))
                    Text(stringResource(R.string.work_add))
                }
                PrimaryAction(onClick = { confirm = true }, enabled = work.valid) {
                    Text(stringResource(R.string.work_submit))
                }
            } else {
                PrimaryAction(onClick = { editing = true }, enabled = true) {
                    Text(stringResource(R.string.work_edit))
                }
            }
        }
    }
    if (confirm) AlertDialog(onDismissRequest = { confirm = false },
        title = { Text(stringResource(R.string.work_submit)) },
        text = { Text(stringResource(if (activity.submitted) R.string.work_update else R.string.work_confirm)) },
        confirmButton = {
            TextButton(onClick = {
                if (busy || !confirm || !work.valid) return@TextButton
                confirm = false
                setBusy(true)
                error = null
                scope.launch {
                    try {
                        model.activityRequest { it.submit(activity.id, work, uploads) }
                        Toast.makeText(context, R.string.work_done, Toast.LENGTH_LONG).show()
                        dismiss()
                        model.activityRevision++
                    } catch (e: Exception) {
                        error = context.describe(e)
                    } finally { setBusy(false) }
                }
            }) { Text(stringResource(R.string.confirm)) }
        },
        dismissButton = { TextButton(onClick = { confirm = false }) { Text(stringResource(R.string.cancel)) } })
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
