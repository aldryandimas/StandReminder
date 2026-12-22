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
            column.addView(text(translate("next_line", "slot" to translate("no_schedule"))))
        } else {
            column.addView(text(translate("next_line", "slot" to slotText(settings, next))))
            val after = nextSlot(settings, next.time)
            if (after != null) column.addView(text(translate("after_line", "slot" to slotText(settings, after))))
        }
        column.addView(text(translate("schedule_long", "start" to "%02d:05".format(settings.startHour), "end" to "%02d:15".format(settings.endHour))))

        column.addView(button(if (settings.paused) translate("resume_reminders") else translate("pause_reminders")) {
            settings.paused = !settings.paused
            changed()
        })
        column.addView(button(translate("send_test")) {
            showNotification(this, translate("notif_test_title"), translate("notif_test_body"))
        })
        column.addView(button(translate("set_work_hours")) { editWorkHours() })

        val alarmManager = getSystemService(android.app.AlarmManager::class.java)
        if (!alarmManager.canScheduleExactAlarms()) {
            column.addView(button(translate("allow_exact_alarms")) {
                startActivity(Intent(AndroidSettings.ACTION_REQUEST_SCHEDULE_EXACT_ALARM, Uri.parse("package:$packageName")))
            })
        }

        column.addView(button(translate("language") + ": " + currentLanguage(this).name) { chooseLanguage() })

        column.addView(text(translate("leave_title"), 18f, bold = true))
        column.addView(button(translate("add_leave")) { addLeave() })
        for (leave in settings.leaves) {
            val row = LinearLayout(this)
            row.orientation = LinearLayout.HORIZONTAL
            val label = text(leaveText(leave))
            label.layoutParams = LinearLayout.LayoutParams(0, LinearLayout.LayoutParams.WRAP_CONTENT, 1f)
            row.addView(label)
            row.addView(button(translate("delete")) {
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

    private fun leaveText(leave: String): String {
        val range = leave.split("|")
        return translate("leave_range", "from" to range[0], "to" to range[1])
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
        val start = hourPicker(settings.startHour)
        val end = hourPicker(settings.endHour)
        val row = LinearLayout(this)
        row.gravity = android.view.Gravity.CENTER
        row.addView(text(translate("start")))
        row.addView(start)
        row.addView(text(translate("end")))
        row.addView(end)

        AlertDialog.Builder(this)
            .setTitle(translate("work_hours_title"))
            .setView(row)
            .setPositiveButton(translate("save")) { _, _ ->
                if (start.value > end.value) {
                    Toast.makeText(this, translate("error_hours"), Toast.LENGTH_SHORT).show()
                } else {
                    settings.startHour = start.value
                    settings.endHour = end.value
                    changed()
                }
            }
            .setNegativeButton(translate("cancel"), null)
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
