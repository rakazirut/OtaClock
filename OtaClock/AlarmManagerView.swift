import SwiftUI

struct AlarmManagerView: View {
    @ObservedObject var alarmManager: AlarmManager

    var body: some View {
        VStack(spacing: 0) {
            if alarmManager.alarms.isEmpty {
                Spacer()
                Text("No alarms set")
                    .foregroundColor(.secondary)
                Spacer()
            } else {
                List {
                    ForEach(alarmManager.alarms) { alarm in
                        AlarmRow(alarm: alarm, alarmManager: alarmManager)
                    }
                    .onDelete(perform: deleteAlarms)
                }
                .listStyle(.plain)
            }

            Divider()

            HStack {
                Button("Add Alarm") {
                    NotificationCenter.default.post(name: .showAlarmPicker, object: nil)
                    dismiss()
                }
                .disabled(!alarmManager.canAddAlarm)

                Spacer()

                Button("Done") {
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
            }
            .padding()
        }
        .frame(minWidth: 250, minHeight: 200)
    }

    private func deleteAlarms(at offsets: IndexSet) {
        for index in offsets {
            let alarm = alarmManager.alarms[index]
            alarmManager.deleteAlarm(id: alarm.id)
        }
    }

    private func dismiss() {
        NotificationCenter.default.post(name: .dismissAlarmManager, object: nil)
    }
}

struct AlarmRow: View {
    let alarm: Alarm
    @ObservedObject var alarmManager: AlarmManager

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(alarm.timeString)
                    .font(.system(size: 16, weight: .medium))
                    .foregroundColor(alarm.isEnabled ? .primary : .secondary)

                Text(alarm.scheduleString)
                    .font(.system(size: 12))
                    .foregroundColor(.secondary)
            }

            Spacer()

            Toggle("", isOn: Binding(
                get: { alarm.isEnabled },
                set: { _ in alarmManager.toggleAlarm(id: alarm.id) }
            ))
            .toggleStyle(.switch)
            .labelsHidden()

            Button(action: {
                NotificationCenter.default.post(name: .showAlarmPickerForEdit, object: alarm)
            }) {
                Image(systemName: "pencil")
                    .foregroundColor(.secondary)
            }
            .buttonStyle(.plain)
        }
        .padding(.vertical, 4)
    }
}
