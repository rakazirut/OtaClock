import SwiftUI
import AVFoundation

struct ContentView: View {
    @StateObject private var clockManager = ClockManager()
    @ObservedObject private var alarmManager = AlarmManager.shared
    @State private var currentFrame = 0
    @State private var audioPlayer1: AVAudioPlayer?
    @State private var audioPlayer2: AVAudioPlayer?
    @State private var flashOn = false

    private let frameCount = 5
    private let frameWidth: CGFloat = 40
    private let frameHeight: CGFloat = 64
    private let scale: CGFloat = 2.0
    private let animationInterval: TimeInterval = 0.4

    private let timer = Timer.publish(every: 0.4, on: .main, in: .common).autoconnect()
    private let flashTimer = Timer.publish(every: 0.3, on: .main, in: .common).autoconnect()

    var body: some View {
        VStack(spacing: 0) {
            // Top row: bubble on left
            HStack {
                SpeechBubbleView(dateText: clockManager.dateText, timeText: clockManager.timeText, dayText: clockManager.dayText)
                    .contentShape(Rectangle())
                    .onTapGesture {
                        handleBubbleTap()
                    }
                Spacer()
            }

            // Bottom row: character on right
            HStack(alignment: .top) {
                Spacer()

                SpriteView(currentFrame: currentFrame, frameWidth: frameWidth, frameHeight: frameHeight, scale: scale)
                    .contentShape(Rectangle())
                    .onTapGesture {
                        handleSpriteTap()
                    }
            }
        }
        .padding(4)
        .opacity(alarmManager.isRinging && flashOn ? 0.4 : 0.6)
        .onReceive(timer) { _ in
            currentFrame = (currentFrame + 1) % frameCount
        }
        .onReceive(flashTimer) { _ in
            if alarmManager.isRinging {
                flashOn.toggle()
            } else {
                flashOn = false
            }
        }
        .onAppear {
            setupAudio()
        }
    }

    private func handleBubbleTap() {
        if alarmManager.isRinging {
            alarmManager.stopRinging()
        } else {
            NotificationCenter.default.post(name: .showAlarmPicker, object: nil)
        }
    }

    private func handleSpriteTap() {
        if alarmManager.isRinging {
            alarmManager.stopRinging()
        }
    }

    private func playSound1() {
        audioPlayer1?.currentTime = 0
        audioPlayer1?.play()
    }

    private func playSound2() {
        audioPlayer2?.currentTime = 0
        audioPlayer2?.play()
    }

    private func setupAudio() {
        if let url1 = Bundle.main.url(forResource: "sound1", withExtension: "mp3") {
            audioPlayer1 = try? AVAudioPlayer(contentsOf: url1)
            audioPlayer1?.prepareToPlay()
        }
        if let url2 = Bundle.main.url(forResource: "sound2", withExtension: "mp3") {
            audioPlayer2 = try? AVAudioPlayer(contentsOf: url2)
            audioPlayer2?.prepareToPlay()
        }
    }
}

struct SpriteView: View {
    let currentFrame: Int
    let frameWidth: CGFloat
    let frameHeight: CGFloat
    let scale: CGFloat

    var body: some View {
        let displayWidth = frameWidth * scale   // 80
        let displayHeight = frameHeight * scale // 128
        let sheetWidth = frameWidth * 5 * scale // 400

        GeometryReader { _ in
            Image("sprites")
                .resizable()
                .interpolation(.none)
                .frame(width: sheetWidth, height: displayHeight)
                .position(x: sheetWidth/2 - CGFloat(currentFrame) * displayWidth, y: displayHeight/2)
        }
        .frame(width: displayWidth, height: displayHeight)
        .clipped()
    }
}

struct SpeechBubbleView: View {
    let dateText: String
    let timeText: String
    let dayText: String

    var body: some View {
        ZStack {
            // Bubble background
            if let bubbleImage = NSImage(named: "bubble") {
                Image(nsImage: bubbleImage)
                    .resizable()
                    .frame(width: 116, height: 84)
            }

            // Clock text content
            VStack(spacing: 2) {
                HStack(spacing: 4) {
                    Text(dateText)
                        .font(.system(size: 13, weight: .medium, design: .rounded))
                        .foregroundColor(.black)

                    // Day badge
                    Text(dayText)
                        .font(.system(size: 9, weight: .bold, design: .rounded))
                        .foregroundColor(.white)
                        .padding(.horizontal, 4)
                        .padding(.vertical, 1)
                        .background(Color(red: 0.8, green: 0.267, blue: 0.267))
                        .cornerRadius(3)
                }

                Text(timeText)
                    .font(.system(size: 15, weight: .bold, design: .rounded))
                    .foregroundColor(.black)
            }
            .offset(x: -2, y: -15)
        }
        .frame(width: 116, height: 84)
    }
}

struct SoundButton: View {
    let label: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(label)
                .font(.system(size: 9, weight: .medium))
                .foregroundColor(.white)
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(Color.black.opacity(0.6))
                .cornerRadius(4)
        }
        .buttonStyle(.plain)
    }
}

class ClockManager: ObservableObject {
    @Published var dateText: String = ""
    @Published var timeText: String = ""
    @Published var dayText: String = ""

    private var timer: Timer?

    init() {
        updateTime()
        timer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            self?.updateTime()
        }
    }

    private func updateTime() {
        let now = Date()
        let calendar = Calendar.current

        // Date: "1/21"
        let month = calendar.component(.month, from: now)
        let day = calendar.component(.day, from: now)
        dateText = "\(month)/\(day)"

        // Day: "TUE"
        let dayFormatter = DateFormatter()
        dayFormatter.dateFormat = "EEE"
        dayText = dayFormatter.string(from: now).uppercased()

        // Time: "10:38PM"
        let timeFormatter = DateFormatter()
        timeFormatter.dateFormat = "h:mma"
        timeText = timeFormatter.string(from: now)
    }

    deinit {
        timer?.invalidate()
    }
}

#Preview {
    ContentView()
        .frame(width: 200, height: 220)
        .background(Color.gray.opacity(0.3))
}
