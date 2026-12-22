import SwiftUI

struct ContentView: View {
    @ObservedObject var settings: Settings
    @State private var newLeaveFrom = Date()
    @State private var newLeaveTo = Date()
    @State private var showDateError = false
    @State private var showLanguageImporter = false
    @State private var showLanguageError = false

    var body: some View {
        NavigationView {
            Form {
                statusSection
                controlsSection
                workHoursSection
                leaveSection
                languageSection
            }
            .navigationTitle("Stand Reminder")
        }
        .navigationViewStyle(.stack)
        .alert(t("error_end_before_start"), isPresented: $showDateError) {
            Button(t("ok"), role: .cancel) {}
        }
        .alert(t("language_add_failed"), isPresented: $showLanguageError) {
            Button(t("ok"), role: .cancel) {}
        }
        .fileImporter(isPresented: $showLanguageImporter, allowedContentTypes: [.json]) { result in
            importLanguage(result)
        }
    }

    private var statusSection: some View {
        Section {
            // Refreshes every 30 seconds so the status and next slot stay current.
            TimelineView(.periodic(from: Date(), by: 30)) { context in
                VStack(alignment: .leading, spacing: 6) {
                    Text(statusText(settings, context.date)).font(.title2.bold())
                    let slots = upcomingSlots(settings, after: context.date, count: 2)
                    if slots.isEmpty {
                        Text(t("next_line", ["slot": t("no_schedule")]))
                    } else {
                        Text(t("next_line", ["slot": slotText(slots[0])]))
                        if slots.count > 1 { Text(t("after_line", ["slot": slotText(slots[1])])) }
                    }
                    Text(t("schedule_long", ["start": String(format: "%02d:%02d", settings.startHour, settings.startMinute),
                                           "end": String(format: "%02d:%02d", settings.endHour, settings.endMinute),
                                           "every": String(settings.intervalMinutes), "stand": String(settings.standMinutes)]))
                        .font(.footnote)
                        .foregroundColor(.secondary)
                }
            }
        }
    }

    private var controlsSection: some View {
        Section {
            Toggle(t("pause_reminders"), isOn: $settings.paused)
                .onChange(of: settings.paused) { _ in rescheduleNotifications(settings) }
            Button(t("send_test")) { sendTestNotification() }
        }
    }

    private var workHoursSection: some View {
        Section(t("work_hours_title")) {
            timePicker(t("start"), hour: $settings.startHour, minute: $settings.startMinute)
            timePicker(t("end"), hour: $settings.endHour, minute: $settings.endMinute)
            Stepper("\(t("every_minutes")): \(settings.intervalMinutes)", value: $settings.intervalMinutes, in: 5...240, step: 5)
                .onChange(of: settings.intervalMinutes) { interval in
                    if settings.standMinutes >= interval { settings.standMinutes = interval - 1 }
                    rescheduleNotifications(settings)
                }
            Stepper("\(t("stand_minutes")): \(settings.standMinutes)", value: $settings.standMinutes, in: 1...(settings.intervalMinutes - 1))
                .onChange(of: settings.standMinutes) { _ in rescheduleNotifications(settings) }
        }
        // Keep the end after the start: the one that was not just changed moves along.
        .onChange(of: startTotalMinutes) { start in
            if endTotalMinutes < start {
                settings.endHour = settings.startHour
                settings.endMinute = settings.startMinute
            }
            rescheduleNotifications(settings)
        }
        .onChange(of: endTotalMinutes) { end in
            if startTotalMinutes > end {
                settings.startHour = settings.endHour
                settings.startMinute = settings.endMinute
            }
            rescheduleNotifications(settings)
        }
    }

    private var startTotalMinutes: Int { settings.startHour * 60 + settings.startMinute }
    private var endTotalMinutes: Int { settings.endHour * 60 + settings.endMinute }

    /// A row with a title and two menus, hour and minute.
    private func timePicker(_ title: String, hour: Binding<Int>, minute: Binding<Int>) -> some View {
        HStack {
            Text(title)
            Spacer()
            Picker(title, selection: hour) {
                ForEach(0...23, id: \.self) { number in Text(String(format: "%02d", number)).tag(number) }
            }
            .pickerStyle(.menu)
            .labelsHidden()
            Text(":")
            Picker(title, selection: minute) {
                ForEach(0...59, id: \.self) { number in Text(String(format: "%02d", number)).tag(number) }
            }
            .pickerStyle(.menu)
            .labelsHidden()
        }
    }

    private var leaveSection: some View {
        Section(t("leave_title")) {
            ForEach(settings.leaves, id: \.self) { leave in
                Text(leaveText(leave))
            }
            .onDelete { offsets in
                settings.leaves.remove(atOffsets: offsets)
                rescheduleNotifications(settings)
            }
            DatePicker(t("leave_from"), selection: $newLeaveFrom, displayedComponents: .date)
            DatePicker(t("leave_until"), selection: $newLeaveTo, displayedComponents: .date)
            Button(t("add_leave")) { addLeave() }
        }
    }

    private var languageSection: some View {
        Section(t("language")) {
            Picker(t("language"), selection: $settings.language) {
                Text(t("language_system")).tag("system")
                ForEach(localizer.languages, id: \.code) { language in
                    Text(language.name).tag(language.code)
                }
            }
            .onChange(of: settings.language) { _ in rescheduleNotifications(settings) }
            Button(t("language_add")) { showLanguageImporter = true }
        }
    }

    private func leaveText(_ leave: String) -> String {
        let range = leave.components(separatedBy: "|")
        return t("leave_range", ["from": range[0], "to": range[1]])
    }

    private func importLanguage(_ result: Result<URL, Error>) {
        guard case .success(let url) = result else { return }
        guard let language = importLanguageFile(from: url) else {
            showLanguageError = true
            return
        }
        settings.objectWillChange.send() // redraw, the file may have replaced a language with the same code
        settings.language = language.code
        rescheduleNotifications(settings)
    }

    private func addLeave() {
        let from = dayKeyFormatter.string(from: newLeaveFrom)
        let to = dayKeyFormatter.string(from: newLeaveTo)
        if to < from {
            showDateError = true
            return
        }
        settings.leaves = (settings.leaves + ["\(from)|\(to)"]).sorted()
        rescheduleNotifications(settings)
    }
}
