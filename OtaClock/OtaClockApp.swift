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

    private init() {
        let saved = UserDefaults.standard.double(forKey: "widgetOpacity")
        self.widgetOpacity = saved > 0 ? saved : 0.6  // Default to 0.6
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
    var statusItem: NSStatusItem!
    let alarmManager = AlarmManager.shared
    var editingAlarm: Alarm?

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
    func menuNeedsUpdate(_ menu: NSMenu) {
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
