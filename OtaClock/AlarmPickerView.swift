import SwiftUI

enum RepeatPreset: String, CaseIterable {
    case once = "Once"
    case everyDay = "Every Day"
    case weekdays = "Weekdays"
    case weekends = "Weekends"
    case custom = "Custom"

    var days: Set<Int> {
        switch self {
        case .once: return []
        case .everyDay: return [1, 2, 3, 4, 5, 6, 7]
        case .weekdays: return [2, 3, 4, 5, 6]
        case .weekends: return [1, 7]
        case .custom: return []
        }
    }

    static func from(days: Set<Int>) -> RepeatPreset {
        switch days {
        case []: return .once
        case [1, 2, 3, 4, 5, 6, 7]: return .everyDay
        case [2, 3, 4, 5, 6]: return .weekdays
        case [1, 7]: return .weekends
        default: return .custom
        }
    }
}

struct AlarmPickerView: View {
    @ObservedObject var alarmManager: AlarmManager
    let editingAlarm: Alarm?

    @State private var selectedHour: Int = 12
    @State private var selectedMinute: Int = 0
    @State private var isAM: Bool = true
    @State private var selectedPreset: RepeatPreset = .once
    @State private var customDays: Set<Int> = []

    var isEditing: Bool { editingAlarm != nil }

    private let dayLabels = ["S", "M", "T", "W", "T", "F", "S"]
    private let dayValues = [1, 2, 3, 4, 5, 6, 7]  // Sun=1 ... Sat=7

    var body: some View {
        VStack(spacing: 12) {
            // Time picker
            HStack(spacing: 8) {
                Picker("Hour", selection: $selectedHour) {
                    ForEach(1...12, id: \.self) { hour in
                        Text("\(hour)").tag(hour)
                    }
                }
                .labelsHidden()
                .frame(width: 50)

                Text(":")
                    .font(.title2)

                Picker("Minute", selection: $selectedMinute) {
                    ForEach(0..<60, id: \.self) { minute in
                        Text(String(format: "%02d", minute)).tag(minute)
                    }
                }
                .labelsHidden()
                .frame(width: 50)

                Picker("AM/PM", selection: $isAM) {
                    Text("AM").tag(true)
                    Text("PM").tag(false)
                }
                .pickerStyle(.segmented)
                .frame(width: 70)
            }

            Divider()

            // Repeat preset picker
            VStack(alignment: .leading, spacing: 8) {
                Text("Repeat")
                    .font(.headline)

                Picker("Repeat", selection: $selectedPreset) {
                    ForEach(RepeatPreset.allCases, id: \.self) { preset in
                        Text(preset.rawValue).tag(preset)
                    }
                }
                .pickerStyle(.radioGroup)
                .onChange(of: selectedPreset) { newValue in
                    if newValue != .custom {
                        customDays = newValue.days
                    }
                }

                // Custom day selection
                if selectedPreset == .custom {
                    HStack(spacing: 4) {
                        ForEach(0..<7, id: \.self) { index in
                            DayToggleButton(
                                label: dayLabels[index],
                                isSelected: customDays.contains(dayValues[index]),
                                action: {
                                    if customDays.contains(dayValues[index]) {
                                        customDays.remove(dayValues[index])
                                    } else {
                                        customDays.insert(dayValues[index])
                                    }
                                }
                            )
                        }
                    }
                    .padding(.top, 4)
                }
            }

            Divider()

            // Action buttons
            HStack(spacing: 12) {
                if isEditing {
                    Button("Delete") {
                        if let alarm = editingAlarm {
                            alarmManager.deleteAlarm(id: alarm.id)
                        }
                        dismiss()
                    }
                    .buttonStyle(.bordered)
                    .foregroundColor(.red)
                }

                Button("Cancel") {
                    dismiss()
                }
                .buttonStyle(.bordered)

                Button(isEditing ? "Save" : "Add") {
                    let hour24 = convert12To24Hour(hour: selectedHour, isAM: isAM)
                    let repeatDays = selectedPreset == .custom ? customDays : selectedPreset.days

                    if let alarm = editingAlarm {
                        alarmManager.updateAlarm(id: alarm.id, hour: hour24, minute: selectedMinute, repeatDays: repeatDays)
                    } else {
                        alarmManager.addAlarm(hour: hour24, minute: selectedMinute, repeatDays: repeatDays)
                    }
                    dismiss()
                }
                .buttonStyle(.borderedProminent)
                .disabled(selectedPreset == .custom && customDays.isEmpty)
            }
        }
        .padding()
        .frame(width: 240)
        .onAppear {
            loadAlarm()
        }
    }

    private func convert12To24Hour(hour: Int, isAM: Bool) -> Int {
        if isAM {
            return hour == 12 ? 0 : hour
        } else {
            return hour == 12 ? 12 : hour + 12
        }
    }

    private func dismiss() {
        DispatchQueue.main.async {
            NotificationCenter.default.post(name: .dismissAlarmPicker, object: nil)
        }
    }

    private func loadAlarm() {
        if let alarm = editingAlarm {
            // Load time
            var hour = alarm.hour
            isAM = hour < 12
            if hour == 0 {
                hour = 12
            } else if hour > 12 {
                hour -= 12
            }
            selectedHour = hour
            selectedMinute = alarm.minute

            // Load repeat days
            selectedPreset = RepeatPreset.from(days: alarm.repeatDays)
            customDays = alarm.repeatDays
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
            selectedPreset = .once
            customDays = []
        }
    }
}

struct DayToggleButton: View {
    let label: String
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(label)
                .font(.system(size: 11, weight: .medium))
                .frame(width: 24, height: 24)
                .background(isSelected ? Color.accentColor : Color.gray.opacity(0.2))
                .foregroundColor(isSelected ? .white : .primary)
                .cornerRadius(12)
        }
        .buttonStyle(.plain)
    }
}
