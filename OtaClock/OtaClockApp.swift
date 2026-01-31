import SwiftUI
import AppKit
import AVFoundation

extension Notification.Name {
    static let showAlarmPicker = Notification.Name("showAlarmPicker")
    static let showAlarmPickerForEdit = Notification.Name("showAlarmPickerForEdit")
    static let showAlarmManager = Notification.Name("showAlarmManager")
    static let dismissAlarmPicker = Notification.Name("dismissAlarmPicker")
    static let dismissAlarmManager = Notification.Name("dismissAlarmManager")
}

class SettingsManager: ObservableObject {
    static let shared = SettingsManager()

    @Published var widgetOpacity: Double {
        didSet {
            UserDefaults.standard.set(widgetOpacity, forKey: "widgetOpacity")
        }
    }

    @Published var pomodoroWorkMinutes: Int {
        didSet {
            UserDefaults.standard.set(pomodoroWorkMinutes, forKey: "pomodoroWorkMinutes")
        }
    }

    @Published var pomodoroShortBreakMinutes: Int {
        didSet {
            UserDefaults.standard.set(pomodoroShortBreakMinutes, forKey: "pomodoroShortBreakMinutes")
        }
    }

    @Published var pomodoroLongBreakMinutes: Int {
        didSet {
            UserDefaults.standard.set(pomodoroLongBreakMinutes, forKey: "pomodoroLongBreakMinutes")
        }
    }

    private init() {
        let savedOpacity = UserDefaults.standard.double(forKey: "widgetOpacity")
        self.widgetOpacity = savedOpacity > 0 ? savedOpacity : 0.6

        let savedWork = UserDefaults.standard.integer(forKey: "pomodoroWorkMinutes")
        self.pomodoroWorkMinutes = savedWork > 0 ? savedWork : 25

        let savedShort = UserDefaults.standard.integer(forKey: "pomodoroShortBreakMinutes")
        self.pomodoroShortBreakMinutes = savedShort > 0 ? savedShort : 5

        let savedLong = UserDefaults.standard.integer(forKey: "pomodoroLongBreakMinutes")
        self.pomodoroLongBreakMinutes = savedLong > 0 ? savedLong : 15
    }
}

class PomodoroManager: ObservableObject {
    static let shared = PomodoroManager()

    enum State: String {
        case idle = "Idle"
        case working = "Working"
        case paused = "Paused"
        case onBreak = "Break"
        case onLongBreak = "Long Break"
    }

    @Published var state: State = .idle
    @Published var timeRemaining: Int = 0  // seconds
    @Published var completedPomodoros: Int = 0
    @Published var isFlashing: Bool = false

    private let settings = SettingsManager.shared
    var pomosUntilLongBreak: Int = 4

    // Durations from settings (in seconds)
    var workDuration: Int { settings.pomodoroWorkMinutes * 60 }
    var shortBreakDuration: Int { settings.pomodoroShortBreakMinutes * 60 }
    var longBreakDuration: Int { settings.pomodoroLongBreakMinutes * 60 }

    private var timer: Timer?
    private var audioPlayer: AVAudioPlayer?
    private var stateBeforePause: State = .idle

    var timeRemainingFormatted: String {
        let minutes = timeRemaining / 60
        let seconds = timeRemaining % 60
        return String(format: "%d:%02d", minutes, seconds)
    }

    var statusText: String {
        switch state {
        case .idle:
            return "Pomodoro: Idle"
        case .working:
            return "Working: \(timeRemainingFormatted)"
        case .paused:
            return "Paused: \(timeRemainingFormatted)"
        case .onBreak:
            return "Break: \(timeRemainingFormatted)"
        case .onLongBreak:
            return "Long Break: \(timeRemainingFormatted)"
        }
    }

    var isRunning: Bool {
        state == .working || state == .onBreak || state == .onLongBreak
    }

    var isActive: Bool {
        state != .idle
    }

