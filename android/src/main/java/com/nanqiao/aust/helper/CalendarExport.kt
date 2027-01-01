package com.nanqiao.aust.helper

import android.Manifest
import android.content.ContentUris
import android.content.ContentValues
import android.content.Context
import android.content.pm.PackageManager
import android.provider.CalendarContract.Calendars
import android.provider.CalendarContract.Events
import android.provider.CalendarContract.Reminders
import android.widget.Toast
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.EventAvailable
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

private fun addEvents(context: Context, events: List<StudyEvent>, exam: Boolean): Int {
    val resolver = context.contentResolver
    val calendar = resolver.query(
        Calendars.CONTENT_URI, arrayOf(Calendars._ID),
        "${Calendars.VISIBLE}=1 AND ${Calendars.CALENDAR_ACCESS_LEVEL}>=?",
        arrayOf(Calendars.CAL_ACCESS_CONTRIBUTOR.toString()), "${Calendars.IS_PRIMARY} DESC"
    )?.use { if (it.moveToFirst()) it.getLong(0) else null } ?: throw CampusError(R.string.no_calendar)
    val now = System.currentTimeMillis()
    var added = 0
    for (event in events) {
        val start = event.instant(event.start) ?: continue
        val end = event.instant(event.end) ?: continue
        if (end <= start || (exam && (event.finished || start <= now))) continue
        val title = if (exam) context.getString(R.string.exam_title, event.name) else event.name
        val existing = resolver.query(
            Events.CONTENT_URI, arrayOf(Events._ID),
            "${Events.CALENDAR_ID}=? AND ${Events.DTSTART}=? AND ${Events.TITLE}=? AND ${Events.DELETED}=0",
            arrayOf(calendar.toString(), start.toString(), title), null
        )?.use { it.moveToFirst() } ?: throw CampusError(R.string.calendar_failure)
        if (existing) continue

        val values = ContentValues().apply {
            put(Events.CALENDAR_ID, calendar)
            put(Events.DTSTART, start)
            put(Events.DTEND, end)
            put(Events.EVENT_TIMEZONE, campusZone.id)
            put(Events.TITLE, title)
            put(Events.EVENT_LOCATION, event.location)
            put(Events.DESCRIPTION, event.detail)
            put(Events.HAS_ALARM, if (exam) 1 else 0)
        }
        val uri = resolver.insert(Events.CONTENT_URI, values) ?: throw CampusError(R.string.calendar_failure)
        if (exam) {
            val reminder = ContentValues().apply {
                put(Reminders.EVENT_ID, ContentUris.parseId(uri))
                put(Reminders.MINUTES, 60)
                put(Reminders.METHOD, Reminders.METHOD_ALERT)
            }
            resolver.insert(Reminders.CONTENT_URI, reminder)
        }
        added++
    }
    return added
}

@Composable
fun CalendarExport(events: List<StudyEvent>, exam: Boolean) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    var busy by remember { mutableStateOf(false) }
    var confirm by remember { mutableStateOf(false) }
    val permissions = arrayOf(Manifest.permission.READ_CALENDAR, Manifest.permission.WRITE_CALENDAR)
    fun save() {
        if (busy) return
        busy = true
        scope.launch {
            val result = try {
                val count = withContext(Dispatchers.IO) { addEvents(context, events, exam) }
                context.getString(R.string.calendar_saved, count)
            } catch (e: CampusError) {
                context.getString(e.resource)
            } catch (_: Exception) {
                context.getString(R.string.calendar_failure)
            } finally {
                busy = false
            }
            Toast.makeText(context, result, Toast.LENGTH_LONG).show()
        }
    }
    val permission = rememberLauncherForActivityResult(ActivityResultContracts.RequestMultiplePermissions()) { grants ->
        if (permissions.all { grants[it] == true }) save()
        else Toast.makeText(context, R.string.calendar_permission, Toast.LENGTH_LONG).show()
    }
    IconButton(onClick = { confirm = true }, enabled = events.isNotEmpty() && !busy) {
        Icon(Icons.Outlined.EventAvailable, stringResource(R.string.add_calendar))
    }
    if (confirm) AlertDialog(
        onDismissRequest = { confirm = false },
        title = { Text(stringResource(R.string.add_calendar)) },
        text = { Text(stringResource(if (exam) R.string.export_exams else R.string.export_courses)) },
        confirmButton = {
            TextButton(onClick = {
                confirm = false
                if (permissions.all { context.checkSelfPermission(it) == PackageManager.PERMISSION_GRANTED }) save()
                else permission.launch(permissions)
            }) { Text(stringResource(R.string.confirm)) }
        },
        dismissButton = { TextButton(onClick = { confirm = false }) { Text(stringResource(R.string.cancel)) } }
    )
}
