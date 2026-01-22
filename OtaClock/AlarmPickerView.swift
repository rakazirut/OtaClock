import SwiftUI

struct AlarmPickerView: View {
    @ObservedObject var alarmManager: AlarmManager

    @State private var selectedHour: Int = 12
    @State private var selectedMinute: Int = 0
    @State private var isAM: Bool = true

    var body: some View {
        VStack(spacing: 16) {
            HStack(spacing: 8) {
                // Hour picker
                Picker("Hour", selection: $selectedHour) {
                    ForEach(1...12, id: \.self) { hour in
                        Text("\(hour)").tag(hour)
                    }
                }
                .labelsHidden()
                .frame(width: 50)

                Text(":")
                    .font(.title2)

                // Minute picker
                Picker("Minute", selection: $selectedMinute) {
                    ForEach(0..<60, id: \.self) { minute in
                        Text(String(format: "%02d", minute)).tag(minute)
                    }
                }
                .labelsHidden()
                .frame(width: 50)

                // AM/PM picker
                Picker("AM/PM", selection: $isAM) {
                    Text("AM").tag(true)
                    Text("PM").tag(false)
                }
                .pickerStyle(.segmented)
                .frame(width: 70)
            }

            HStack(spacing: 12) {
                if alarmManager.alarmTime != nil {
                    Button("Clear") {
                        alarmManager.clearAlarm()
                        dismiss()
                    }
                    .buttonStyle(.bordered)
                }

                Button("Cancel") {
                    dismiss()
                }
                .buttonStyle(.bordered)

                Button("Set") {
                    var hour24 = selectedHour
                    if !isAM && selectedHour != 12 {
                        hour24 += 12
                    } else if isAM && selectedHour == 12 {
                        hour24 = 0
                    }
                    alarmManager.setAlarm(hour: hour24, minute: selectedMinute)
                    dismiss()
                }
                .buttonStyle(.borderedProminent)
            }
        }
        .padding()
        .onAppear {
            loadCurrentAlarm()
        }
    }

    private func dismiss() {
        DispatchQueue.main.async {
            NotificationCenter.default.post(name: .dismissAlarmPicker, object: nil)
        }
    }

    private func loadCurrentAlarm() {
        if let alarmTime = alarmManager.alarmTime {
            let calendar = Calendar.current
            var hour = calendar.component(.hour, from: alarmTime)
            let minute = calendar.component(.minute, from: alarmTime)

            isAM = hour < 12
            if hour == 0 {
                hour = 12
            } else if hour > 12 {
                hour -= 12
            }

            selectedHour = hour
            selectedMinute = minute
        } else {
            // Default to current time
            let calendar = Calendar.current
            let now = Date()
            var hour = calendar.component(.hour, from: now)
            let minute = calendar.component(.minute, from: now)

            isAM = hour < 12
            if hour == 0 {
                hour = 12
            } else if hour > 12 {
                hour -= 12
            }

            selectedHour = hour
            selectedMinute = minute
        }
    }
}
