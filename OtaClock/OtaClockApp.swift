import SwiftUI
import AppKit
import AVFoundation

extension Notification.Name {
    static let showAlarmPicker = Notification.Name("showAlarmPicker")
    static let dismissAlarmPicker = Notification.Name("dismissAlarmPicker")
}

class AlarmManager: ObservableObject {
    static let shared = AlarmManager()

    @Published var alarmTime: Date?
    @Published var isRinging = false

    private var alarmPlayer: AVAudioPlayer?
    private var checkTimer: Timer?
    private var lastTriggeredMinute: Int = -1

    private let alarmHourKey = "alarmHour"
    private let alarmMinuteKey = "alarmMinute"
    private let alarmEnabledKey = "alarmEnabled"

    init() {
        loadAlarm()
        startChecking()
    }

    func setAlarm(hour: Int, minute: Int) {
        let calendar = Calendar.current
        var components = calendar.dateComponents([.year, .month, .day], from: Date())
        components.hour = hour
        components.minute = minute
        components.second = 0

        if let date = calendar.date(from: components) {
            alarmTime = date
            UserDefaults.standard.set(hour, forKey: alarmHourKey)
            UserDefaults.standard.set(minute, forKey: alarmMinuteKey)
            UserDefaults.standard.set(true, forKey: alarmEnabledKey)
        }
    }

    func clearAlarm() {
        DispatchQueue.main.async {
            self.alarmTime = nil
            self.isRinging = false
            self.stopSound()
            UserDefaults.standard.set(false, forKey: self.alarmEnabledKey)
        }
    }

    func stopRinging() {
        DispatchQueue.main.async {
            self.isRinging = false
            self.stopSound()
        }
    }

    private func loadAlarm() {
        if UserDefaults.standard.bool(forKey: alarmEnabledKey) {
            let hour = UserDefaults.standard.integer(forKey: alarmHourKey)
            let minute = UserDefaults.standard.integer(forKey: alarmMinuteKey)
            setAlarm(hour: hour, minute: minute)
        }
    }

    private func startChecking() {
        checkTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            self?.checkAlarm()
        }
    }

    private func checkAlarm() {
        guard let alarmTime = alarmTime, !isRinging else { return }

        let calendar = Calendar.current
        let now = Date()

        let alarmHour = calendar.component(.hour, from: alarmTime)
        let alarmMinute = calendar.component(.minute, from: alarmTime)
        let currentHour = calendar.component(.hour, from: now)
        let currentMinute = calendar.component(.minute, from: now)

        // Create a unique identifier for this minute to prevent re-triggering
        let currentMinuteId = currentHour * 60 + currentMinute

        if alarmHour == currentHour && alarmMinute == currentMinute && lastTriggeredMinute != currentMinuteId {
            lastTriggeredMinute = currentMinuteId
            triggerAlarm()
        }

        // Reset the trigger lock when we're past the alarm minute
        if currentMinuteId != lastTriggeredMinute && lastTriggeredMinute != -1 {
            // Only reset if we've moved to a different minute
            let alarmMinuteId = alarmHour * 60 + alarmMinute
            if currentMinuteId != alarmMinuteId {
                lastTriggeredMinute = -1
            }
        }
    }

    private func triggerAlarm() {
        DispatchQueue.main.async {
            self.isRinging = true
            self.playSound()
        }
    }

    private func playSound() {
        guard let url = Bundle.main.url(forResource: "sound2", withExtension: "mp3") else { return }
        do {
            alarmPlayer = try AVAudioPlayer(contentsOf: url)
            alarmPlayer?.numberOfLoops = -1 // Loop indefinitely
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

class AppDelegate: NSObject, NSApplicationDelegate {
    var window: NSWindow!
    var alarmPickerWindow: NSWindow?
    var statusItem: NSStatusItem!
    let alarmManager = AlarmManager.shared

    func applicationDidFinishLaunching(_ notification: Notification) {
        setupMenuBarIcon()
        setupWindow()

        // Hide from dock
        NSApp.setActivationPolicy(.accessory)

        // Listen for show alarm picker notification
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(showAlarmPicker),
            name: .showAlarmPicker,
            object: nil
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(dismissAlarmPicker),
            name: .dismissAlarmPicker,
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

        let alarmStatusItem = NSMenuItem(title: "No Alarm Set", action: nil, keyEquivalent: "")
        alarmStatusItem.tag = 100  // Tag to identify this item
        menu.addItem(alarmStatusItem)

        menu.addItem(NSMenuItem.separator())
        menu.addItem(NSMenuItem(title: "Set Alarm...", action: #selector(showAlarmPicker), keyEquivalent: ""))
        menu.addItem(NSMenuItem(title: "Clear Alarm", action: #selector(clearAlarm), keyEquivalent: ""))
        menu.addItem(NSMenuItem(title: "Stop Alarm", action: #selector(stopAlarm), keyEquivalent: ""))
        menu.addItem(NSMenuItem.separator())
        menu.addItem(NSMenuItem(title: "Quit", action: #selector(quitApp), keyEquivalent: "q"))

        statusItem.menu = menu
    }

    @objc func showAlarmPicker() {
        if alarmPickerWindow == nil {
            alarmPickerWindow = NSWindow(
                contentRect: NSRect(x: 0, y: 0, width: 200, height: 150),
                styleMask: [.titled, .closable],
                backing: .buffered,
                defer: false
            )
            alarmPickerWindow?.title = "Set Alarm"
            alarmPickerWindow?.center()
            alarmPickerWindow?.level = .floating
            alarmPickerWindow?.isReleasedWhenClosed = false
        }
        // Recreate content view each time to get fresh state
        let pickerView = AlarmPickerView(alarmManager: alarmManager)
        alarmPickerWindow?.contentView = NSHostingView(rootView: pickerView)
        alarmPickerWindow?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    @objc func dismissAlarmPicker() {
        alarmPickerWindow?.orderOut(nil)
    }

    @objc func clearAlarm() {
        alarmManager.clearAlarm()
    }

    @objc func stopAlarm() {
        alarmManager.stopRinging()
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
        // Update alarm status display
        if let statusItem = menu.item(withTag: 100) {
            if let alarmTime = alarmManager.alarmTime {
                let formatter = DateFormatter()
                formatter.dateFormat = "h:mm a"
                let timeString = formatter.string(from: alarmTime)
                statusItem.title = "Alarm: \(timeString)"
            } else {
                statusItem.title = "No Alarm Set"
            }
        }

        // Update menu item states
        for item in menu.items {
            switch item.title {
            case "Clear Alarm":
                item.isEnabled = alarmManager.alarmTime != nil && !alarmManager.isRinging
            case "Stop Alarm":
                item.isEnabled = alarmManager.isRinging
            default:
                break
            }
        }
    }
}
