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
            column.addView(text("Berikutnya: tidak ada jadwal"))
        } else {
            column.addView(text("Berikutnya: ${slotText(next)}"))
            val after = nextSlot(settings, next.time)
            if (after != null) column.addView(text("Setelahnya: ${slotText(after)}"))
        }
        column.addView(text("Jadwal: Senin-Jumat, %02d.05-%02d.15 WIB (berdiri :05, duduk :15)".format(settings.startHour, settings.endHour)))

        column.addView(button(if (settings.paused) "Lanjutkan pengingat" else "Jeda pengingat") {
            settings.paused = !settings.paused
            changed()
        })
        column.addView(button("Kirim notifikasi tes") {
            showNotification(this, "Tes pengingat", "Kalau ini muncul, notifikasi berfungsi.")
        })
        column.addView(button("Atur jam kerja") { editWorkHours() })

        val alarmManager = getSystemService(android.app.AlarmManager::class.java)
        if (!alarmManager.canScheduleExactAlarms()) {
            column.addView(button("Izinkan alarm tepat waktu") {
                startActivity(Intent(AndroidSettings.ACTION_REQUEST_SCHEDULE_EXACT_ALARM, Uri.parse("package:$packageName")))
            })
        }

        column.addView(text("Cuti / tanggal merah", 18f, bold = true))
        column.addView(button("Tambah cuti / tanggal merah") { addLeave() })
        for (leave in settings.leaves) {
            val row = LinearLayout(this)
            row.orientation = LinearLayout.HORIZONTAL
            val label = text(leave.replace("|", " s/d "))
            label.layoutParams = LinearLayout.LayoutParams(0, LinearLayout.LayoutParams.WRAP_CONTENT, 1f)
            row.addView(label)
            row.addView(button("Hapus") {
                settings.leaves = settings.leaves - leave
                changed()
            })
            column.addView(row)
        }

        val scroll = ScrollView(this)
        scroll.addView(column)
        // Android 15+ menggambar app sampai di bawah status bar, jadi beri jarak sebesar status bar.
        scroll.setOnApplyWindowInsetsListener { view, insets ->
            val bars = insets.getInsets(android.view.WindowInsets.Type.systemBars())
            view.setPadding(0, bars.top, 0, bars.bottom)
            insets
        }
        setContentView(scroll)
    }

    private fun addLeave() {
        pickDate("Cuti dari tanggal") { from ->
            pickDate("Sampai tanggal") { to ->
                if (to.isBefore(from)) {
                    Toast.makeText(this, "Tanggal sampai lebih awal dari tanggal dari", Toast.LENGTH_SHORT).show()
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
            onPicked(LocalDate.of(year, monthIndex + 1, day)) // monthIndex mulai dari 0
        }, today.year, today.monthValue - 1, today.dayOfMonth)
        dialog.setTitle(title)
        dialog.show()
    }

    private fun editWorkHours() {
        val start = hourPicker(settings.startHour)
        val end = hourPicker(settings.endHour)
        val row = LinearLayout(this)
        row.gravity = android.view.Gravity.CENTER
        row.addView(text("Mulai"))
        row.addView(start)
        row.addView(text("Selesai"))
        row.addView(end)

        AlertDialog.Builder(this)
            .setTitle("Jam kerja (berdiri :05, duduk :15)")
            .setView(row)
            .setPositiveButton("Simpan") { _, _ ->
                if (start.value > end.value) {
                    Toast.makeText(this, "Jam mulai harus sebelum jam selesai", Toast.LENGTH_SHORT).show()
                } else {
                    settings.startHour = start.value
                    settings.endHour = end.value
                    changed()
                }
            }
            .setNegativeButton("Batal", null)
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