    func start() {
        if state == .paused {
            resume()
            return
        }
        state = .working
        timeRemaining = workDuration
        startTimer()
    }

    func pause() {
        guard isRunning else { return }
        stateBeforePause = state
        state = .paused
        timer?.invalidate()
        timer = nil
    }

    func resume() {
        guard state == .paused else { return }
        state = stateBeforePause
        startTimer()
    }

    func skip() {
        timer?.invalidate()
        timer = nil

        switch state {
        case .working, .paused:
            // Skipping work counts as completing it
            completedPomodoros += 1
            startBreak()
        case .onBreak, .onLongBreak:
            startWork()
        case .idle:
            start()
        }
    }

    func reset() {
        timer?.invalidate()
        timer = nil
        state = .idle
        timeRemaining = 0
        completedPomodoros = 0
    }

    private func startTimer() {
        timer?.invalidate()
        timer = Timer(timeInterval: 1.0, repeats: true) { [weak self] _ in
            self?.tick()
        }
        // Add to .common mode so timer runs even when menu is open
        RunLoop.main.add(timer!, forMode: .common)
    }

    private func tick() {
        guard timeRemaining > 0 else { return }
        timeRemaining -= 1

        if timeRemaining == 0 {
            timerCompleted()
        }
    }

    private func timerCompleted() {
        timer?.invalidate()
        timer = nil
        playCompletionSound()
        flashBriefly()

        switch state {
        case .working:
            completedPomodoros += 1
            startBreak()
        case .onBreak, .onLongBreak:
            startWork()
        default:
            break
        }
    }

    private func startBreak() {
        if completedPomodoros > 0 && completedPomodoros % pomosUntilLongBreak == 0 {
            state = .onLongBreak
            timeRemaining = longBreakDuration
        } else {
            state = .onBreak
            timeRemaining = shortBreakDuration
        }
        startTimer()
    }

    private func startWork() {
        state = .working
        timeRemaining = workDuration
        startTimer()
    }

    private func playCompletionSound() {
        guard let url = Bundle.main.url(forResource: "sound1", withExtension: "mp3") else { return }
        do {
            audioPlayer = try AVAudioPlayer(contentsOf: url)
            audioPlayer?.numberOfLoops = 0  // Play once
            audioPlayer?.play()
        } catch {
            print("Failed to play completion sound: \(error)")
        }
    }

    private func flashBriefly() {
        isFlashing = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [weak self] in
            self?.isFlashing = false
        }
    }
}

struct Alarm: Identifiable, Codable, Equatable {
    let id: UUID
    var hour: Int
    var minute: Int
    var isEnabled: Bool
    var repeatDays: Set<Int>  // 1=Sun, 2=Mon, ... 7=Sat (Calendar weekday). Empty = Once

    init(id: UUID = UUID(), hour: Int, minute: Int, isEnabled: Bool = true, repeatDays: Set<Int> = []) {
        self.id = id
        self.hour = hour
        self.minute = minute
        self.isEnabled = isEnabled
        self.repeatDays = repeatDays
    }

    var timeString: String {
        let h = hour % 12 == 0 ? 12 : hour % 12
        let ampm = hour < 12 ? "AM" : "PM"
        return String(format: "%d:%02d %@", h, minute, ampm)
    }

    var scheduleString: String {
        if repeatDays.isEmpty {
            return "Once"
        }
        let weekdays: Set<Int> = [2, 3, 4, 5, 6]  // Mon-Fri
        let weekends: Set<Int> = [1, 7]           // Sun, Sat
        let everyDay: Set<Int> = [1, 2, 3, 4, 5, 6, 7]

        if repeatDays == everyDay {
            return "Every Day"
        } else if repeatDays == weekdays {
            return "Weekdays"
        } else if repeatDays == weekends {
            return "Weekends"
        } else {
            let dayNames = ["", "Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"]
            let sorted = repeatDays.sorted()
            return sorted.map { dayNames[$0] }.joined(separator: ", ")
        }
    }
}

