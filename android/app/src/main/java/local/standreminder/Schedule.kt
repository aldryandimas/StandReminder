package local.standreminder

import android.content.Context
import java.time.DayOfWeek
import java.time.Duration
import java.time.LocalDate
import java.time.ZoneId
import java.time.ZonedDateTime
import java.time.format.DateTimeFormatter

// A getter, so a time zone change on the phone is picked up without restarting the app.
val ZONE: ZoneId get() = ZoneId.systemDefault()
val CLOCK_FORMAT: DateTimeFormatter = DateTimeFormatter.ofPattern("HH:mm")

// Initial values only. Once changed in the app, the saved values are used instead.
// Leave/holidays: "yyyy-MM-dd|yyyy-MM-dd" (inclusive).
val DEFAULT_LEAVES = listOf("2026-12-21|2026-12-25", "2026-12-31|2027-01-01")
const val DEFAULT_START_HOUR = 9
const val DEFAULT_END_HOUR = 17
const val DEFAULT_SIT_MINUTES = 60 // how long you sit between two stands
const val DEFAULT_STAND_MINUTES = 10 // how long each stand lasts

class Slot(val time: ZonedDateTime, val isStand: Boolean) {
    val kind: String get() = if (isStand) "stand" else "sit"
}

class Settings(val context: Context) {
    private val prefs = context.getSharedPreferences("settings", Context.MODE_PRIVATE)

    var paused: Boolean
        get() = prefs.getBoolean("paused", false)
        set(value) { prefs.edit().putBoolean("paused", value).apply() }

    var language: String
        get() = prefs.getString("language", LANGUAGE_SYSTEM) ?: LANGUAGE_SYSTEM
        set(value) { prefs.edit().putString("language", value).apply() }

    var startHour: Int
        get() = prefs.getInt("startHour", DEFAULT_START_HOUR)
        set(value) { prefs.edit().putInt("startHour", value).apply() }

    var endHour: Int
        get() = prefs.getInt("endHour", DEFAULT_END_HOUR)
        set(value) { prefs.edit().putInt("endHour", value).apply() }

    var startMinute: Int
        get() = prefs.getInt("startMinute", 0)
        set(value) { prefs.edit().putInt("startMinute", value).apply() }

    var endMinute: Int
        get() = prefs.getInt("endMinute", 0)
        set(value) { prefs.edit().putInt("endMinute", value).apply() }

    // The saved key keeps its old name, so existing settings survive.
    var sitMinutes: Int
        get() = prefs.getInt("intervalMinutes", DEFAULT_SIT_MINUTES)
        set(value) { prefs.edit().putInt("intervalMinutes", value).apply() }

    var standMinutes: Int
        get() = prefs.getInt("standMinutes", DEFAULT_STAND_MINUTES)
        set(value) { prefs.edit().putInt("standMinutes", value).apply() }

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

fun workStart(settings: Settings, date: LocalDate): ZonedDateTime = date.atTime(settings.startHour, settings.startMinute).atZone(ZONE)

fun workEnd(settings: Settings, date: LocalDate): ZonedDateTime = date.atTime(settings.endHour, settings.endMinute).atZone(ZONE)

/**
 * Stand and sit times of one day, in order. You sit for the sit time, then stand, and so on from work start.
 * A stand is only planned when its sit still fits before work ends.
 */
fun daySlots(settings: Settings, date: LocalDate): List<Slot> {
    val workEnd = workEnd(settings, date)
    val sitLength = settings.sitMinutes.toLong()
    val standLength = settings.standMinutes.toLong()
    val slots = mutableListOf<Slot>()
    var stand = workStart(settings, date).plusMinutes(sitLength)
    while (!stand.plusMinutes(standLength).isAfter(workEnd)) {
        slots.add(Slot(stand, true))
        slots.add(Slot(stand.plusMinutes(standLength), false))
        stand = stand.plusMinutes(standLength + sitLength)
    }
    return slots
}

/** Next slot after `after`: its time and whether it is stand or sit. */
fun nextSlot(settings: Settings, after: ZonedDateTime): Slot? {
    for (offset in 0L until 400L) {
        val date = after.toLocalDate().plusDays(offset)
        if (!isActiveDay(settings, date)) continue
        for (slot in daySlots(settings, date)) {
            if (slot.time.isAfter(after)) return slot
        }
    }
    return null
}

fun statusText(settings: Settings, now: ZonedDateTime): String {
    if (settings.paused) return t(settings.context, "status_paused")
    if (!isActiveDay(settings, now.toLocalDate())) return t(settings.context, "status_day_off")
    val phase = currentPhase(settings, now) ?: return t(settings.context, "status_outside_hours")
    return if (phase.isStand) t(settings.context, "status_standing") else t(settings.context, "status_sitting")
}

/** The weekday and date, with day and month names in the chosen language. */
fun dayText(context: Context, time: ZonedDateTime): String {
    return time.format(DateTimeFormatter.ofPattern("EEE d MMM", dateLocale(context)))
}

fun kindText(context: Context, slot: Slot): String = t(context, "kind_${slot.kind}")

fun slotText(settings: Settings, slot: Slot): String {
    val context = settings.context
    return t(context, "slot_line",
        "kind" to kindText(context, slot),
        "date" to dayText(context, slot.time),
        "time" to slot.time.format(CLOCK_FORMAT))
}

/** The phase currently running (standing or sitting) and how far along it is, 0..1. */
class Phase(val isStand: Boolean, val progress: Float)

/**
 * null when outside the schedule (day off, paused, or outside work hours).
 * Work start and work end count as sit points, so the time before the first stand and after the last sit is sitting.
 */
fun currentPhase(settings: Settings, now: ZonedDateTime): Phase? {
    val date = now.toLocalDate()
    if (!isActiveDay(settings, date)) return null
    val workStart = Slot(workStart(settings, date), false)
    val workEnd = Slot(workEnd(settings, date), false)
    var previous: Slot? = null
    var next: Slot? = null
    for (point in listOf(workStart) + daySlots(settings, date) + listOf(workEnd)) {
        if (!point.time.isAfter(now)) previous = point
        else if (next == null) next = point
    }
    if (previous == null || next == null) return null
    val total = Duration.between(previous.time, next.time).toMillis()
    val done = Duration.between(previous.time, now).toMillis()
    return Phase(previous.isStand, done.toFloat() / total)
}

/** Short version for the widget: "stand · 10:05", or with the date when it is not today. */
fun shortSlotText(settings: Settings, slot: Slot, now: ZonedDateTime): String {
    val kind = kindText(settings.context, slot)
    val clock = slot.time.format(CLOCK_FORMAT)
    if (slot.time.toLocalDate() == now.toLocalDate()) return "$kind · $clock"
    return "$kind · ${dayText(settings.context, slot.time)} $clock"
}
