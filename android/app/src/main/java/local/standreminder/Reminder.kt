package local.standreminder

import android.app.AlarmManager
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.content.BroadcastReceiver
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.os.SystemClock
import android.view.View
import android.widget.RemoteViews
import java.time.Duration
import java.time.ZonedDateTime

const val CHANNEL_ID = "stand"
const val ACTION_WIDGET_TICK = "local.standreminder.WIDGET_TICK"
const val EXTRA_SLOT_MILLIS = "slotMillis"
const val EXTRA_IS_STAND = "isStand"
const val NOTIFICATION_MAX_LATE_MINUTES = 10L

/** Set the alarm for the next slot and refresh the widget. Call it whenever a setting changes. */
fun rescheduleAll(context: Context) {
    val settings = Settings(context)
    val alarmManager = context.getSystemService(AlarmManager::class.java)

    val intent = Intent(context, ReminderReceiver::class.java)
    val slot = nextSlot(settings, ZonedDateTime.now(ZONE))
    if (slot == null) {
        val existing = PendingIntent.getBroadcast(context, 0, intent, PendingIntent.FLAG_NO_CREATE or PendingIntent.FLAG_IMMUTABLE)
        if (existing != null) alarmManager.cancel(existing)
    } else {
        val triggerAt = slot.time.toInstant().toEpochMilli()
        intent.putExtra(EXTRA_SLOT_MILLIS, triggerAt)
        intent.putExtra(EXTRA_IS_STAND, slot.isStand)
        val pending = PendingIntent.getBroadcast(context, 0, intent, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
        if (alarmManager.canScheduleExactAlarms()) {
            alarmManager.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, triggerAt, pending)
        } else {
            // Without the exact alarm permission, Android may delay the alarm by a few minutes.
            alarmManager.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, triggerAt, pending)
        }
    }
    updateWidgets(context)
}

fun showNotification(context: Context, title: String, body: String) {
    val manager = context.getSystemService(NotificationManager::class.java)
    manager.createNotificationChannel(NotificationChannel(CHANNEL_ID, t(context, "channel_name"), NotificationManager.IMPORTANCE_HIGH))
    val open = PendingIntent.getActivity(context, 0, Intent(context, MainActivity::class.java), PendingIntent.FLAG_IMMUTABLE)
    val notification = android.app.Notification.Builder(context, CHANNEL_ID)
        .setSmallIcon(R.drawable.ic_stand)
        .setContentTitle(title)
        .setContentText(body)
        .setContentIntent(open)
        .setAutoCancel(true)
        .build()
    manager.notify(System.currentTimeMillis().toInt(), notification)
}

fun updateWidgets(context: Context) {
    val manager = AppWidgetManager.getInstance(context)
    val ids = manager.getAppWidgetIds(ComponentName(context, StandWidget::class.java))
    if (ids.isEmpty()) return

    val settings = Settings(context)
    val now = ZonedDateTime.now(ZONE)
    val phase = currentPhase(settings, now)
    val slot = nextSlot(settings, now)

    val views = RemoteViews(context.packageName, R.layout.widget)
    val colors = when {
        phase == null -> RING_IDLE
        phase.isStand -> RING_STAND
        else -> RING_SIT
    }
    views.setImageViewBitmap(R.id.widget_ring, drawRing(phase?.progress ?: 0f, colors))
    views.setTextViewText(R.id.widget_status, statusText(settings, now))

    if (slot == null) {
        views.setTextViewText(R.id.widget_next, t(context, "no_schedule"))
        views.setTextViewText(R.id.widget_after, "")
        views.setViewVisibility(R.id.widget_countdown, View.GONE)
        views.setTextViewText(R.id.widget_center, "--")
        views.setViewVisibility(R.id.widget_center, View.VISIBLE)
    } else {
        views.setTextViewText(R.id.widget_next, t(context, "label_next") + "  " + shortSlotText(settings, slot, now))
        val after = nextSlot(settings, slot.time)
        views.setTextViewText(R.id.widget_after, if (after == null) "" else t(context, "label_after") + "  " + shortSlotText(settings, after, now))

        val untilMillis = Duration.between(now, slot.time).toMillis()
        if (phase != null && untilMillis < 60 * 60 * 1000) {
            // The chronometer counts down every second by itself, without widget updates.
            views.setChronometerCountDown(R.id.widget_countdown, true)
            views.setChronometer(R.id.widget_countdown, SystemClock.elapsedRealtime() + untilMillis, null, true)
            views.setViewVisibility(R.id.widget_countdown, View.VISIBLE)
            views.setViewVisibility(R.id.widget_center, View.GONE)
        } else {
            views.setTextViewText(R.id.widget_center, slot.time.format(CLOCK_FORMAT))
            views.setViewVisibility(R.id.widget_center, View.VISIBLE)
            views.setViewVisibility(R.id.widget_countdown, View.GONE)
        }
    }

    val open = PendingIntent.getActivity(context, 0, Intent(context, MainActivity::class.java), PendingIntent.FLAG_IMMUTABLE)
    views.setOnClickPendingIntent(R.id.widget_root, open)
    manager.updateAppWidget(ids, views)

    scheduleWidgetTick(context, phase != null)
}

/**
 * The widget ring moves once per minute. The alarm is not WAKEUP: when the screen is off it waits until the phone wakes up,
 * so it adds no battery drain.
 */
fun scheduleWidgetTick(context: Context, needed: Boolean) {
    val alarmManager = context.getSystemService(AlarmManager::class.java)
    val intent = Intent(context, ReminderReceiver::class.java).setAction(ACTION_WIDGET_TICK)
    val pending = PendingIntent.getBroadcast(context, 1, intent, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
    alarmManager.cancel(pending)
    if (needed) {
        val nextMinute = (System.currentTimeMillis() / 60000 + 1) * 60000
        alarmManager.set(AlarmManager.RTC, nextMinute, pending)
    }
}

/** Called by the alarm (with the slot extra) and by boot/app update (without it). */
class ReminderReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action == ACTION_WIDGET_TICK) {
            updateWidgets(context)
            return
        }
        val slotMillis = intent.getLongExtra(EXTRA_SLOT_MILLIS, 0L)
        if (slotMillis != 0L) {
            val lateMinutes = (System.currentTimeMillis() - slotMillis) / 60000
            if (lateMinutes <= NOTIFICATION_MAX_LATE_MINUTES) {
                val minutes = Settings(context).standMinutes.toString()
                if (intent.getBooleanExtra(EXTRA_IS_STAND, true)) {
                    showNotification(context, t(context, "notif_stand_title"), t(context, "notif_stand_body", "minutes" to minutes))
                } else {
                    showNotification(context, t(context, "notif_sit_title"), t(context, "notif_sit_body", "minutes" to minutes))
                }
            }
        }
        rescheduleAll(context)
    }
}

class StandWidget : android.appwidget.AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        rescheduleAll(context)
    }
}