class AlarmManager: ObservableObject {
    static let shared = AlarmManager()
    static let maxAlarms = 5

    @Published var alarms: [Alarm] = []
    @Published var isRinging = false

    private var alarmPlayer: AVAudioPlayer?
    private var checkTimer: Timer?
    private var autoStopTimer: Timer?
    private var lastTriggeredIds: Set<UUID> = []
    private var lastCheckedMinute: Int = -1

    private let autoStopSeconds: TimeInterval = 300  // 5 minutes

    private let alarmsKey = "alarms"

    init() {
        loadAlarms()
        startChecking()
    }

    var canAddAlarm: Bool {
        alarms.count < AlarmManager.maxAlarms
    }

    func addAlarm(hour: Int, minute: Int, repeatDays: Set<Int> = []) {
        guard canAddAlarm else { return }
        let alarm = Alarm(hour: hour, minute: minute, repeatDays: repeatDays)
        alarms.append(alarm)
        alarms.sort { ($0.hour * 60 + $0.minute) < ($1.hour * 60 + $1.minute) }
        saveAlarms()
    }

    func updateAlarm(id: UUID, hour: Int, minute: Int, repeatDays: Set<Int>) {
        if let index = alarms.firstIndex(where: { $0.id == id }) {
            alarms[index].hour = hour
            alarms[index].minute = minute
            alarms[index].repeatDays = repeatDays
            alarms.sort { ($0.hour * 60 + $0.minute) < ($1.hour * 60 + $1.minute) }
            saveAlarms()
        }
    }

    func deleteAlarm(id: UUID) {
        alarms.removeAll { $0.id == id }
        lastTriggeredIds.remove(id)
        saveAlarms()
    }

    func toggleAlarm(id: UUID) {
        if let index = alarms.firstIndex(where: { $0.id == id }) {
            alarms[index].isEnabled.toggle()
            saveAlarms()
        }
    }

    func stopRinging() {
        DispatchQueue.main.async {
            self.autoStopTimer?.invalidate()
            self.autoStopTimer = nil
            self.isRinging = false
            self.stopSound()
        }
    }

    private func loadAlarms() {
        if let data = UserDefaults.standard.data(forKey: alarmsKey),
           let decoded = try? JSONDecoder().decode([Alarm].self, from: data) {
            alarms = decoded
        }
    }

    private func saveAlarms() {
        if let encoded = try? JSONEncoder().encode(alarms) {
            UserDefaults.standard.set(encoded, forKey: alarmsKey)
        }
    }

    private func startChecking() {
        checkTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            self?.checkAlarms()
        }
    }

    private func checkAlarms() {
        guard !isRinging else { return }

        let calendar = Calendar.current
        let now = Date()
        let currentHour = calendar.component(.hour, from: now)
        let currentMinute = calendar.component(.minute, from: now)
        let currentWeekday = calendar.component(.weekday, from: now)  // 1=Sun...7=Sat
        let currentMinuteId = currentHour * 60 + currentMinute

        // Reset triggered IDs when minute changes
        if currentMinuteId != lastCheckedMinute {
            lastTriggeredIds.removeAll()
            lastCheckedMinute = currentMinuteId
        }

        for alarm in alarms where alarm.isEnabled {
            // Check if today matches the alarm's schedule
            let matchesDay = alarm.repeatDays.isEmpty || alarm.repeatDays.contains(currentWeekday)

            if matchesDay && alarm.hour == currentHour && alarm.minute == currentMinute && !lastTriggeredIds.contains(alarm.id) {
                lastTriggeredIds.insert(alarm.id)
                let alarmId = alarm.id
                let isOnce = alarm.repeatDays.isEmpty
                triggerAlarm()

                // Auto-delete "Once" alarms after trigger
                if isOnce {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in
                        self?.deleteAlarm(id: alarmId)
                    }
                }
                break // Only trigger once even if multiple alarms match
            }
        }
    }

    private func triggerAlarm() {
        DispatchQueue.main.async {
            self.isRinging = true
            self.playSound()
            self.startAutoStopTimer()
        }
    }

    private func startAutoStopTimer() {
        autoStopTimer?.invalidate()
        autoStopTimer = Timer.scheduledTimer(withTimeInterval: autoStopSeconds, repeats: false) { [weak self] _ in
            self?.stopRinging()
        }
    }

    private func playSound() {
        guard let url = Bundle.main.url(forResource: "sound2", withExtension: "mp3") else { return }
        do {
            alarmPlayer = try AVAudioPlayer(contentsOf: url)
            alarmPlayer?.numberOfLoops = -1
            alarmPlayer?.play()
        } catch {
            print("Failed to play alarm sound: \(error)")
        }
    }

    private func stopSound() {
        alarmPlayer?.stop()
        alarmPlayer = nil
    }
}

