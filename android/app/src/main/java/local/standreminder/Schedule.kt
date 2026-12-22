package local.standreminder

import android.content.Context
import java.time.DayOfWeek
import java.time.Duration
import java.time.LocalDate
import java.time.ZoneId
import java.time.ZonedDateTime
import java.time.format.DateTimeFormatter
import java.util.Locale

// A getter, so a time zone change on the phone is picked up without restarting the app.
val ZONE: ZoneId get() = ZoneId.systemDefault()
val DAY_FORMAT: DateTimeFormatter = DateTimeFormatter.ofPattern("EEE d MMM", Locale.ENGLISH)
val CLOCK_FORMAT: DateTimeFormatter = DateTimeFormatter.ofPattern("HH:mm")

// Initial values only. Once changed in the app, the saved values are used instead.
// Leave/holidays: "yyyy-MM-dd|yyyy-MM-dd" (inclusive).
val DEFAULT_LEAVES = listOf("2026-12-21|2026-12-25", "2026-12-31|2027-01-01")
const val DEFAULT_START_HOUR = 9
const val DEFAULT_END_HOUR = 17

class Slot(val time: ZonedDateTime, val isStand: Boolean) {
    val kind: String get() = if (isStand) "stand" else "sit"
}

class Settings(context: Context) {
    private val prefs = context.getSharedPreferences("settings", Context.MODE_PRIVATE)

    var paused: Boolean
        get() = prefs.getBoolean("paused", false)
        set(value) { prefs.edit().putBoolean("paused", value).apply() }

    var startHour: Int
        get() = prefs.getInt("startHour", DEFAULT_START_HOUR)
        set(value) { prefs.edit().putInt("startHour", value).apply() }

    var endHour: Int
        get() = prefs.getInt("endHour", DEFAULT_END_HOUR)
        set(value) { prefs.edit().putInt("endHour", value).apply() }

    var leaves: List<String>
        get() {
            val saved = prefs.getString("leaves", null) ?: return DEFAULT_LEAVES
            return saved.split(";").filter { it.isNotEmpty() }
        }
        set(value) { prefs.edit().putString("leaves", value.joinToString(";")).apply() }
}

fun isActiveDay(settings: Settings, date: LocalDate): Boolean {
    if (settings.paused) return false
    if (date.dayOfWeek == DayOfWeek.SATURDAY || date.dayOfWeek == DayOfWeek.SUNDAY) return false
    val day = date.toString() // yyyy-MM-dd
    return settings.leaves.none { leave ->
        val range = leave.split("|")
        range[0] <= day && day <= range[1]
    }
}

/** Next slot after `after`: its time and whether it is stand or sit. */
fun nextSlot(settings: Settings, after: ZonedDateTime): Slot? {
    for (offset in 0L until 400L) {
        val date = after.toLocalDate().plusDays(offset)
        if (!isActiveDay(settings, date)) continue
        for (hour in settings.startHour..settings.endHour) {
            for (minute in listOf(5, 15)) {
                val time = date.atTime(hour, minute).atZone(ZONE)
                if (time.isAfter(after)) return Slot(time, minute == 5)
            }
        }
    }
    return null
}

fun statusText(settings: Settings, now: ZonedDateTime): String {
    if (settings.paused) return "Paused"
    if (!isActiveDay(settings, now.toLocalDate())) return "Day off today"
    val minuteOfDay = now.hour * 60 + now.minute
    if (minuteOfDay < settings.startHour * 60 + 5 || minuteOfDay >= settings.endHour * 60 + 15) {
        return "Outside work hours"
    }
    return if (now.minute in 5..14) "Standing now" else "Sitting now"
}

fun slotText(slot: Slot): String {
    return "${slot.kind} ${slot.time.format(DAY_FORMAT)}, ${slot.time.format(CLOCK_FORMAT)}"
}

/** The phase currently running (standing or sitting) and how far along it is, 0..1. */
class Phase(val isStand: Boolean, val progress: Float)

/** null when outside the schedule (day off, paused, or outside work hours). */
fun currentPhase(settings: Settings, now: ZonedDateTime): Phase? {
    if (!isActiveDay(settings, now.toLocalDate())) return null
    var previous: Slot? = null
    var next: Slot? = null
    for (hour in settings.startHour..settings.endHour) {
        for (minute in listOf(5, 15)) {
            val slot = Slot(now.toLocalDate().atTime(hour, minute).atZone(ZONE), minute == 5)
            if (!slot.time.isAfter(now)) previous = slot
            else if (next == null) next = slot
        }
    }
    if (previous == null || next == null) return null
    val total = Duration.between(previous.time, next.time).toMillis()
    val done = Duration.between(previous.time, now).toMillis()
    return Phase(previous.isStand, done.toFloat() / total)
}

/** Short version for the widget: "stand · 10:05", or with the date when it is not today. */
fun shortSlotText(slot: Slot, now: ZonedDateTime): String {
    val clock = slot.time.format(CLOCK_FORMAT)
    if (slot.time.toLocalDate() == now.toLocalDate()) return "${slot.kind} · $clock"
    return "${slot.kind} · ${slot.time.format(DAY_FORMAT)} $clock"
}
