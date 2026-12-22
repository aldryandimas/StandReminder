import SwiftUI

struct ContentView: View {
    @ObservedObject var settings: Settings
    @State private var newLeaveFrom = Date()
    @State private var newLeaveTo = Date()
    @State private var showDateError = false

    var body: some View {
        NavigationView {
            Form {
                statusSection
                controlsSection
                workHoursSection
                leaveSection
            }
            .navigationTitle("Stand Reminder")
        }
        .navigationViewStyle(.stack)
        .alert("The end date is before the start date", isPresented: $showDateError) {
            Button("OK", role: .cancel) {}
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
                        Text("Next: no schedule")
                    } else {
                        Text("Next: \(slotText(slots[0]))")
                        if slots.count > 1 { Text("After that: \(slotText(slots[1]))") }
                    }
                    Text("Schedule: Monday-Friday, \(String(format: "%02d:05-%02d:15", settings.startHour, settings.endHour)) WIB (stand :05, sit :15)")
                        .font(.footnote)
                        .foregroundColor(.secondary)
                }
            }
        }
    }

    private var controlsSection: some View {
        Section {
            Toggle("Pause reminders", isOn: $settings.paused)
                .onChange(of: settings.paused) { _ in rescheduleNotifications(settings) }
            Button("Send test notification") { sendTestNotification() }
        }
    }

    private var workHoursSection: some View {
        Section("Work hours (stand :05, sit :15)") {
            Picker("Start", selection: $settings.startHour) {
                ForEach(0...23, id: \.self) { hour in Text(String(format: "%02d", hour)).tag(hour) }
            }
            Picker("End", selection: $settings.endHour) {
                ForEach(0...23, id: \.self) { hour in Text(String(format: "%02d", hour)).tag(hour) }
            }
            .onChange(of: settings.startHour) { start in
                if settings.endHour < start { settings.endHour = start }
                rescheduleNotifications(settings)
            }
            .onChange(of: settings.endHour) { end in
                if settings.startHour > end { settings.startHour = end }
                rescheduleNotifications(settings)
            }
        }
    }

    private var leaveSection: some View {
        Section("Leave / holidays") {
            ForEach(settings.leaves, id: \.self) { leave in
                Text(leave.replacingOccurrences(of: "|", with: " to "))
            }
            .onDelete { offsets in
                settings.leaves.remove(atOffsets: offsets)
                rescheduleNotifications(settings)
            }
            DatePicker("Leave from", selection: $newLeaveFrom, displayedComponents: .date)
            DatePicker("Until", selection: $newLeaveTo, displayedComponents: .date)
            Button("Add leave / holiday") { addLeave() }
        }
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