@main
struct OtaClockApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate

    var body: some Scene {
        Settings {
            EmptyView()
        }
    }
}

struct PomodoroSettingsView: View {
    private let settings = SettingsManager.shared

    @State private var workMinutes: Int = 25
    @State private var shortBreakMinutes: Int = 5
    @State private var longBreakMinutes: Int = 15

    var body: some View {
        VStack(spacing: 16) {
            Form {
                Section {
                    Stepper(value: $workMinutes, in: 1...120) {
                        HStack {
                            Text("Work Duration")
                            Spacer()
                            Text("\(workMinutes) min")
                                .foregroundColor(.secondary)
                        }
                    }

                    Stepper(value: $shortBreakMinutes, in: 1...60) {
                        HStack {
                            Text("Short Break")
                            Spacer()
                            Text("\(shortBreakMinutes) min")
                                .foregroundColor(.secondary)
                        }
                    }

                    Stepper(value: $longBreakMinutes, in: 1...60) {
                        HStack {
                            Text("Long Break")
                            Spacer()
                            Text("\(longBreakMinutes) min")
                                .foregroundColor(.secondary)
                        }
                    }
                } header: {
                    Text("Durations")
                } footer: {
                    Text("Long break occurs after every 4 work sessions")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }

                Section {
                    HStack {
                        Button("Classic (25/5/15)") {
                            workMinutes = 25
                            shortBreakMinutes = 5
                            longBreakMinutes = 15
                        }
                        .buttonStyle(.bordered)

                        Button("Long (40/10/20)") {
                            workMinutes = 40
                            shortBreakMinutes = 10
                            longBreakMinutes = 20
                        }
                        .buttonStyle(.bordered)
                    }
                } header: {
                    Text("Presets")
                }
            }
            .formStyle(.grouped)

            HStack(spacing: 12) {
                Button("Cancel") {
                    dismiss()
                }
                .buttonStyle(.bordered)

                Button("Save") {
                    settings.pomodoroWorkMinutes = workMinutes
                    settings.pomodoroShortBreakMinutes = shortBreakMinutes
                    settings.pomodoroLongBreakMinutes = longBreakMinutes
                    dismiss()
                }
                .buttonStyle(.borderedProminent)
            }
        }
        .padding()
        .frame(width: 280, height: 280)
        .onAppear {
            workMinutes = settings.pomodoroWorkMinutes
            shortBreakMinutes = settings.pomodoroShortBreakMinutes
            longBreakMinutes = settings.pomodoroLongBreakMinutes
        }
    }

    private func dismiss() {
        NSApp.keyWindow?.close()
    }
}

class OpacitySliderView: NSView {
    private let slider: NSSlider
    private let label: NSTextField
    private let settings = SettingsManager.shared

