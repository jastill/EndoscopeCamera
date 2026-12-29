import SwiftUI

/// Runs the connection, turns its data into images and publishes them for the UI.
@MainActor
final class CameraModel: ObservableObject {
    @Published private(set) var state: ConnectionState = .searching
    @Published private(set) var image: CGImage?
    @Published private(set) var framesPerSecond = 0.0
    @Published private(set) var log: [String] = []
    /// Goes up when the button on the camera's cable is pressed.
    @Published private(set) var buttonPresses = 0

    @AppStorage("quarterTurns") var quarterTurns = 0
    @AppStorage("mirrored") var mirrored = false

    private let connection: CameraConnection
    private let decoder = Decoder()
    private var running = false
    private var frameTimes: [Date] = []
    private var speedLogTime: Date?
    private var lastButtonPress = Date.distantPast

    init() {
        #if DEBUG
        let demo = ProcessInfo.processInfo.arguments.contains("-demo")
        #else
        let demo = false
        #endif
        #if os(macOS)
        var connection: CameraConnection = USBConnection()
        #else
        var connection: CameraConnection = AccessoryConnection()
        #endif
        #if DEBUG
        if demo { connection = DemoConnection() }
        #endif
        _ = demo
        self.connection = connection

        #if DEBUG
        setvbuf(stdout, nil, _IONBF, 0) // Log lines reach the Mac's console right away.
        #endif
        connection.onState = { [weak self] state in Task { @MainActor in self?.apply(state) } }
        connection.onLog = { [weak self] line in Task { @MainActor in self?.append(line) } }
        decoder.onImage = { [weak self] image in Task { @MainActor in self?.show(image) } }
        decoder.onButton = { [weak self] in Task { @MainActor in self?.buttonPressed() } }
        connection.onData = { [decoder] data in decoder.append(data) }
    }

    func start() {
        guard !running else { return }
        running = true
        decoder.reset()
        connection.start()
    }

    func stop() {
        guard running else { return }
        running = false
        connection.stop()
        image = nil
        frameTimes = []
        state = .searching
    }

    /// The current picture the way it looks on screen.
    func snapshot() -> CGImage? {
        image.flatMap { ImageConversion.oriented($0, quarterTurns: quarterTurns, mirrored: mirrored) }
    }

    private func apply(_ new: ConnectionState) {
        guard new != state else { return }
        append("State: \(new)")
        state = new
        if new != .streaming { image = nil; frameTimes = []; framesPerSecond = 0; decoder.reset() }
    }

    private func show(_ image: CGImage) {
        guard running, state == .streaming else { return }
        if self.image == nil { append("First picture, \(image.width) x \(image.height)"); speedLogTime = Date().addingTimeInterval(5) }
        self.image = image
        let now = Date()
        frameTimes = frameTimes.filter { now.timeIntervalSince($0) < 2 } + [now]
        if frameTimes.count > 1 { framesPerSecond = Double(frameTimes.count - 1) / now.timeIntervalSince(frameTimes[0]) }
        if let time = speedLogTime, now > time {
            append(String(format: "%.1f pictures per second", framesPerSecond))
            speedLogTime = nil
        }
    }

    private func buttonPressed() {
        guard running, Date().timeIntervalSince(lastButtonPress) > 0.4 else { return } // Ignores switch bounce.
        lastButtonPress = Date()
        append("Camera button pressed")
        buttonPresses += 1
    }

    private func append(_ line: String) {
        log.append(Date().formatted(.dateTime.hour().minute().second()) + "  " + line)
        if log.count > 300 { log.removeFirst(log.count - 300) }
        #if DEBUG
        print("[camera]", line)
        #endif
    }
}

/// Assembles and converts frames off the main thread.
private final class Decoder: @unchecked Sendable {
    var onImage: ((CGImage) -> Void)?
    var onButton: (() -> Void)?
    private let queue = DispatchQueue(label: "endoscope.decode", qos: .userInteractive)
    private var assembler = FrameAssembler()

    func append(_ data: Data) {
        queue.async { [self] in
            let presses = assembler.buttonPresses
            // If several frames arrive at once, only the newest matters for a live view.
            if let frame = assembler.append(data).last, let image = ImageConversion.image(from: frame) { onImage?(image) }
            if assembler.buttonPresses > presses { onButton?() }
        }
    }

    func reset() { queue.async { [self] in assembler.reset() } }
}
