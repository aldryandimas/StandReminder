package local.standreminder

import android.Manifest
import android.app.Activity
import android.app.AlertDialog
import android.app.DatePickerDialog
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.provider.Settings as AndroidSettings
import android.view.View
import android.widget.Button
import android.widget.LinearLayout
import android.widget.NumberPicker
import android.widget.ScrollView
import android.widget.TextView
import android.widget.Toast
import java.time.LocalDate
import java.time.ZonedDateTime

class MainActivity : Activity() {
    private lateinit var settings: Settings

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        settings = Settings(this)
        if (Build.VERSION.SDK_INT >= 33) {
            requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), 0)
        }
    }

    override fun onResume() {
        super.onResume()
        rescheduleAll(this)
        showScreen()
    }

    private fun changed() {
        rescheduleAll(this)
        showScreen()
    }

    private fun text(content: String, size: Float = 16f, bold: Boolean = false): TextView {
        val view = TextView(this)
        view.text = content
        view.textSize = size
        if (bold) view.setTypeface(null, android.graphics.Typeface.BOLD)
        view.setPadding(0, 8, 0, 8)
        return view
    }

    private fun button(label: String, onClick: () -> Unit): Button {
        val view = Button(this)
        view.text = label
        view.setOnClickListener { onClick() }
        return view
    }

    private fun showScreen() {
        val now = ZonedDateTime.now(ZONE)
        val column = LinearLayout(this)
        column.orientation = LinearLayout.VERTICAL
        column.setPadding(48, 48, 48, 48)

        column.addView(text(statusText(settings, now), 24f, bold = true))
        val next = nextSlot(settings, now)
        if (next == null) {
            column.addView(text("Next: no schedule"))
        } else {
            column.addView(text("Next: ${slotText(next)}"))
            val after = nextSlot(settings, next.time)
            if (after != null) column.addView(text("After that: ${slotText(after)}"))
        }
        column.addView(text("Schedule: Monday-Friday, %02d:05-%02d:15 WIB (stand :05, sit :15)".format(settings.startHour, settings.endHour)))

        column.addView(button(if (settings.paused) "Resume reminders" else "Pause reminders") {
            settings.paused = !settings.paused
            changed()
        })
        column.addView(button("Send test notification") {
            showNotification(this, "Test reminder", "If you see this, notifications work.")
        })
        column.addView(button("Set work hours") { editWorkHours() })

        val alarmManager = getSystemService(android.app.AlarmManager::class.java)
        if (!alarmManager.canScheduleExactAlarms()) {
            column.addView(button("Allow exact alarms") {
                startActivity(Intent(AndroidSettings.ACTION_REQUEST_SCHEDULE_EXACT_ALARM, Uri.parse("package:$packageName")))
            })
        }

        column.addView(text("Leave / holidays", 18f, bold = true))
        column.addView(button("Add leave / holiday") { addLeave() })
        for (leave in settings.leaves) {
            val row = LinearLayout(this)
            row.orientation = LinearLayout.HORIZONTAL
            val label = text(leave.replace("|", " to "))
            label.layoutParams = LinearLayout.LayoutParams(0, LinearLayout.LayoutParams.WRAP_CONTENT, 1f)
            row.addView(label)
            row.addView(button("Delete") {
                settings.leaves = settings.leaves - leave
                changed()
            })
            column.addView(row)
        }

        val scroll = ScrollView(this)
        scroll.addView(column)
        // Android 15+ draws the app under the status bar, so add padding the size of the status bar.
        scroll.setOnApplyWindowInsetsListener { view, insets ->
            val bars = insets.getInsets(android.view.WindowInsets.Type.systemBars())
            view.setPadding(0, bars.top, 0, bars.bottom)
            insets
        }
        setContentView(scroll)
    }

    private fun addLeave() {
        pickDate("Leave from") { from ->
            pickDate("Until") { to ->
                if (to.isBefore(from)) {
                    Toast.makeText(this, "The end date is before the start date", Toast.LENGTH_SHORT).show()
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
        val start = hourPicker(settings.startHour)
        val end = hourPicker(settings.endHour)
        val row = LinearLayout(this)
        row.gravity = android.view.Gravity.CENTER
        row.addView(text("Start"))
        row.addView(start)
        row.addView(text("End"))
        row.addView(end)

        AlertDialog.Builder(this)
            .setTitle("Work hours (stand :05, sit :15)")
            .setView(row)
            .setPositiveButton("Save") { _, _ ->
                if (start.value > end.value) {
                    Toast.makeText(this, "The start hour must be before the end hour", Toast.LENGTH_SHORT).show()
                } else {
                    settings.startHour = start.value
                    settings.endHour = end.value
                    changed()
                }
            }
            .setNegativeButton("Cancel", null)
            .show()
    }

    private fun hourPicker(selected: Int): NumberPicker {
        val picker = NumberPicker(this)
        picker.minValue = 0
        picker.maxValue = 23
        picker.value = selected
        picker.setFormatter { "%02d".format(it) }
        return picker
    }
}