    override init(frame frameRect: NSRect) {
        label = NSTextField(labelWithString: "Opacity")
        label.font = NSFont.systemFont(ofSize: 13)
        label.frame = NSRect(x: 16, y: 5, width: 55, height: 20)

        slider = NSSlider(value: settings.widgetOpacity, minValue: 0.2, maxValue: 1.0, target: nil, action: nil)
        slider.frame = NSRect(x: 75, y: 5, width: 110, height: 20)
        slider.isContinuous = true

        super.init(frame: frameRect)

        slider.target = self
        slider.action = #selector(sliderChanged(_:))

        addSubview(label)
        addSubview(slider)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    @objc private func sliderChanged(_ sender: NSSlider) {
        settings.widgetOpacity = sender.doubleValue
    }
}

class AppDelegate: NSObject, NSApplicationDelegate {
    var window: NSWindow!
    var alarmPickerWindow: NSWindow?
    var alarmManagerWindow: NSWindow?
    var pomodoroSettingsWindow: NSWindow?
    var statusItem: NSStatusItem!
    let alarmManager = AlarmManager.shared
    let pomodoroManager = PomodoroManager.shared
    var editingAlarm: Alarm?
    var menuUpdateTimer: Timer?

    func applicationDidFinishLaunching(_ notification: Notification) {
        setupMenuBarIcon()
        setupWindow()

        // Hide from dock
        NSApp.setActivationPolicy(.accessory)

        // Listen for alarm picker notifications
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(showAlarmPicker),
            name: .showAlarmPicker,
            object: nil
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(showAlarmPickerForEdit(_:)),
            name: .showAlarmPickerForEdit,
            object: nil
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(dismissAlarmPicker),
            name: .dismissAlarmPicker,
            object: nil
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(showAlarmManagerView),
            name: .showAlarmManager,
            object: nil
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(dismissAlarmManager),
            name: .dismissAlarmManager,
            object: nil
        )
    }

