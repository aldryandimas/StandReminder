package local.standreminder

import android.Manifest
import android.app.Activity
import android.app.AlertDialog
import android.app.DatePickerDialog
import android.content.Intent
import android.graphics.Color
import android.graphics.drawable.GradientDrawable
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import android.provider.Settings as AndroidSettings
import android.view.View
import android.view.Gravity
import android.widget.Chronometer
import android.widget.ImageView
import android.widget.LinearLayout
import android.widget.NumberPicker
import android.widget.RelativeLayout
import android.widget.ScrollView
import android.widget.TextView
import android.widget.Toast
import java.time.Duration
import java.time.LocalDate
import java.time.ZonedDateTime
import java.time.format.DateTimeFormatter
import java.util.Locale

private val NAVY = Color.parseColor("#0F1230")
private val PLUM = Color.parseColor("#1E0F33")
private val WHITE = Color.WHITE
private val MUTED = Color.parseColor("#C5CAE9")
private val LEAVE_DAY_FORMAT: DateTimeFormatter = DateTimeFormatter.ofPattern("d MMM", Locale.ENGLISH)

const val REQUEST_LANGUAGE_FILE = 1

class MainActivity : Activity() {
    private lateinit var settings: Settings

    private fun translate(key: String, vararg values: Pair<String, String>): String = t(this, key, *values)

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        settings = Settings(this)
        if (Build.VERSION.SDK_INT >= 33) {
            requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), 0)
        }
    }

    private val handler = Handler(Looper.getMainLooper())
    private val refreshEveryMinute = object : Runnable {
        override fun run() {
            showScreen()
            handler.postDelayed(this, 60_000)
        }
    }

    override fun onResume() {
        super.onResume()
        rescheduleAll(this)
        refreshEveryMinute.run()
    }

    override fun onPause() {
        super.onPause()
        handler.removeCallbacks(refreshEveryMinute)
    }

    private fun changed() {
        rescheduleAll(this)
        showScreen()
    }

    private fun dp(value: Int): Int = (value * resources.displayMetrics.density).toInt()

    private fun roundedBackground(color: Int): GradientDrawable {
        val shape = GradientDrawable()
        shape.setColor(color)
        shape.cornerRadius = dp(18).toFloat()
        return shape
    }

    private fun label(content: String, size: Float, color: Int, bold: Boolean = false): TextView {
        val view = TextView(this)
        view.text = content
        view.textSize = size
        view.setTextColor(color)
        if (bold) view.setTypeface(null, android.graphics.Typeface.BOLD)
        return view
    }

    /** Adds a view with a gap above it. */
    private fun addWithGap(parent: LinearLayout, child: View, gapDp: Int = 12) {
        val params = LinearLayout.LayoutParams(LinearLayout.LayoutParams.MATCH_PARENT, LinearLayout.LayoutParams.WRAP_CONTENT)
        params.topMargin = dp(gapDp)
        parent.addView(child, params)
    }

    private fun card(title: String, detail: String, accent: Int): LinearLayout {
        val box = LinearLayout(this)
        box.orientation = LinearLayout.VERTICAL
        box.setPadding(dp(16), dp(12), dp(16), dp(12))
        box.background = roundedBackground(Color.argb(24, 255, 255, 255))
        box.addView(label(title.uppercase(), 11f, accent, bold = true))
        box.addView(label(detail, 16f, WHITE))
        return box
    }

    /** A rounded button. With `fill` colors it is solid (main action), without it is a soft outline-less pill. */
    private fun pill(text: String, fill: IntArray?, onClick: () -> Unit): TextView {
        val view = label(text, 15f, if (fill == null) WHITE else NAVY, bold = true)
        view.gravity = Gravity.CENTER
        view.setPadding(dp(16), dp(14), dp(16), dp(14))
        if (fill == null) {
            view.background = roundedBackground(Color.argb(30, 255, 255, 255))
        } else {
            val gradient = GradientDrawable(GradientDrawable.Orientation.LEFT_RIGHT, fill)
            gradient.cornerRadius = dp(28).toFloat()
            view.background = gradient
        }
        view.setOnClickListener { onClick() }
        return view
    }

    private fun leaveLabel(leave: String): String {
        val range = leave.split("|")
        val from = LocalDate.parse(range[0])
        val to = LocalDate.parse(range[1])
        if (from == to) return from.format(LEAVE_DAY_FORMAT)
        return translate("leave_range", "from" to from.format(LEAVE_DAY_FORMAT), "to" to to.format(LEAVE_DAY_FORMAT))
    }

    /** Full-width text line with its text in the middle, so lines of different widths line up. */
    private fun addCentered(parent: LinearLayout, text: TextView) {
        text.gravity = Gravity.CENTER
        parent.addView(text, LinearLayout.LayoutParams(LinearLayout.LayoutParams.MATCH_PARENT, LinearLayout.LayoutParams.WRAP_CONTENT))
    }

    /** The progress ring with the countdown (or the next slot's clock time) in the middle. */
    private fun ring(now: ZonedDateTime, phase: Phase?, next: Slot?, colors: IntArray): RelativeLayout {
        val frame = RelativeLayout(this)
        val image = ImageView(this)
        image.setImageBitmap(drawRing(phase?.progress ?: 0f, colors))
        val imageParams = RelativeLayout.LayoutParams(dp(240), dp(240))
        imageParams.addRule(RelativeLayout.CENTER_IN_PARENT)
        frame.addView(image, imageParams)

        val center = LinearLayout(this)
        center.orientation = LinearLayout.VERTICAL
        center.gravity = Gravity.CENTER

        if (next == null) {
            addCentered(center, label("--", 40f, WHITE, bold = true))
        } else {
            val untilMillis = Duration.between(now, next.time).toMillis()
            if (phase != null && untilMillis < 60 * 60 * 1000) {
                // The chronometer counts down every second by itself.
                val countdown = Chronometer(this)
                countdown.isCountDown = true
                countdown.base = SystemClock.elapsedRealtime() + untilMillis
                countdown.textSize = 40f
                countdown.setTextColor(WHITE)
                countdown.setTypeface(null, android.graphics.Typeface.BOLD)
                countdown.start()
                addCentered(center, countdown)
                addCentered(center, label(translate("caption_to_${next.kind}"), 14f, MUTED))
            } else {
                addCentered(center, label(next.time.format(CLOCK_FORMAT), 40f, WHITE, bold = true))
                addCentered(center, label(translate("caption_next_${next.kind}"), 14f, MUTED))
            }
        }
        val centerParams = RelativeLayout.LayoutParams(RelativeLayout.LayoutParams.WRAP_CONTENT, RelativeLayout.LayoutParams.WRAP_CONTENT)
        centerParams.addRule(RelativeLayout.CENTER_IN_PARENT)
        frame.addView(center, centerParams)
        return frame
    }

    private fun showScreen() {
        val now = ZonedDateTime.now(ZONE)
        val phase = currentPhase(settings, now)
        val next = nextSlot(settings, now)
        val colors = when {
            phase == null -> RING_IDLE
            phase.isStand -> RING_STAND
            else -> RING_SIT
        }

        val column = LinearLayout(this)
        column.orientation = LinearLayout.VERTICAL
        column.setPadding(dp(20), dp(24), dp(20), dp(24))

        column.addView(label(statusText(settings, now), 28f, WHITE, bold = true))
        column.addView(label(translate("schedule_short", "start" to "%02d:%02d".format(settings.startHour, settings.startMinute), "end" to "%02d:%02d".format(settings.endHour, settings.endMinute)), 13f, MUTED))

        addWithGap(column, ring(now, phase, next, colors), 16)

        if (next == null) {
            addWithGap(column, card(translate("label_next"), translate("no_schedule"), colors[0]), 16)
        } else {
            addWithGap(column, card(translate("label_next"), slotText(settings, next), colors[0]), 16)
            val after = nextSlot(settings, next.time)
            if (after != null) addWithGap(column, card(translate("label_after"), slotText(settings, after), colors[1]))
        }

        addWithGap(column, pill(if (settings.paused) translate("resume_reminders") else translate("pause_reminders"), colors) {
            settings.paused = !settings.paused
            changed()
        }, 20)

        val smallButtons = LinearLayout(this)
        smallButtons.orientation = LinearLayout.HORIZONTAL
        val testButton = pill(translate("send_test"), null) {
            showNotification(this, translate("notif_test_title"), translate("notif_test_body"))
        }
        val hoursButton = pill(translate("set_work_hours"), null) { editWorkHours() }
        val leftParams = LinearLayout.LayoutParams(0, LinearLayout.LayoutParams.WRAP_CONTENT, 1f)
        leftParams.marginEnd = dp(6)
        val rightParams = LinearLayout.LayoutParams(0, LinearLayout.LayoutParams.WRAP_CONTENT, 1f)
        rightParams.marginStart = dp(6)
        smallButtons.addView(testButton, leftParams)
        smallButtons.addView(hoursButton, rightParams)
        addWithGap(column, smallButtons)

        val alarmManager = getSystemService(android.app.AlarmManager::class.java)
        if (!alarmManager.canScheduleExactAlarms()) {
            addWithGap(column, pill(translate("allow_exact_alarms"), RING_SIT) {
                startActivity(Intent(AndroidSettings.ACTION_REQUEST_SCHEDULE_EXACT_ALARM, Uri.parse("package:$packageName")))
            })
        }

        addWithGap(column, pill(translate("language") + ": " + currentLanguage(this).name, null) { chooseLanguage() })

        addWithGap(column, label(translate("leave_title"), 18f, WHITE, bold = true), 28)
        addWithGap(column, pill(translate("add_leave"), null) { addLeave() })
        for (leave in settings.leaves) {
            val row = LinearLayout(this)
            row.orientation = LinearLayout.HORIZONTAL
            row.gravity = Gravity.CENTER_VERTICAL
            row.setPadding(dp(16), dp(4), dp(8), dp(4))
            row.background = roundedBackground(Color.argb(24, 255, 255, 255))
            val dates = label(leaveLabel(leave), 16f, WHITE)
            row.addView(dates, LinearLayout.LayoutParams(0, LinearLayout.LayoutParams.WRAP_CONTENT, 1f))
            val delete = label(translate("delete"), 14f, colors[1], bold = true)
            delete.setPadding(dp(12), dp(12), dp(12), dp(12))
            delete.setOnClickListener {
                settings.leaves = settings.leaves - leave
                changed()
            }
            row.addView(delete)
            addWithGap(column, row, 8)
        }

        val scroll = ScrollView(this)
        scroll.background = GradientDrawable(GradientDrawable.Orientation.TOP_BOTTOM, intArrayOf(NAVY, PLUM))
        scroll.addView(column)
        // Android 15+ draws the app under the status bar, so add padding the size of the status bar.
        scroll.setOnApplyWindowInsetsListener { view, insets ->
            val bars = insets.getInsets(android.view.WindowInsets.Type.systemBars())
            view.setPadding(0, bars.top, 0, bars.bottom)
            insets
        }
        setContentView(scroll)
    }

    private fun chooseLanguage() {
        val all = languages(this)
        val items = listOf(translate("language_system")) + all.map { it.name } + translate("language_add")
        AlertDialog.Builder(this)
            .setTitle(translate("language"))
            .setItems(items.toTypedArray()) { _, index ->
                when {
                    index == 0 -> setLanguage(LANGUAGE_SYSTEM)
                    index <= all.size -> setLanguage(all[index - 1].code)
                    else -> pickLanguageFile()
                }
            }
            .show()
    }

    private fun setLanguage(code: String) {
        settings.language = code
        changed()
    }

    private fun pickLanguageFile() {
        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT)
        intent.addCategory(Intent.CATEGORY_OPENABLE)
        intent.type = "*/*"
        startActivityForResult(intent, REQUEST_LANGUAGE_FILE)
    }

    @Deprecated("Plain Activity has no other way to get a picked file without adding a dependency")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode != REQUEST_LANGUAGE_FILE || resultCode != RESULT_OK) return
        val uri = data?.data ?: return
        val content = contentResolver.openInputStream(uri)?.bufferedReader()?.use { it.readText() }
        val language = if (content == null) null else parseLanguage(content)
        if (content == null || language == null) {
            Toast.makeText(this, translate("language_add_failed"), Toast.LENGTH_LONG).show()
            return
        }
        saveCustomLanguage(this, language, content)
        setLanguage(language.code)
    }

    private fun addLeave() {
        pickDate(translate("leave_from")) { from ->
            pickDate(translate("leave_until")) { to ->
                if (to.isBefore(from)) {
                    Toast.makeText(this, translate("error_end_before_start"), Toast.LENGTH_SHORT).show()
                } else {
                    settings.leaves = (settings.leaves + "$from|$to").sorted()
                    changed()
                }
            }
        }
    }

    private fun pickDate(title: String, onPicked: (LocalDate) -> Unit) {
        val today = LocalDate.now(ZONE)
        val dialog = DatePickerDialog(this, { _, year, monthIndex, day ->
            onPicked(LocalDate.of(year, monthIndex + 1, day)) // monthIndex starts at 0
        }, today.year, today.monthValue - 1, today.dayOfMonth)
        dialog.setTitle(title)
        dialog.show()
    }

    private fun editWorkHours() {
        val startHour = twoDigitPicker(23, settings.startHour)
        val startMinute = twoDigitPicker(59, settings.startMinute)
        val endHour = twoDigitPicker(23, settings.endHour)
        val endMinute = twoDigitPicker(59, settings.endMinute)
        val every = numberPicker(1, 240, settings.intervalMinutes)
        val stand = numberPicker(1, 60, settings.standMinutes)

        val minutesRow = LinearLayout(this)
        minutesRow.gravity = android.view.Gravity.CENTER
        minutesRow.addView(dialogLabel(translate("every_minutes")))
        minutesRow.addView(every)
        minutesRow.addView(dialogLabel(translate("stand_minutes")))
        minutesRow.addView(stand)

        val dialogContent = LinearLayout(this)
        dialogContent.orientation = LinearLayout.VERTICAL
        dialogContent.addView(timeRow(translate("start"), startHour, startMinute))
        dialogContent.addView(timeRow(translate("end"), endHour, endMinute))
        dialogContent.addView(minutesRow)

        AlertDialog.Builder(this)
            .setTitle(translate("work_hours_title"))
            .setView(dialogContent)
            .setPositiveButton(translate("save")) { _, _ ->
                val startTotal = startHour.value * 60 + startMinute.value
                val endTotal = endHour.value * 60 + endMinute.value
                if (startTotal >= endTotal) {
                    Toast.makeText(this, translate("error_hours"), Toast.LENGTH_SHORT).show()
                } else if (stand.value >= every.value) {
                    Toast.makeText(this, translate("error_intervals"), Toast.LENGTH_SHORT).show()
                } else {
                    settings.startHour = startHour.value
                    settings.startMinute = startMinute.value
                    settings.endHour = endHour.value
                    settings.endMinute = endMinute.value
                    settings.intervalMinutes = every.value
                    settings.standMinutes = stand.value
                    changed()
                }
            }
            .setNegativeButton(translate("cancel"), null)
            .show()
    }

    private fun dialogLabel(content: String): TextView {
        val view = label(content, 16f, WHITE)
        view.setPadding(dp(12), 0, dp(12), 0)
        return view
    }

    private fun numberPicker(min: Int, max: Int, selected: Int): NumberPicker {
        val picker = NumberPicker(this)
        picker.minValue = min
        picker.maxValue = max
        picker.value = selected
        return picker
    }

    /** Shows 00, 01, ... up to `max`. Used for hours (23) and minutes (59). */
    private fun twoDigitPicker(max: Int, selected: Int): NumberPicker {
        val picker = numberPicker(0, max, selected)
        picker.setFormatter { "%02d".format(it) }
        return picker
    }

    /** One dialog row: label, hour picker, colon, minute picker. */
    private fun timeRow(title: String, hour: NumberPicker, minute: NumberPicker): LinearLayout {
        val row = LinearLayout(this)
        row.gravity = Gravity.CENTER
        row.addView(dialogLabel(title))
        row.addView(hour)
        row.addView(dialogLabel(":"))
        row.addView(minute)
        return row
    }
}
