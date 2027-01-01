package com.nanqiao.aust.helper

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.widget.RemoteViews
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch

class CourseWidget : AgendaWidget(false)
class ExamWidget : AgendaWidget(true)

open class AgendaWidget(private val exams: Boolean) : AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        val pending = goAsync()
        CoroutineScope(Dispatchers.IO).launch {
            try {
                val vault = Vault(context)
                val agenda = runCatching { vault.agenda(vault.account(Service.Academic).session?.owner) }.getOrNull()
                draw(context, manager, ids, agenda, exams)
            } finally {
                pending.finish()
            }
        }
    }

    companion object {
        fun updateAll(context: Context, agenda: Agenda?) {
            val manager = AppWidgetManager.getInstance(context) ?: return
            for (provider in listOf(CourseWidget::class.java, ExamWidget::class.java)) {
                val ids = manager.getAppWidgetIds(ComponentName(context, provider))
                if (ids.isNotEmpty()) draw(context, manager, ids, agenda, provider == ExamWidget::class.java)
            }
        }

        private fun draw(context: Context, manager: AppWidgetManager, ids: IntArray, agenda: Agenda?, exams: Boolean) {
            val now = System.currentTimeMillis()
            val entries = if (exams) agenda?.exams else agenda?.schedule?.visible
            val event = entries?.firstOrNull { it.upcoming(now) }
            val intent = Intent(context, MainActivity::class.java)
                .putExtra("destination", if (exams) "exams" else "courses")
                .addFlags(Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP)
            val click = PendingIntent.getActivity(context, if (exams) 1 else 0, intent,
                PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)
            val views = RemoteViews(context.packageName, R.layout.agenda_widget)
            val heading = when {
                exams -> R.string.exams
                event?.current(now) == true -> R.string.in_progress
                else -> R.string.next_class
            }
            val empty = if (agenda == null) R.string.login_academic else R.string.no_upcoming
            views.setTextViewText(R.id.widget_category, context.getString(heading))
            views.setTextViewText(R.id.widget_title, event?.name ?: context.getString(empty))
            views.setTextViewText(R.id.widget_detail, event?.let {
                listOf(it.day, it.time, it.location).filter(String::isNotBlank).joinToString("  ")
            }.orEmpty())
            views.setOnClickPendingIntent(R.id.widget_root, click)
            manager.updateAppWidget(ids, views)
        }
    }
}