    func setupMenuBarIcon() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)

        if let button = statusItem.button {
            button.image = NSImage(systemSymbolName: "clock.fill", accessibilityDescription: "OtaClock")
        }

        let menu = NSMenu()
        menu.delegate = self
        menu.addItem(NSMenuItem(title: "OtaClock", action: nil, keyEquivalent: ""))
        menu.addItem(NSMenuItem.separator())

        // Pomodoro section
        let pomoStatus = NSMenuItem(title: "Pomodoro: Idle", action: nil, keyEquivalent: "")
        pomoStatus.tag = 300
        menu.addItem(pomoStatus)

        let pomoStartPause = NSMenuItem(title: "  Start", action: #selector(pomoStartPause), keyEquivalent: "")
        pomoStartPause.tag = 301
        menu.addItem(pomoStartPause)

        let pomoSkip = NSMenuItem(title: "  Skip", action: #selector(pomoSkip), keyEquivalent: "")
        pomoSkip.tag = 302
        menu.addItem(pomoSkip)

        let pomoReset = NSMenuItem(title: "  Reset", action: #selector(pomoReset), keyEquivalent: "")
        pomoReset.tag = 303
        menu.addItem(pomoReset)

        let pomoSettings = NSMenuItem(title: "  Settings...", action: #selector(showPomodoroSettings), keyEquivalent: "")
        pomoSettings.tag = 304
        menu.addItem(pomoSettings)

        menu.addItem(NSMenuItem.separator())

        // Alarms section header
        let alarmsHeader = NSMenuItem(title: "Alarms:", action: nil, keyEquivalent: "")
        alarmsHeader.tag = 100
        menu.addItem(alarmsHeader)

        // Placeholder for alarm items (will be populated dynamically)
        // Tags 101-105 reserved for alarm items

        menu.addItem(NSMenuItem.separator())

        let addAlarmItem = NSMenuItem(title: "Add Alarm...", action: #selector(showAlarmPicker), keyEquivalent: "")
        addAlarmItem.tag = 200
        menu.addItem(addAlarmItem)

        let stopAlarmItem = NSMenuItem(title: "Stop Alarm", action: #selector(stopAlarm), keyEquivalent: "")
        stopAlarmItem.tag = 201
        menu.addItem(stopAlarmItem)

        menu.addItem(NSMenuItem.separator())

        // Opacity slider
        let opacityItem = NSMenuItem()
        let opacityView = OpacitySliderView(frame: NSRect(x: 0, y: 0, width: 200, height: 30))
        opacityItem.view = opacityView
        menu.addItem(opacityItem)

        menu.addItem(NSMenuItem.separator())
        menu.addItem(NSMenuItem(title: "Quit", action: #selector(quitApp), keyEquivalent: "q"))

        statusItem.menu = menu
    }

    @objc func showAlarmPicker() {
        editingAlarm = nil
        presentAlarmPicker(title: "Add Alarm", alarm: nil)
    }

    @objc func showAlarmPickerForEdit(_ notification: Notification) {
        guard let alarm = notification.object as? Alarm else { return }
        editingAlarm = alarm
        presentAlarmPicker(title: "Edit Alarm", alarm: alarm)
    }

    private func presentAlarmPicker(title: String, alarm: Alarm?) {
        if alarmPickerWindow == nil {
            alarmPickerWindow = NSWindow(
                contentRect: NSRect(x: 0, y: 0, width: 220, height: 180),
                styleMask: [.titled, .closable],
                backing: .buffered,
                defer: false
            )
            alarmPickerWindow?.center()
            alarmPickerWindow?.level = .floating
            alarmPickerWindow?.isReleasedWhenClosed = false
        }
        alarmPickerWindow?.title = title
        let pickerView = AlarmPickerView(alarmManager: alarmManager, editingAlarm: alarm)
        alarmPickerWindow?.contentView = NSHostingView(rootView: pickerView)
        alarmPickerWindow?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    @objc func dismissAlarmPicker() {
        alarmPickerWindow?.orderOut(nil)
        editingAlarm = nil
    }

    @objc func showAlarmManagerView() {
        if alarmManagerWindow == nil {
            alarmManagerWindow = NSWindow(
                contentRect: NSRect(x: 0, y: 0, width: 250, height: 300),
                styleMask: [.titled, .closable],
                backing: .buffered,
                defer: false
            )
            alarmManagerWindow?.title = "Alarms"
            alarmManagerWindow?.center()
            alarmManagerWindow?.level = .floating
            alarmManagerWindow?.isReleasedWhenClosed = false
        }
        let managerView = AlarmManagerView(alarmManager: alarmManager)
        alarmManagerWindow?.contentView = NSHostingView(rootView: managerView)
        alarmManagerWindow?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    @objc func dismissAlarmManager() {
        alarmManagerWindow?.orderOut(nil)
    }

    @objc func stopAlarm() {
        alarmManager.stopRinging()
    }

    @objc func pomoStartPause() {
        if pomodoroManager.state == .paused {
            pomodoroManager.resume()
        } else if pomodoroManager.isRunning {
            pomodoroManager.pause()
        } else {
            pomodoroManager.start()
        }
    }

    @objc func pomoSkip() {
        pomodoroManager.skip()
    }

    @objc func pomoReset() {
        pomodoroManager.reset()
    }

    @objc func showPomodoroSettings() {
        if pomodoroSettingsWindow == nil {
            pomodoroSettingsWindow = NSWindow(
                contentRect: NSRect(x: 0, y: 0, width: 280, height: 280),
                styleMask: [.titled, .closable],
                backing: .buffered,
                defer: false
            )
            pomodoroSettingsWindow?.title = "Pomodoro Settings"
            pomodoroSettingsWindow?.center()
            pomodoroSettingsWindow?.level = .floating
            pomodoroSettingsWindow?.isReleasedWhenClosed = false
        }
        let settingsView = PomodoroSettingsView()
        pomodoroSettingsWindow?.contentView = NSHostingView(rootView: settingsView)
        pomodoroSettingsWindow?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    @objc func editAlarm(_ sender: NSMenuItem) {
        guard let alarm = sender.representedObject as? Alarm else { return }
        NotificationCenter.default.post(name: .showAlarmPickerForEdit, object: alarm)
    }

    func setupWindow() {
        let contentView = ContentView()

        window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 200, height: 220),
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )

        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = false
        window.level = .floating
        window.collectionBehavior = [.canJoinAllSpaces, .stationary]
        window.isMovableByWindowBackground = true

        window.contentView = NSHostingView(rootView: contentView)

        // Position in top-right area of screen
        if let screen = NSScreen.main {
            let screenRect = screen.visibleFrame
            let x = screenRect.maxX - 240
            let y = screenRect.maxY - 240
            window.setFrameOrigin(NSPoint(x: x, y: y))
        }

        window.makeKeyAndOrderFront(nil)
    }

    @objc func quitApp() {
        NSApp.terminate(nil)
    }
}

extension AppDelegate: NSMenuDelegate {
    func menuWillOpen(_ menu: NSMenu) {
        // Start timer to update pomodoro display while menu is open
        menuUpdateTimer?.invalidate()
        menuUpdateTimer = Timer(timeInterval: 1.0, repeats: true) { [weak self] _ in
            self?.updatePomodoroMenuItems()
        }
        RunLoop.main.add(menuUpdateTimer!, forMode: .common)
    }

    func menuDidClose(_ menu: NSMenu) {
        menuUpdateTimer?.invalidate()
        menuUpdateTimer = nil
    }

    private func updatePomodoroMenuItems() {
        guard let menu = statusItem.menu else { return }
        if let pomoStatus = menu.item(withTag: 300) {
            pomoStatus.title = pomodoroManager.statusText
        }
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        // Update Pomodoro status
        if let pomoStatus = menu.item(withTag: 300) {
            pomoStatus.title = pomodoroManager.statusText
        }

        // Update Start/Pause button
        if let pomoStartPause = menu.item(withTag: 301) {
            if pomodoroManager.isRunning {
                pomoStartPause.title = "  Pause"
            } else if pomodoroManager.state == .paused {
                pomoStartPause.title = "  Resume"
            } else {
                pomoStartPause.title = "  Start"
            }
        }

        // Update Skip/Reset enabled state
        if let pomoSkip = menu.item(withTag: 302) {
            pomoSkip.isEnabled = pomodoroManager.isActive
        }
        if let pomoReset = menu.item(withTag: 303) {
            pomoReset.isEnabled = pomodoroManager.isActive
        }

        // Remove existing alarm items (tags 101-105)
        for tag in 101...105 {
            if let item = menu.item(withTag: tag) {
                menu.removeItem(item)
            }
        }

        // Find the header item to insert after
        guard let headerItem = menu.item(withTag: 100),
              let headerIndex = menu.items.firstIndex(of: headerItem) else { return }

        // Update header based on alarm count
        if alarmManager.alarms.isEmpty {
            headerItem.title = "No Alarms Set"
        } else {
            headerItem.title = "Alarms:"
        }

        // Add alarm items after header
        for (index, alarm) in alarmManager.alarms.enumerated() {
            let statusIcon = alarm.isEnabled ? "●" : "○"
            let title = "  \(statusIcon) \(alarm.timeString) (\(alarm.scheduleString))"
            let item = NSMenuItem(title: title, action: #selector(editAlarm(_:)), keyEquivalent: "")
            item.tag = 101 + index
            item.representedObject = alarm
            item.target = self
            menu.insertItem(item, at: headerIndex + 1 + index)
        }

        // Update Add Alarm state
        if let addItem = menu.item(withTag: 200) {
            addItem.isEnabled = alarmManager.canAddAlarm
            addItem.title = alarmManager.canAddAlarm ? "Add Alarm..." : "Add Alarm... (max 5)"
        }

        // Update Stop Alarm state
        if let stopItem = menu.item(withTag: 201) {
            stopItem.isEnabled = alarmManager.isRinging
        }
    }
}
